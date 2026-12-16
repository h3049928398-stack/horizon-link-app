"""Build offline car catalogs and optionally stage authorized COS WebPs locally."""

import argparse
from collections import defaultdict
import html
import json
from pathlib import Path
import re
import struct
import unicodedata
from zipfile import ZipFile

from extract_fh6_place_names import parse_str
from import_fh5_places import read_strings


def normalized(text):
    return ''.join(c for c in unicodedata.normalize('NFKD', text).casefold() if c.isalnum())


def table(archive, game, table_name, key_prefix):
    data = archive.read(table_name + '.str')
    strings = read_strings(data) if game == 'fh5' else {
        key: row[1] for key, row in parse_str(data).items()
    }
    return {int(key[len(key_prefix):]): value.strip() for key, value in strings.items()
            if key.startswith(key_prefix)}


def official_brand_names(media, game):
    """Map canonical makes to official CHS labels; never translate a model."""
    strings = media / 'Stripped' / 'StringTables'
    with ZipFile(strings / 'EN.zip') as archive:
        english = table(archive, game, 'List_CarMake', 'IDS_DisplayName_')
    with ZipFile(strings / 'CHS.zip') as archive:
        chinese = table(archive, game, 'List_CarMake', 'IDS_DisplayName_')
    result = {}
    for key, make in english.items():
        value = chinese.get(key, '').strip()
        if not make or not re.search('[\u3400-\u9fff]', value):
            continue
        identity = normalized(make)
        if identity in result and result[identity] != value:
            raise ValueError(f'Ambiguous official make {make}')
        result[identity] = value
    return result


def localize_catalog_brands(catalog, translations):
    """Update display labels only, preserving model strings and raw make keys."""
    rows = json.loads(catalog.read_text(encoding='utf-8'))
    for row in rows.values():
        row.pop('brandZh', None)
        label = translations.get(normalized(row.get('brand', '')))
        if label:
            row['brandZh'] = label
    catalog.write_text(json.dumps(rows, ensure_ascii=False, separators=(',', ':')) + '\n', encoding='utf-8')
    return sum('brandZh' in row for row in rows.values())


def read_cars(media, game):
    strings = media / 'Stripped' / 'StringTables'
    with ZipFile(strings / 'EN.zip') as archive:
        names = table(archive, game, 'Data_Car', 'IDS_DisplayName_')
        shorts = table(archive, game, 'Data_Car', 'IDS_ModelShort_')
        makes = table(archive, game, 'List_CarMake', 'IDS_DisplayName_')
    with ZipFile(strings / 'CHS.zip') as archive:
        translated = table(archive, game, 'Data_Car', 'IDS_DisplayName_')
    stems = {}
    for path in sorted((media / 'Cars').glob('*.zip')):
        with ZipFile(path) as archive:
            member, = [name for name in archive.namelist() if name.lower().endswith('.carbin')]
            with archive.open(member) as car:
                header = car.read(27)
                version, = struct.unpack_from('<H', header)
                ordinal, name_size = struct.unpack_from('<II', header, 19)
                stem = car.read(name_size).decode('utf-8')
        if (version not in ({5, 6} if game == 'fh5' else {7}) or ordinal in stems
                or stem.casefold() != path.stem.casefold()):
            raise ValueError(f'Unexpected vehicle archive {path.name} ({ordinal})')
        stems[ordinal] = stem
    if names.keys() != shorts.keys() or names.keys() != stems.keys() or names.keys() != translated.keys():
        raise ValueError(f'Mismatched {game} vehicle keys')
    return names, shorts, translated, stems, makes


def roster_rows(path):
    source = path.read_text(encoding='utf-8')
    tables = re.findall(r'<table\b[^>]*>(.*?)</table\s*>', source, re.I | re.S)
    for contents in tables:
        rows = [[html.unescape(re.sub(r'<[^>]*>', '', cell)).strip()
                 for cell in re.findall(r'<t[dh]\b[^>]*>(.*?)</t[dh]\s*>', row, re.I | re.S)]
                for row in re.findall(r'<tr\b[^>]*>(.*?)</tr\s*>', contents, re.I | re.S)]
        if rows and rows[0][:1] in (['Make'], ['Car Model']):
            return rows[0], rows[1:]
    raise ValueError(f'No supported official roster found in {path}')


def year_and_model(name):
    match = re.fullmatch(r'(\d{4})\s+(.+)', name)
    return (int(match[1]) % 100, match[2]) if match else (None, name)


def make_prefix(name, makes):
    value = normalized(name)
    for key, label in makes:
        if value.startswith(key):
            remainder = re.sub(r'^[\W_]+', '', name[len(label):])
            if normalized(remainder) == value[len(key):]:
                return label, remainder
    return '', name


def brands_fh5(path, names, makes):
    header, rows = roster_rows(path)
    if header[0] != 'Car Model' or header[-1] != 'ID':
        raise ValueError('Expected the FH5 official vehicle ID column')
    prefixes = sorted(((normalized(make), make) for make in makes.values() if make),
                      key=lambda pair: -len(pair[0]))
    brands = defaultdict(set)
    for row in rows:
        if len(row) != len(header) or not row[-1].isdigit():
            continue
        ordinal = int(row[-1])
        if ordinal in names:
            _, full_name = year_and_model(row[0])
            make, _ = make_prefix(full_name, prefixes)
            if make:
                brands[ordinal].add(make)
    return {ordinal: next(iter(values)) for ordinal, values in brands.items() if len(values) == 1}


def brands_fh6(path, names, shorts, stems):
    header, rows = roster_rows(path)
    if header[:2] != ['Make', 'Car Name']:
        raise ValueError('Expected the FH6 official make and vehicle name columns')
    full_index, model_index = defaultdict(set), defaultdict(set)
    full_without_year, model_without_year = defaultdict(set), defaultdict(set)
    prefixes = set()
    for row in rows:
        if len(row) != len(header) or not row[0] or not row[1]:
            continue
        make = row[0]
        year, full_name = year_and_model(row[1])
        _, model = make_prefix(full_name, [(normalized(make), make)])
        full_index[year, normalized(full_name)].add(make)
        model_index[year, normalized(model)].add(make)
        full_without_year[normalized(full_name)].add(make)
        model_without_year[normalized(model)].add(make)
        prefixes.add((normalized(make), make))
    prefixes = sorted(prefixes, key=lambda pair: (-len(pair[0]), pair[0], pair[1]))
    brands = {}
    for ordinal, name in names.items():
        model_year = re.search(r'_(\d{2})\Z', stems[ordinal])
        if not model_year:
            continue
        year = int(model_year[1])
        exact = full_index.get((year, normalized(shorts[ordinal])))
        possible = exact or model_index.get((year, normalized(name)))
        if possible and len(possible) == 1:
            brands[ordinal] = next(iter(possible))

    # Some resource stems carry a reference or production year instead of the
    # in-game model year. In that case require corroborating brand evidence.
    observed_codes = defaultdict(set)
    for ordinal, make in brands.items():
        observed_codes[stems[ordinal].split('_')[0].casefold()].add(make)
    for ordinal, name in names.items():
        if ordinal in brands:
            continue
        codes = observed_codes[stems[ordinal].split('_')[0].casefold()]
        make, _ = make_prefix(shorts[ordinal], prefixes)
        full = full_without_year[normalized(shorts[ordinal])]
        base_name = re.sub(r"\s*['‘’](?:Touge Edition|Welcome Pack|Initial Drive)['‘’]$", '', name)
        model = model_without_year[normalized(base_name)]
        possible = full or (model & (codes | {make}))
        if len(possible) == 1:
            brands[ordinal] = next(iter(possible))

    # Exact source rows manually reconciled where title spelling or the resource
    # prefix differs from the official maker. Guard with both ID and asset stem.
    checked = {
        2487: ('hon_s660_16', 'Honda'),
        2574: ('343_warthog_15', 'AMG Transport Dynamics'),
        3141: ('apo_intensa_18', 'Apollo'),
        3249: ('fer_117_599fd_18', 'Formula Drift'),
        3400: ('maz_99_rx8fd_19', 'Formula Drift'),
        3599: ('gma_t50_22', 'Gordon Murray Automotive'),
        3624: ('por_911luftauto_85', 'Porsche'),
        4216: ('hon_acty_jobs_94', 'Honda'),
        4254: ('hon_33_integrawta_01', 'Honda'),
        4260: ('nis_gtrnismoid_24', 'Nissan'),
        4303: ('nis_gtrtg_12', 'Nissan'),
    }
    for ordinal, (stem, make) in checked.items():
        if (ordinal not in brands and stems.get(ordinal, '').casefold() == stem
                and (normalized(make), make) in prefixes):
            brands[ordinal] = make
    return brands


def read_thumbnails(media):
    images = {}
    for path in sorted((media / 'Stripped').glob('RC*.zip')):
        if path.stem.lower().endswith('hires'):
            continue
        with ZipFile(path) as archive:
            for name in archive.namelist():
                match = re.fullmatch(r'Thumbnail_(\d+)_Big\.swatchbin', name, re.I)
                if match:
                    ordinal = int(match[1])
                    if ordinal in images:
                        raise ValueError(f'Duplicate thumbnail for {ordinal}')
                    images[ordinal] = path, name
    return images


def stage_thumbnails(images, path, game):
    # Optional build-time dependency used only when exporting local image files.
    from PIL import Image

    output = path / game
    output.mkdir(parents=True, exist_ok=True)
    archives = defaultdict(list)
    for ordinal, (archive_path, member) in images.items():
        archives[archive_path].append((ordinal, member))
    for archive_path, members in sorted(archives.items()):
        with ZipFile(archive_path) as archive:
            for ordinal, member in members:
                data = archive.read(member)
                size = struct.unpack_from('<II', data, 76)
                offset, = struct.unpack_from('<I', data, 32)
                expected_size = ((size[0] + 3) // 4) * ((size[1] + 3) // 4) * 16
                if data[:4] != b'burG' or offset != 140 or len(data) - offset != expected_size:
                    raise ValueError(f'Unsupported thumbnail {member}')
                with Image.frombytes('RGBA', size, data[offset:], 'bcn', (7, 'BC7')) as image:
                    image.thumbnail((512, 288), Image.Resampling.LANCZOS)
                    target = output / f'{ordinal}.webp'
                    image.save(target, quality=80, method=4)
                    if target.stat().st_size > 192 * 1024:
                        raise ValueError(f'Output thumbnail exceeds the App limit: {target}')


def generate(media, roster, output, game, staging=None):
    names, shorts, translated, stems, makes = read_cars(media, game)
    images = read_thumbnails(media)
    if not images.keys() <= names.keys():
        raise ValueError(f'{game} includes images without model IDs')
    brands = (brands_fh5(roster, names, makes) if game == 'fh5'
              else brands_fh6(roster, names, shorts, stems))
    brand_names = official_brand_names(media, game)
    rows = {}
    for ordinal, name in sorted(names.items()):
        row = {'name': name}
        if translated[ordinal] and translated[ordinal] != name:
            row['zh'] = translated[ordinal]
        if ordinal in brands:
            row['brand'] = brands[ordinal]
            brand_zh = brand_names.get(normalized(brands[ordinal]))
            if brand_zh:
                row['brandZh'] = brand_zh
        if ordinal in images and not stems[ordinal].casefold().startswith('nul_'):
            row['thumbnail'] = True
        rows[str(ordinal)] = row
    output.mkdir(parents=True, exist_ok=True)
    (output / f'{game}.json').write_text(json.dumps(rows, ensure_ascii=False, separators=(',', ':'))
                                        + '\n', encoding='utf-8')
    print(f'{game}: {len(names)} vehicles, {len(brands)} verified brands, {len(images)} stock images')
    if staging is not None:
        stage_thumbnails({i: pair for i, pair in images.items() if rows[str(i)].get('thumbnail')},
                         staging, game)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--game', choices=('fh5', 'fh6'), required=True)
    parser.add_argument('--media', type=Path, required=True)
    parser.add_argument('--roster', type=Path, required=True, help='Saved HTML from forza.net/fh5cars or fh6cars')
    parser.add_argument('--output', type=Path, default=Path('flutter_app/assets/cars'))
    parser.add_argument('--stage-thumbnails', type=Path, help='Optional local output directory for WebPs')
    args = parser.parse_args()
    generate(args.media, args.roster, args.output, args.game, args.stage_thumbnails)


if __name__ == '__main__':
    main()
