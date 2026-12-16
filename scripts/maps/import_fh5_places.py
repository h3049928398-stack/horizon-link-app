"""Import stable Mexico markers from a saved public map response and local game names."""

import argparse
from collections import Counter
import hashlib
import json
import math
from pathlib import Path
import struct
import unicodedata
from zipfile import ZipFile


SOURCE_URL = 'https://guides4gamers.com/forza-horizon-5/maps/mexico/'
MAP_ID, MAP_VERSION, WIDTH, HEIGHT = 119, 3, 8192, 4608
# Fit to local Hendrix asphalt and freeway geometry on the marker map's road layer.
PIXELS_PER_METER, ORIGIN_X, ORIGIN_Y = .42268, 4930.64, 2600.0
CATEGORIES = {
    828: '赛事', 829: '嘉年华', 830: '赛事',
    831: '广告牌', 832: '特技', 833: '特技', 834: '特技',
    835: '赛事', 836: '赛事', 837: '赛事', 838: '特技',
    839: '快速旅行广告牌', 840: '广告牌', 841: '广告牌',
    842: '房屋', 843: '赛事', 844: '车房宝物', 845: '赛事',
    846: '特技', 847: '地标', 848: '赛事', 852: '拍照点', 862: '赛事',
}
XP = {831: 1000, 840: 3000, 841: 5000}
NAME_TABLES = {
    829: ('Map', 'CareerChallengeSubcategory'),
    830: ('HorizonStoryDataObject', 'Campaign'),
    832: ('SpeedCameras',), 833: ('DangerSigns',), 834: ('SpeedCameras',),
    838: ('Trailblazers',), 842: ('TideTablePlayerHouse',), 846: ('DriftZones',),
    847: ('Landmarks',), 848: ('Campaign', 'CareerRaceCollections', 'CareerTrackInfo'),
    862: ('PlaygroundGames', 'Landmarks'),
}
RACE_TABLES = ('CareerRaceCollections', 'CareerTrackInfo', 'RivalsEventData', 'CareerRaces')
GAME_NAME_ALIASES = {
    (833, 'Broadwalk'): 'Boardwalk',
    (835, 'Estadio Cross Country'): 'Estadio Cross Country Circuit',
    (838, 'Festival Descent'): 'Festival Descend',
}
LANDMARK_NAMES_ZH = {
    'Playa Tranquila': '宁静海滩',
    'Caldera': '火山口',
    'Cascadas de Pantano': '沼泽瀑布',
}
MURALS = {
    29192: 'CIX 丛林壁画',
    29351: 'Star 27 穆莱赫壁画',
    29358: 'Farid Rueda 狮子壁画',
    29359: 'Farid Rueda 熊壁画',
    29360: 'Senkoe 壁画',
    29361: 'Spaik 壁画',
    29362: 'Raul Urias 壁画',
}
CAR_MAKES = {
    'BMW': '宝马', 'Chevrolet': '雪佛兰', 'Dodge': '道奇', 'Ferrari': '法拉利',
    'Ford': '福特', 'Jaguar': '捷豹', 'Porsche': '保时捷', 'Renault': '雷诺',
    'Toyota': '丰田',
}


def read_strings(data):
    """Read FH5 STR v4, whose two hash tables point to UTF-16LE strings and IDS keys."""
    if len(data) < 140 or data[:2] != b'\x00\x04' or data[130:132] != b'\x02\x00':
        raise ValueError('Expected FH5 STR v4 with two blocks')
    offsets = struct.unpack_from('<II', data, 132)
    blocks = []
    for offset, limit in zip(offsets, (offsets[1], len(data))):
        size, text_size, count = struct.unpack_from('<III', data, offset)
        start = offset + 12 + count * 8
        if size != count * 8 + text_size or start + text_size != limit:
            raise ValueError('Invalid STR block size')
        block = {}
        for key, relative in struct.iter_unpack('<II', data[offset + 12:start]):
            pos = start + relative
            if key in block or relative % 2 or pos >= limit:
                raise ValueError('Invalid STR string entry')
            end = pos
            while end < limit and data[end:end + 2] != b'\x00\x00':
                end += 2
            if end >= limit:
                raise ValueError('Unterminated STR string')
            block[key] = data[pos:end].decode('utf-16le')
        blocks.append(block)
    values, keys = blocks
    if values.keys() != keys.keys():
        raise ValueError('STR text and IDS keys differ')
    return {name: values[key] for key, name in keys.items()}


def normalized(name):
    return ''.join(c for c in unicodedata.normalize('NFKD', name).casefold() if c.isalnum())


def translated_names(media):
    directory = media / 'Stripped/StringTables'
    paths = [directory / name for name in ('EN.zip', 'CHS.zip')]
    tables = set(RACE_TABLES).union(*NAME_TABLES.values())
    result = {}
    with ZipFile(paths[0]) as english, ZipFile(paths[1]) as chinese:
        for table in sorted(tables):
            en = read_strings(english.read(f'{table}.str'))
            zh = read_strings(chinese.read(f'{table}.str'))
            matches = {}
            for key, name in en.items():
                if not name.strip() or not zh.get(key, '').strip():
                    continue
                matches.setdefault(normalized(name), set()).add(zh[key].strip())
            result[table] = {name: next(iter(values)) for name, values in matches.items()
                             if len(values) == 1}
    fingerprints = {path.name: hashlib.sha256(path.read_bytes()).hexdigest() for path in paths}
    return result, fingerprints


def names_for(marker_id, marker, labels, board_numbers):
    icon = marker['icon']
    name = ' '.join(marker['name'].split())
    if icon in XP:
        number = board_numbers['广告牌']
        return f'XP Board #{number:03d} · {XP[icon]:,} XP', f'经验广告牌 #{number:03d} · {XP[icon]:,} XP'
    if icon == 839:
        number = board_numbers['快速旅行广告牌']
        return f'Fast Travel Board #{number:02d}', f'快速旅行广告牌 #{number:02d}'
    if icon == 844:
        make, _, model = name.partition(' ')
        return name, f'{CAR_MAKES.get(make, make)} {model}'
    if icon == 852:
        return name, MURALS.get(marker_id)
    name = GAME_NAME_ALIASES.get((icon, name), name)
    for table in NAME_TABLES.get(icon, RACE_TABLES):
        chinese = labels[table].get(normalized(name))
        if chinese:
            return name, chinese
    return name, LANDMARK_NAMES_ZH.get(name) if icon == 847 else None


def import_places(map_json, media, graph_path):
    raw = map_json.read_bytes()
    source = json.loads(raw)
    map_info = source['map']
    if tuple(map_info[key] for key in ('id', 'version', 'width', 'height')) != (MAP_ID, MAP_VERSION, WIDTH, HEIGHT):
        raise ValueError('The marker map differs from the calibrated FH5 Mexico map')
    graph = json.loads(graph_path.read_bytes())
    if graph['format'] != 'fh5-navgraph-v1':
        raise ValueError('Expected the local FH5 Mexico road graph')
    road_points = [(x, y, z) for _, x, y, z in graph['points']]
    projection = graph['mapTransform']
    names, fingerprints = translated_names(media)
    labels = {863: 'Other', **{row['id']: row['name'] for row in source['legend']['data']}}
    counts, skipped, translated = Counter(), Counter(), Counter()
    output = []
    for key, marker in sorted(source['pois'].items(), key=lambda item: int(item[0])):
        icon = marker['icon']
        category = CATEGORIES.get(icon)
        if category is None or marker['status'] != 1 or marker['type'] != 1:
            skipped[labels.get(icon, str(icon))] += 1
            continue
        px, py = marker['x'], marker['y']
        if not (0 <= px < WIDTH and 0 <= py < HEIGHT):
            raise ValueError(f'Invalid marker coordinates for {key}')
        x = (px - ORIGIN_X) / PIXELS_PER_METER
        z = (ORIGIN_Y - py) / PIXELS_PER_METER
        u = projection['tx'] + projection['scale'] * x
        v = projection['ty'] - projection['scale'] * z
        if not (0 < u < 1024 and 0 < v < 1024):
            raise ValueError(f'Marker {key} projects outside the game map')
        rx, y, rz = min(road_points, key=lambda p: (p[0] - x) ** 2 + (p[2] - z) ** 2)
        counts[category] += 1
        en, zh = names_for(int(key), marker, names, counts)
        if not en:
            raise ValueError(f'Missing name for marker {key}')
        if zh:
            translated[category] += 1
        output.append({
            'id': f'fh5-g4g-{key}', 'name': en, **({'nameZh': zh} if zh else {}),
            'category': category, 'subtype': labels[icon],
            'x': round(x, 3), 'y': y, 'z': round(z, 3),
            'quality': 'community', 'altitude_source': 'nearest_road_node',
            'road_distance_m': round(math.hypot(rx - x, rz - z), 1),
            'source_url': f'{SOURCE_URL}#{key}',
        })
    expected = {'广告牌': 200, '快速旅行广告牌': 50, '车房宝物': 14, '房屋': 7}
    if any(counts[key] != value for key, value in expected.items()):
        raise ValueError(f'Incomplete core collections: {dict(counts)}')
    return output, {
        'source': SOURCE_URL, 'source_sha256': hashlib.sha256(raw).hexdigest(),
        'source_map': map_info, 'road_sha256': graph['source']['sha256'],
        'image_fit': {'scale': PIXELS_PER_METER, 'x': ORIGIN_X, 'y': ORIGIN_Y},
        'counts': dict(counts), 'translated_or_named_in_chinese': dict(translated),
        'skipped': dict(skipped), 'string_tables_sha256': fingerprints,
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--map-json', type=Path, required=True)
    parser.add_argument('--media', type=Path, required=True)
    parser.add_argument('--graph', type=Path, default=Path('flutter_app/assets/map_fh5/navgraph.json'))
    parser.add_argument('--out', type=Path, default=Path('flutter_app/assets/map_fh5/community_places.json'))
    parser.add_argument('--report', type=Path, default=Path('artifacts/fh5-place-import.json'))
    args = parser.parse_args()
    if any(path.resolve().is_relative_to(args.media.resolve()) for path in (args.out, args.report)):
        parser.error('Outputs must be outside the game media directory')
    places, report = import_places(args.map_json, args.media, args.graph)
    for path, content in ((args.out, places), (args.report, report)):
        path.parent.mkdir(parents=True, exist_ok=True)
        formatting = {'indent': 2} if path == args.report else {'separators': (',', ':')}
        path.write_text(json.dumps(content, ensure_ascii=False, **formatting), encoding='utf-8')
    print(f'Imported {len(places)} places. Report: {args.report}')


if __name__ == '__main__':
    main()
