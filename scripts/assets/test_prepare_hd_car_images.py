import hashlib
import io
import json
from pathlib import Path
import random
import struct
import subprocess
import sys
import tempfile
import unittest
from zipfile import ZipFile

from PIL import Image


SCRIPT = Path(__file__).with_name('prepare_hd_car_images.py')


def swatch(alpha=128, size=(1340, 752)):
    header = bytearray(140)
    header[:4] = b'burG'
    struct.pack_into('<I', header, 32, 140)
    struct.pack_into('<II', header, 76, *size)
    # BC7 mode 6, with identical alpha endpoints in each block.
    clear = bytes.fromhex('40000000000000000000000000000000')
    filled = (64 | (alpha // 2 << 49) | (alpha // 2 << 56)).to_bytes(16, 'little')
    columns = (size[0] + 3) // 4
    rows = (size[1] + 3) // 4
    edge = clear * columns
    middle = clear * 5 + filled * 70 + clear * (columns - 75)
    return bytes(header) + edge * 10 + middle * 25 + edge * (rows - 35)


class PrepareHdCarImagesTest(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)
        self.output = self.root / 'output'
        self.catalogs = self.root / 'catalogs'
        self.catalogs.mkdir()
        for game in ('fh5', 'fh6'):
            (self.root / game / 'Stripped').mkdir(parents=True)
            self.catalog(game, {'1': {'thumbnail': True}})
            self.archive(game, 'RC0HiRes.zip', {1: swatch()})

    def catalog(self, game, cars):
        (self.catalogs / f'{game}.json').write_text(json.dumps(cars), encoding='utf-8')

    def archive(self, game, filename, members):
        path = self.root / game / 'Stripped' / filename
        with ZipFile(path, 'w') as archive:
            for ordinal, data in members.items():
                archive.writestr(f'Thumbnail_{ordinal}_Big.swatchbin', data)

    def export(self, expected_status=0):
        result = subprocess.run([
            sys.executable, str(SCRIPT), '--fh5-media', str(self.root / 'fh5'),
            '--fh6-media', str(self.root / 'fh6'), '--catalogs', str(self.catalogs),
            '--output', str(self.output), '--workers', '2',
        ], capture_output=True, text=True, check=False)
        self.assertEqual(result.returncode, expected_status, result.stderr or result.stdout)
        return json.loads((self.output / 'audit.json').read_text(encoding='utf-8'))

    def test_uses_only_whitelisted_hires_sources_and_preserves_alpha(self):
        source = swatch()
        self.archive('fh5', 'RC0.zip', {1: b'wrong source'})
        self.archive('fh5', 'RC0HiRes.zip', {1: source, 1215: source, 9: source})
        self.catalog('fh5', {'1': {'thumbnail': True}, '1215': {}, '9': {'thumbnail': 1}})
        audit = self.export()
        self.assertTrue(audit['complete'])
        self.assertEqual(audit['games']['fh5']['ignoredSourceIds'], [9, 1215])
        self.assertEqual(sorted(p.name for p in (self.output / 'staged/fh5').iterdir()), ['1.webp'])
        record = audit['objects'][0]
        self.assertEqual(record['archive'], 'Stripped/RC0HiRes.zip')
        self.assertEqual(record['member'], 'Thumbnail_1_Big.swatchbin')
        self.assertEqual(record['sourceSha256'], hashlib.sha256(source).hexdigest())
        self.assertEqual(record['bounds'], [0.0149254, 0.0531915, 0.2238806, 0.1861702])
        self.assertEqual(record['quality'], 90)
        data = (self.output / record['path']).read_bytes()
        self.assertEqual(record['sha256'], hashlib.sha256(data).hexdigest())
        self.assertLessEqual(len(data), 393216)
        with Image.open(io.BytesIO(data)) as image:
            image.load()
            self.assertEqual((image.format, image.n_frames, image.size, image.mode),
                             ('WEBP', 1, (1340, 752), 'RGBA'))
            self.assertEqual(image.getpixel((0, 0))[3], 0)
            self.assertEqual(image.getpixel((20, 40))[3], 128)

    def test_reports_missing_bad_and_ambiguous_hires_members(self):
        self.catalog('fh5', {str(i): {'thumbnail': True} for i in (1, 2, 3, 4)})
        self.archive('fh5', 'RC0HiRes.zip', {2: swatch(size=(1336, 752)), 3: swatch(), 4: swatch()[:-1]})
        self.archive('fh5', 'RC1HiRes.zip', {3: swatch()})
        audit = self.export(1)
        self.assertFalse(audit['complete'])
        self.assertEqual(audit['games']['fh5']['missingIds'], [1])
        self.assertEqual({(problem['id'], problem['kind']) for problem in audit['problems']},
                         {(1, 'missing'), (2, 'source'), (3, 'duplicate'), (4, 'source')})
        self.assertEqual([(record['game'], record['id']) for record in audit['objects']], [('fh6', 1)])

    def test_resumes_only_with_matching_source_fingerprint_and_valid_webp(self):
        first = self.export()
        self.assertEqual([r['reused'] for r in first['objects']], [False, False])
        first['settings']['encodedLimit'] = 196608
        (self.output / 'audit.json').write_text(json.dumps(first), encoding='utf-8')
        second = self.export()
        self.assertEqual([r['reused'] for r in second['objects']], [True, True])
        self.archive('fh5', 'RC0HiRes.zip', {1: swatch(alpha=192)})
        (self.output / 'staged/fh6/1.webp').write_bytes(b'broken')
        third = self.export()
        self.assertEqual([r['reused'] for r in third['objects']], [False, False])
        self.assertNotEqual(first['objects'][0]['sourceSha256'], third['objects'][0]['sourceSha256'])
        self.assertEqual(first['objects'][1]['sha256'], third['objects'][1]['sha256'])

    def test_larger_limit_allows_q90_with_complex_lossless_alpha(self):
        from prepare_hd_car_images import encode_webp, validate_webp

        size = (1340, 752)
        random_alpha = random.Random(9).randbytes(size[0] * 190)
        alpha = random_alpha + b'\0' * (size[0] * size[1] - len(random_alpha))
        with Image.new('RGBA', size, (88, 34, 9, 255)) as image:
            image.putalpha(Image.frombytes('L', size, alpha))
            data, quality = encode_webp(image)
        self.assertEqual(quality, 90)
        self.assertGreater(len(data), 196608)
        self.assertLessEqual(len(data), 393216)
        validate_webp(data, alpha)

    def test_does_not_reduce_quality_below_80_for_oversized_image(self):
        from prepare_hd_car_images import SizeLimitError, encode_webp

        noise = random.Random(42).randbytes(1340 * 752 * 4)
        with Image.frombytes('RGBA', (1340, 752), noise) as image:
            with self.assertRaises(SizeLimitError) as failure:
                encode_webp(image)
        self.assertEqual(list(failure.exception.attempts), [90, 85, 80])
        self.assertTrue(all(size > 393216 for size in failure.exception.attempts.values()))


if __name__ == '__main__':
    unittest.main()
