"""Read game assets and staged car WebPs to build offline presentation metadata.

Never writes to the game installation or uploads anything. Run again after
extract_car_assets.py regenerates the base catalogs.
"""
import argparse
import hashlib
import json
from pathlib import Path
import re
import struct
from zipfile import ZipFile

from PIL import Image

# Explicit canonical catalog-brand -> game manufacturer-logo identity.
# Unsupported identities stay unmapped rather than borrowing another make.
BRANDS = {
    'Abarth': 'ABA', 'Acura': 'ACU', 'Alfa Romeo': 'ALF',
    'Alumicraft': 'AC', 'AMG Transport Dynamics': 'AMG', 'Apollo': 'APO',
    'Ariel': 'ARI', 'Aston Martin': 'AST', 'Audi': 'AUD',
    'Austin-Healey': 'AH', 'Autozam': 'AZM', 'BAC': 'BAC', 'Bentley': 'BEN',
    'BMW': 'BMW', 'Buick': 'BUI', 'Cadillac': 'CAD', 'Can-Am': 'CAN',
    'Casey Currie Motorsports': 'CCM', 'Chevrolet': 'CHE', 'Citroën': 'CIT',
    'Datsun': 'DAT', 'DeBerti': 'DEB', 'DeLorean': 'DEL', 'De Tomaso': 'DET',
    'Dodge': 'DOD', 'Eunos': 'EUN', 'Exomotive': 'EXO', 'Ferrari': 'FER',
    'FIAT': 'FIA', 'Ford': 'FOR', 'Formula Drift': 'FD', 'Funco Motorsports': 'FUN',
    'Ginetta': 'GIN', 'GMC': 'GMC', 'Gordon Murray Automotive': 'GMA', 'GR': 'GR',
    'Hennessey': 'HEN', 'Hillman': 'HIL', 'Holden': 'HOL', 'Honda': 'HON',
    'HSV': 'HSV', 'Hyundai': 'HYU', 'Jaguar': 'JAG', 'Jeep': 'JEE',
    'Jimco': 'JIM', 'Koenigsegg': 'KOE', 'KTM': 'KTM', 'Lamborghini': 'LAM',
    'Lancia': 'LAN', 'Land Rover': 'LR', 'Lexus': 'LEX', 'Lincoln': 'LIN',
    'Lotus': 'LOT', 'Lucid': 'LUC', 'Maserati': 'MAS', 'Mazda': 'MAZ',
    'McLaren': 'MCL', 'Mercedes-AMG': 'MA', 'Mercedes-Benz': 'MER',
    'Meyers': 'MEY', 'MG': 'MG', 'MINI': 'MIN', 'Mitsubishi': 'MIT',
    'Nissan': 'NIS', 'Noble': 'NOB', 'Opel': 'OPE', 'Pagani': 'PAG',
    'Peel': 'PEE', 'Penhall': 'PEN', 'Peugeot': 'PEU', 'Plymouth': 'PLY',
    'Polaris': 'POL', 'Pontiac': 'PON', 'Porsche': 'POR', 'Radical': 'RAD',
    'Ram': 'RAM', 'Reliant': 'REL', 'Renault': 'REN', 'Rimac': 'RIM',
    'Rivian': 'RIV', 'RJ Anderson': 'RJ', 'Saleen': 'SAL', 'Schuppan': 'SCH',
    'Shelby': 'SHE', 'SIERRA Cars': 'SIE', 'SRT': 'SRT',
    'SUBARU': 'SUB', 'Subaru': 'SUB', 'Toyota': 'TOY', 'TVR': 'TVR',
    'Ultima': 'ULT', 'Vauxhall': 'VAU', 'Volkswagen': 'VW', 'Volvo': 'VOL',
    'Wuling': 'WUL', 'Zenvo': 'ZEN',
}


def prepare(media, thumbnails, assets, audit_path):
    logos = {}
    for path in sorted((media / 'Stripped').glob('RC*.zip')):
        if 'hires' in path.stem.lower():
            continue
        with ZipFile(path) as archive:
            for name in archive.namelist():
                match = re.fullmatch(r'Manu_Logo_([A-Z0-9]+)\.swatchbin', name)
                if not match:
                    continue
                code = match[1]
                assert code not in logos, code
                data = archive.read(name)
                width, height = struct.unpack_from('<II', data, 76)
                offset, = struct.unpack_from('<I', data, 32)
                assert data[:4] == b'burG' and offset == 140
                assert len(data) - offset == ((width + 3)//4)*((height + 3)//4)*16
                output = assets / 'brands' / (code + '.png')
                output.parent.mkdir(parents=True, exist_ok=True)
                # Preserve the original bitmap and alpha; no invented logos.
                with Image.frombytes('RGBA', (width, height), data[offset:],
                                     'bcn', (7, 'BC7')) as image:
                    image.save(output)
                logos[code] = dict(archive=str(path.relative_to(media)), member=name,
                                  sha256=hashlib.sha256(data).hexdigest())
    totals = {}
    for game in ('fh5', 'fh6'):
        catalog = assets / 'cars' / (game + '.json')
        rows = json.loads(catalog.read_text(encoding='utf-8'))
        bounds_count = logo_count = 0
        unsupported = set()
        for ordinal, row in rows.items():
            row.pop('thumbnailBounds', None)
            row.pop('brandIcon', None)
            source = thumbnails / game / (ordinal + '.webp')
            if row.get('thumbnail') and source.is_file():
                with Image.open(source) as image:
                    bounds = image.getchannel('A').point(
                        lambda value: 255 if value >= 32 else 0).getbbox()
                    if bounds:
                        row['thumbnailBounds'] = [round(v / dimension, 7)
                            for v, dimension in zip(bounds,
                                (image.width, image.height, image.width, image.height))]
                        bounds_count += 1
            code = BRANDS.get(row.get('brand'))
            if code in logos:
                row['brandIcon'] = code
                logo_count += 1
            elif row.get('brand'):
                unsupported.add(row['brand'])
        catalog.write_text(json.dumps(rows, ensure_ascii=False, separators=(',', ':'))
                           + '\n', encoding='utf-8')
        totals[game] = dict(bounds=bounds_count, carsWithLogo=logo_count,
                            unsupportedBrands=sorted(unsupported))
    notice = ('Manufacturer emblems extracted read-only from the locally installed '
              'Forza Horizon 6 media/Stripped/RC*.zip, Manu_Logo_*.swatchbin.\n'
              'Brand trademarks belong to their respective owners. These images '
              'identify vehicles; this app is not an official Forza or brand app.\n'
              'Native RGBA pixels and alpha retained; BC7 decoded to PNG. No network '
              'fetch or generated replacement. Unsupported brands have no emblem.\n')
    (assets / 'brands' / 'NOTICE.txt').write_text(notice, encoding='utf-8')
    audit_path.parent.mkdir(parents=True, exist_ok=True)
    audit_path.write_text(json.dumps(dict(logos=logos, games=totals), indent=2), encoding='utf-8')
    print(json.dumps(dict(logoAssets=len(logos), games=totals)))


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--media', type=Path, required=True)
    parser.add_argument('--thumbnails', type=Path, required=True)
    parser.add_argument('--assets', type=Path, default=Path('flutter_app/assets'))
    parser.add_argument('--audit', type=Path, required=True)
    args = parser.parse_args()
    prepare(args.media, args.thumbnails, args.assets, args.audit)
