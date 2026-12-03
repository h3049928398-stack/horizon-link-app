"""Generate offline Mexico assets from a read-only FH5 media directory."""

import argparse
import hashlib
import json
from pathlib import Path
import zipfile

from PIL import Image, ImageChops, ImageStat

from extract_fh6_map import texture
from fh6_nav.compiler import compile_graph_dict
from fh6_nav.errors import Fh6NavError
from fh6_nav.graph import build_graph
from fh6_nav.wvan import parse_wvan_file


SEASONS = ('Summer', 'Autumn', 'Winter', 'Spring')
ROAD_SOURCE = Path('Tracks/Hendrix/Ribbon_00/Hendrix_00.nav')
MAP_TRANSFORM = {'scale': .044417, 'tx': 598.127, 'ty': 563.950,
                 'quality': 'image-derived'}


def write_json(path, value):
    path.write_text(json.dumps(value, ensure_ascii=False, separators=(',', ':')),
                    encoding='utf-8')


def extract_basemap(path, destination):
    image = Image.new('RGB', (2048, 2048))
    with zipfile.ZipFile(path) as archive:
        for row in range(2):
            for col in range(2):
                image.paste(texture(archive.read(f'1-{row}-{col}.swatchbin')),
                            (col * 1024, row * 1024))
        overview = texture(archive.read('0-0-0.swatchbin'))
    diff = ImageChops.difference(image.resize(overview.size), overview)
    mean_error = sum(ImageStat.Stat(diff).mean) / 3
    if mean_error > 15:
        raise ValueError(f'{path.name}: tiles disagree with overview ({mean_error:.2f})')
    image.save(destination, quality=88, optimize=True)
    return {'sha256': hashlib.sha256(path.read_bytes()).hexdigest(),
            'tileOverviewMeanError': round(mean_error, 3)}


def extract(media, output):
    road = parse_wvan_file(media / ROAD_SOURCE)
    graph = compile_graph_dict(build_graph(road, enforce_no_left_turn=True))
    graph['format'] = 'fh5-navgraph-v1'
    graph['mapTransform'] = MAP_TRANSFORM

    places = []
    failures = {}
    track_dir = media / 'OpenWorld/hendrix/AITracks'
    for path in sorted(track_dir.glob('Route*.nav')):
        try:
            route = parse_wvan_file(path)
            point = route.points[route.point_sequence[0]]
        except (Fh6NavError, IndexError) as error:
            failures[path.name] = str(error).replace(f'{path}: ', '')
            continue
        places.append({'id': path.stem, 'name': path.stem, 'category': '赛道',
                       'x': point.x, 'y': point.y, 'z': point.z,
                       'quality': 'route_geometry', 'note': '游戏赛道几何起点'})
    if not places:
        raise ValueError(f'No route starts could be read from {track_dir}')

    output.mkdir(parents=True, exist_ok=True)
    basemaps = {}
    for season in SEASONS:
        source = media / f'UI/Textures/Data_Bound/Map_Hendrix_{season}.zip'
        basemaps[season] = extract_basemap(source, output / f'map_{season.lower()}.jpg')
    write_json(output / 'navgraph.json', graph)
    write_json(output / 'places.json', places)
    return {'roadSource': str(ROAD_SOURCE), 'roadSha256': road.source_sha256,
            'stats': graph['stats'], 'basemaps': basemaps, 'mapTransform': MAP_TRANSFORM,
            'routeGeometryAnchors': len(places), 'routeParseFailures': failures}


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--media', type=Path, required=True)
    parser.add_argument('--out', type=Path, default=Path('flutter_app/assets/map_fh5'))
    parser.add_argument('--report', type=Path, default=Path('artifacts/fh5-map-extraction.json'))
    args = parser.parse_args()
    if args.out.resolve().is_relative_to(args.media.resolve()) or args.report.resolve().is_relative_to(args.media.resolve()):
        parser.error('Output must be outside the game media directory')
    report = extract(args.media, args.out)
    args.report.parent.mkdir(parents=True, exist_ok=True)
    args.report.write_text(json.dumps(report, ensure_ascii=False, indent=2), encoding='utf-8')
    print(f"{report['stats']} | {report['routeGeometryAnchors']} route starts | "
          f"{len(report['routeParseFailures'])} rejected | report: {args.report}")
