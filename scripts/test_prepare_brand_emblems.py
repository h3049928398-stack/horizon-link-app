import unittest, tempfile, struct, json
from pathlib import Path
from zipfile import ZipFile
from PIL import Image
import prepare_brand_emblems as target


def swatch(size=(8, 4)):
    header = bytearray(140)
    header[:4] = b'burG'
    struct.pack_into('<I', header, 32, 140)
    struct.pack_into('<II', header, 76, *size)
    # Mode 6: first block transparent, second block alpha 128.
    clear = bytes.fromhex('40000000000000000000000000000000')
    filled = (64 | (64 << 49) | (64 << 56)).to_bytes(16, 'little')
    return bytes(header) + clear + filled


class BrandEmblemsTest(unittest.TestCase):
    def test_bc7_rejects_truncated_wrong_header_and_invalid_blocks(self):
        for data in (swatch()[:-1], b'nope' + swatch()[4:],
                     swatch()[:140] + bytes(32)):
            with self.subTest(data=data[:4]):
                with self.assertRaises(ValueError):
                    target.decode_swatch(data)

    def test_bc7_keeps_native_size_rgba_and_partial_alpha(self):
        image = target.decode_swatch(swatch())
        self.assertEqual(image.size, (8, 4))
        self.assertEqual(image.mode, 'RGBA')
        self.assertEqual(list(image.getchannel('A').tobytes()), [0]*4+[128]*4 + ([0]*4+[128]*4)*3)

    def test_bounds_use_alpha32_and_exclusive_normalized_edges(self):
        image = Image.new('RGBA', (8, 4))
        image.putpixel((1, 1), (255,255,255,31))
        image.putpixel((2, 1), (255,255,255,32))
        image.putpixel((5, 2), (255,255,255,255))
        self.assertEqual(target.presentation(image)['bounds'], [.25,.25,.75,.75])

    def test_white_tints_but_black_metal_grey_and_color_do_not(self):
        for rgb, tint in [((255,255,255),True), ((224,225,224),True),
                          ((140,145,148),False), ((15,15,15),False), ((250,10,10),False)]:
            with self.subTest(rgb=rgb):
                self.assertEqual(target.presentation(Image.new('RGBA',(8,4),rgb+(255,)))['lightTint'],tint)

    def test_mixed_color_white_outline_retains_original_rgb(self):
        image=Image.new('RGBA',(8,4),(255,0,0,255))
        image.putpixel((0,0),(255,255,255,255))
        result=target.presentation(image)
        self.assertFalse(result['lightTint'])
        self.assertTrue(result['lightOutline'])
        self.assertEqual(image.getpixel((0,0)),(255,255,255,255))

    def test_only_existing_codes_replaced_missing_and_custom_kept(self):
        with tempfile.TemporaryDirectory() as temp:
            root=Path(temp); assets=root/'brands'; assets.mkdir(); media=root/'media'; media.mkdir()
            for code in ('AAA','GR','MISSING'):
                Image.new('RGBA',(2,2),(255,0,0,77)).save(assets/(code+'.png'))
            original={p.name:p.read_bytes() for p in assets.glob('*.png')}
            with ZipFile(media/'RC0HiRes.zip','w') as archive:
                for code in ('AAA','NEW'):
                    archive.writestr('L_Manu_Logo_'+code+'.swatchbin',swatch())
            audit=target.prepare(media,assets,root/'audit.json')
            self.assertEqual({p.stem for p in assets.glob('*.png')},{'AAA','GR','MISSING'})
            self.assertEqual((assets/'GR.png').read_bytes(),original['GR.png'])
            self.assertEqual((assets/'MISSING.png').read_bytes(),original['MISSING.png'])
            self.assertEqual(Image.open(assets/'AAA.png').getpixel((4,0))[3],128)
            metadata=json.loads((assets/'presentation.json').read_text())
            self.assertEqual(metadata['version'],1)
            self.assertEqual(len(metadata['emblems']),3)
            self.assertEqual(audit['replaced'],1)

    def test_rejects_duplicate_sources_before_any_asset_write(self):
        with tempfile.TemporaryDirectory() as temp:
            root=Path(temp); assets=root/'brands'; assets.mkdir()
            Image.new('RGBA',(2,2),(0,0,0,255)).save(assets/'AAA.png')
            before=(assets/'AAA.png').read_bytes()
            for name in ('RC0HiRes.zip','RC1HiRes.zip'):
                with ZipFile(root/name,'w') as archive:
                    archive.writestr('L_Manu_Logo_AAA.swatchbin',swatch())
            with self.assertRaises(ValueError): target.prepare(root,assets,root/'audit.json')
            self.assertEqual((assets/'AAA.png').read_bytes(),before)

if __name__=='__main__': unittest.main()
