"""Stage native-resolution Forza car thumbnails and audit their original sources."""

import argparse
from collections import Counter, defaultdict
from concurrent.futures import ThreadPoolExecutor, as_completed
from contextlib import ExitStack
import hashlib
from io import BytesIO
import json
from math import ceil
from pathlib import Path
import re
import struct
from tempfile import NamedTemporaryFile
from zipfile import BadZipFile, ZipFile
from zlib import error as ZipReadError

import PIL
from PIL import Image, features


SIZE = (1340, 752)
ENCODED_LIMIT = 384 * 1024
QUALITIES = (90, 85, 80)
METHOD = 4
ALPHA_THRESHOLD = 32
ALPHA_MASK = [255 if value >= ALPHA_THRESHOLD else 0 for value in range(256)]
HEADER_SIZE = 140
MEMBER_SIZE = HEADER_SIZE + ceil(SIZE[0] / 4) * ceil(SIZE[1] / 4) * 16
SCHEMA = 1
ARCHIVE_NAME = re.compile(r'RC\d+HiRes\.zip', re.IGNORECASE)
MEMBER_NAME = re.compile(r'Thumbnail_(\d+)_Big\.swatchbin', re.IGNORECASE)
SOURCE_ERRORS = (BadZipFile, OSError, RuntimeError, ValueError, ZipReadError)


class SizeLimitError(ValueError):
    def __init__(self, attempts):
        super().__init__(f'WebP exceeds {ENCODED_LIMIT} bytes at the minimum quality')
        self.attempts = attempts


def sha256(data):
    return hashlib.sha256(data).hexdigest()


def decode_swatch(data):
    if len(data) != MEMBER_SIZE or data[:4] != b'burG':
        raise ValueError('Unexpected swatch header or BC7 payload length')
    offset, = struct.unpack_from('<I', data, 32)
    if offset != HEADER_SIZE or struct.unpack_from('<II', data, 76) != SIZE:
        raise ValueError('Unexpected swatch payload offset or native dimensions')
    return Image.frombytes('RGBA', SIZE, data[offset:], 'bcn', (7, 'BC7'))


def encode_webp(image):
    attempts = {}
    for quality in QUALITIES:
        with BytesIO() as buffer:
            image.save(buffer, 'WEBP', quality=quality, method=METHOD, alpha_quality=100)
            attempts[quality] = buffer.tell()
            if attempts[quality] <= ENCODED_LIMIT:
                return buffer.getvalue(), quality
    raise SizeLimitError(attempts)


def validate_webp(data, alpha):
    if (not 12 <= len(data) <= ENCODED_LIMIT or data[:4] != b'RIFF'
            or data[8:12] != b'WEBP' or struct.unpack_from('<I', data, 4)[0] + 8 != len(data)):
        raise ValueError('Invalid WebP container or encoded size')
    with Image.open(BytesIO(data)) as image:
        if (image.format != 'WEBP' or image.n_frames != 1 or image.size != SIZE
                or image.mode != 'RGBA'):
            raise ValueError('Expected a native-size, static WebP with alpha')
        image.load()
        with image.getchannel('A') as decoded_alpha:
            if decoded_alpha.tobytes() != alpha:
                raise ValueError('Encoded WebP altered the original alpha channel')


def write_atomic(path, data):
    path.parent.mkdir(parents=True, exist_ok=True)
    temporary = NamedTemporaryFile(dir=path.parent, prefix=f'.{path.name}.', delete=False)
    temporary_path = Path(temporary.name)
    try:
        with temporary:
            temporary.write(data)
        temporary_path.replace(path)
    finally:
        temporary_path.unlink(missing_ok=True)


def reusable_webp(path, prior, source, alpha):
    if (prior.get('sourceSha256') != source['sourceSha256']
            or prior.get('archive') != source['archive'] or prior.get('member') != source['member']
            or prior.get('quality') not in QUALITIES):
        return None
    try:
        if path.stat().st_size > ENCODED_LIMIT:
            return None
        data = path.read_bytes()
        if len(data) != prior.get('bytes') or sha256(data) != prior.get('sha256'):
            return None
        validate_webp(data, alpha)
    except (OSError, ValueError):
        return None
    return data, prior['quality']


def stage_one(output, game, ordinal, media, archive, member, prior):
    record = {'game': game, 'id': ordinal, 'path': f'staged/{game}/{ordinal}.webp',
              'archive': Path(archive.filename).relative_to(media).as_posix(),
              'member': member.filename}
    try:
        if member.file_size != MEMBER_SIZE:
            raise ValueError(f'Unexpected swatch member size {member.file_size}')
        raw = archive.read(member)
        record['sourceSha256'] = sha256(raw)
        image = decode_swatch(raw)
    except SOURCE_ERRORS as error:
        return None, {**record, 'kind': 'source', 'error': str(error)}

    try:
        with image, image.getchannel('A') as alpha_channel:
            with alpha_channel.point(ALPHA_MASK) as mask:
                bounds = mask.getbbox()
            if bounds is None or alpha_channel.getextrema()[0] >= ALPHA_THRESHOLD:
                raise ValueError('Source lacks a visible subject or a transparent canvas')
            alpha = alpha_channel.tobytes()
            record['alphaSha256'] = sha256(alpha)
            record['bounds'] = [round(value / dimension, 7)
                                for value, dimension in zip(bounds, SIZE * 2)]
            path = output / record['path']
            cached = reusable_webp(path, prior, record, alpha)
            if cached is None:
                data, quality = encode_webp(image)
                validate_webp(data, alpha)
                write_atomic(path, data)
            else:
                data, quality = cached
            record.update(sha256=sha256(data), bytes=len(data), quality=quality,
                          reused=cached is not None)
    except SizeLimitError as error:
        return None, {**record, 'kind': 'size', 'error': str(error), 'attempts': error.attempts}
    except (OSError, ValueError) as error:
        return None, {**record, 'kind': 'image', 'error': str(error)}
    return record, None


def distribution(objects):
    sizes = sorted(record['bytes'] for record in objects)
    if not sizes:
        return {'count': 0, 'totalBytes': 0, 'qualityCounts': {}}
    return {'count': len(sizes), 'totalBytes': sum(sizes), 'minBytes': sizes[0],
            'p50Bytes': sizes[ceil(len(sizes) * 0.50) - 1],
            'p95Bytes': sizes[ceil(len(sizes) * 0.95) - 1],
            'maxBytes': sizes[-1],
            'qualityCounts': dict(sorted(Counter(r['quality'] for r in objects).items()))}


def index_sources(media, archives):
    sources = defaultdict(list)
    errors = []
    names = []
    for path in sorted((media / 'Stripped').glob('*.zip')):
        if not ARCHIVE_NAME.fullmatch(path.name):
            continue
        name = path.relative_to(media).as_posix()
        names.append(name)
        try:
            archive = archives.enter_context(ZipFile(path))
        except SOURCE_ERRORS as error:
            errors.append({'kind': 'archive', 'archive': name, 'error': str(error)})
            continue
        for info in archive.infolist():
            match = MEMBER_NAME.fullmatch(info.filename)
            if match:
                sources[int(match[1])].append((archive, info))
    return sources, names, errors


def prepare_game(game, media, catalog, output, executor, prior):
    catalog_bytes = catalog.read_bytes()
    rows = json.loads(catalog_bytes)
    requested = {int(key) for key, row in rows.items() if row.get('thumbnail') is True}
    records = []
    with ExitStack() as archives:
        sources, archive_names, problems = index_sources(media, archives)
        missing = sorted(requested - sources.keys())
        jobs = []
        for ordinal in sorted(requested):
            matches = sources.get(ordinal, [])
            if not matches:
                problems.append({'kind': 'missing', 'id': ordinal})
            elif len(matches) > 1:
                names = [Path(archive.filename).relative_to(media).as_posix()
                         for archive, _ in matches]
                problems.append({'kind': 'duplicate', 'id': ordinal, 'archives': names})
            else:
                archive, member = matches[0]
                jobs.append(executor.submit(stage_one, output, game, ordinal, media,
                                            archive, member, prior.get((game, ordinal), {})))
        print(f'{game}: {len(requested)} requested, {len(sources)} HiRes source IDs', flush=True)
        for count, job in enumerate(as_completed(jobs), 1):
            record, error = job.result()
            if error is None:
                records.append(record)
            else:
                problems.append(error)
            if count % 100 == 0 or count == len(jobs):
                print(f'{game}: {count}/{len(jobs)} processed, {len(records)} verified', flush=True)

    records.sort(key=lambda record: record['id'])
    expected = {f'{ordinal}.webp' for ordinal in requested}
    for path in sorted((output / 'staged' / game).glob('*.webp')):
        if path.name not in expected:
            problems.append({'kind': 'unexpected', 'path': path.relative_to(output).as_posix()})
    summary = {'requested': len(requested), 'sourceIds': len(sources),
               'catalogSha256': sha256(catalog_bytes), 'archives': archive_names,
               'missingIds': missing, 'ignoredSourceIds': sorted(sources.keys() - requested),
               **distribution(records)}
    problems.sort(key=lambda item: (item.get('id', 0), item['kind'], item.get('archive', '')))
    return summary, records, [{**problem, 'game': game} for problem in problems]


def prior_objects(path, settings):
    try:
        prior = json.loads(path.read_text(encoding='utf-8'))
        old_settings = dict(prior['settings'])
        old_limit = old_settings.pop('encodedLimit')
        new_settings = {key: value for key, value in settings.items() if key != 'encodedLimit'}
        if prior['schema'] == SCHEMA and old_settings == new_settings:
            # When the limit changes, reevaluate earlier down-encoded files at Q90.
            return {(record['game'], record['id']): record for record in prior['objects']
                    if old_limit == ENCODED_LIMIT or record['quality'] == QUALITIES[0]}
    except (OSError, ValueError, KeyError, TypeError):
        pass
    return {}


def prepare(media, catalogs, output, workers):
    settings = {'dimensions': list(SIZE), 'encodedLimit': ENCODED_LIMIT,
                'qualities': list(QUALITIES), 'method': METHOD, 'alphaThreshold': ALPHA_THRESHOLD,
                'pillow': PIL.__version__, 'libwebp': features.version('webp')}
    audit_path = output / 'audit.json'
    prior = prior_objects(audit_path, settings)
    games = {}
    objects = []
    problems = []
    with ThreadPoolExecutor(max_workers=workers) as executor:
        for game, root in media.items():
            summary, records, errors = prepare_game(game, root, catalogs / f'{game}.json',
                                                    output, executor, prior)
            games[game] = summary
            objects.extend(records)
            problems.extend(errors)
    complete = not problems and all(game['count'] == game['requested'] for game in games.values())
    audit = {'schema': SCHEMA, 'complete': complete, 'settings': settings, 'games': games,
             'total': distribution(objects), 'objects': objects, 'problems': problems}
    write_atomic(audit_path, (json.dumps(audit, indent=2) + '\n').encode('utf-8'))
    print(f'{len(objects)} verified, {len(problems)} issues; audit: {audit_path}', flush=True)
    return 0 if complete else 1


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--fh5-media', type=Path, required=True)
    parser.add_argument('--fh6-media', type=Path, required=True)
    parser.add_argument('--catalogs', type=Path, default=Path('flutter_app/assets/cars'))
    parser.add_argument('--output', type=Path, required=True)
    parser.add_argument('--workers', type=int, choices=range(1, 5), default=4)
    args = parser.parse_args()
    media = {'fh5': args.fh5_media.resolve(), 'fh6': args.fh6_media.resolve()}
    output = args.output.resolve()
    if any(output.is_relative_to(root) for root in media.values()):
        parser.error('The staging directory must be outside the source media directories')
    return prepare(media, args.catalogs, output, args.workers)


if __name__ == '__main__':
    raise SystemExit(main())
