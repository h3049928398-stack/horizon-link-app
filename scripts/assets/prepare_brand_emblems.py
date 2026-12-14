"""Decode existing manufacturer emblems from local FH6 HiRes archives, without resizing.

Only existing PNG codes are eligible. No game files are written. Presentation
hints are independent of PNG pixels: tint/outline are renderer-only operations.
"""
import argparse
from collections import Counter
from contextlib import ExitStack
from hashlib import sha256
from io import BytesIO
import json
from pathlib import Path
from zipfile import ZipFile
import re
import struct
from PIL import Image

ARCHIVE = re.compile(r'RC\d+HiRes\.zip', re.I)
MEMBER = re.compile(r'L_Manu_Logo_([A-Z0-9]+)\.swatchbin')
RULES = {
    'boundsAlphaMinimum': 32, 'statisticsAlphaMinimum': 128,
    'neutralMaxChannelSpread': 20, 'whiteMinimumChannel': 220,
    'tint': 'coloredFraction <= 0.005 and whiteFraction >= 0.70 and luminanceP10 >= 190',
    'outline': 'not tint and whiteFraction >= 0.03',
    'note': 'Fractions count opaque-enough pixels, not transparent RGB; dark/metal-grey pixels keep RGB. No PNG recoloring.',
}


def decode_swatch(data):
    if len(data) < 140 or data[:4] != b'burG':
        raise ValueError('Invalid swatch header')
    offset, = struct.unpack_from('<I', data, 32)
    width, height = struct.unpack_from('<II', data, 76)
    if offset != 140 or not (0 < width <= 4096 and 0 < height <= 4096):
        raise ValueError('Invalid payload offset or dimensions')
    payload = data[offset:]
    if len(payload) != ((width+3)//4)*((height+3)//4)*16:
        raise ValueError('Invalid BC7 block payload length')
    if any(payload[i] == 0 for i in range(0,len(payload),16)):
        raise ValueError('Invalid BC7 mode (all eight mode bits unset)')
    return Image.frombytes('RGBA',(width,height),payload,'bcn',(7,'BC7'))


def statistics(image):
    colors=Counter((r,g,b) for r,g,b,a in image.get_flattened_data() if a >= 128)
    count=sum(colors.values())
    if not count:
        # Keep legal translucent custom PNGs; absent opaque samples cannot justify tint.
        return dict(pixelCount=0, whiteFraction=0, coloredFraction=0,
                    meanChannelSpread=0, luminanceP10=0, luminanceP50=0,
                    luminanceP90=0, luminanceHistogram=[0]*256)
    white=sum(n for rgb,n in colors.items() if min(rgb)>=220)
    colored=sum(n for rgb,n in colors.items() if max(rgb)-min(rgb)>20)
    histogram=[0]*256
    spreads=0
    for (r,g,b),n in colors.items():
        histogram[round(.2126*r+.7152*g+.0722*b)]+=n
        spreads+=(max(r,g,b)-min(r,g,b))*n
    def percentile(fraction):
        total=0
        for value,n in enumerate(histogram):
            total+=n
            if total >= count*fraction: return value
    return dict(pixelCount=count,whiteFraction=white/count,coloredFraction=colored/count,
                meanChannelSpread=spreads/count,luminanceP10=percentile(.1),
                luminanceP50=percentile(.5),luminanceP90=percentile(.9),
                luminanceHistogram=histogram)


def presentation(image, stats=None):
    stats=stats or statistics(image)
    bbox=image.getchannel('A').point(lambda a:255 if a>=32 else 0).getbbox()
    if bbox is None: raise ValueError('Empty emblem')
    tint=(stats['coloredFraction']<=.005 and stats['whiteFraction']>=.70
          and stats['luminanceP10']>=190)
    return dict(width=image.width,height=image.height,
                bounds=[round(v/d,7) for v,d in zip(bbox,(image.width,image.height)*2)],
                lightTint=tint,lightOutline=not tint and stats['whiteFraction']>=.03)


def prepare(media, assets, audit_path):
    files=sorted(assets.glob('*.png'))
    allowed={p.stem for p in files}
    staged=[]
    with ExitStack() as stack:
        sources={}
        for path in sorted(media.iterdir()):
            if not ARCHIVE.fullmatch(path.name): continue
            archive=stack.enter_context(ZipFile(path))
            for member in archive.namelist():
                match=MEMBER.fullmatch(member)
                if not match or match[1] not in allowed: continue
                code=match[1]
                if code in sources: raise ValueError('Ambiguous L source: '+code)
                sources[code]=(path,archive,member)
        for path in files:
            record=dict(code=path.stem,previousPngSha256=sha256(path.read_bytes()).hexdigest())
            source=sources.get(path.stem)
            if source:
                archive_path,archive,member=source
                data=archive.read(member)
                image=decode_swatch(data)
                buffer=BytesIO(); image.save(buffer,'PNG')
                png=buffer.getvalue()
                # PNG must be a lossless transport of every original RGBA byte.
                with Image.open(BytesIO(png)) as check:
                    if check.mode!='RGBA' or check.size!=image.size or check.tobytes()!=image.tobytes():
                        raise ValueError('PNG did not preserve native RGBA')
                record.update(archive=str(archive_path.resolve()),member=member,
                              sourceSha256=sha256(data).hexdigest(),status='upgraded')
            else:
                png=path.read_bytes()
                with Image.open(BytesIO(png)) as original: image=original.convert('RGBA')
                record.update(archive=None,member=None,sourceSha256=None,status='preserved-no-L-source')
            stats=statistics(image)
            info=presentation(image,stats)
            record.update(info,statistics=stats,pngSha256=sha256(png).hexdigest(),bytes=len(png),
                          rgbaSha256=sha256(image.tobytes()).hexdigest(),
                          alphaSha256=sha256(image.getchannel('A').tobytes()).hexdigest())
            staged.append((path,png,info,record))
    for path,png,_,record in staged:
        if record['status']=='upgraded': path.write_bytes(png)
    metadata={'version':1,'emblems':{p.stem:info for p,_,info,_ in staged}}
    (assets/'presentation.json').write_text(json.dumps(metadata,indent=2)+'\n',encoding='utf-8')
    audit=dict(version=1,rules=RULES,replaced=sum(r['status']=='upgraded' for _,_,_,r in staged),
               preserved=sum(r['status']!='upgraded' for _,_,_,r in staged),
               totalPngBytes=sum(len(png) for _,png,_,_ in staged),objects=[r for _,_,_,r in staged])
    audit_path.parent.mkdir(parents=True,exist_ok=True)
    audit_path.write_text(json.dumps(audit,indent=2)+'\n',encoding='utf-8')
    return audit


if __name__=='__main__':
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--media',type=Path,required=True,help='FH6 media/Stripped directory (read only)')
    parser.add_argument('--assets',type=Path,default=Path('flutter_app/assets/brands'))
    parser.add_argument('--audit',type=Path,required=True)
    args=parser.parse_args()
    result=prepare(args.media,args.assets,args.audit)
    print(json.dumps({k:v for k,v in result.items() if k not in ('objects','rules')}))
