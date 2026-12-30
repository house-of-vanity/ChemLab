"""Bake the Compatibility wall irradiance from the actual neon tube paths.

A finite two-scale Gaussian profile approximates a long diffuse source. No
runtime per-light disks, framebuffer blur, or arbitrary painted outlines.
"""
from pathlib import Path
from math import exp, ceil, floor
import struct, zlib, re
root=Path(__file__).resolve().parents[1]
source=(root/"game/lab_neon_sign.gd").read_text(encoding="utf-8")
width,height=512,256
span_x,span_y=6.4,3.2
def path(numbers):
    n=[float(x) for x in re.findall(r"-?\d+(?:\.\d+)?",numbers)]
    point=lambda x,y:((x-480)*.005,(205-y)*.005)
    p=point(*n[:2]); out=[p]
    for j in range(2,len(n),6):
        a,b,c=(point(*n[k:k+2]) for k in range(j,j+6,2))
        for i in range(1,41):
            t=i/40;u=1-t
            out.append(tuple(u**3*p[k]+3*u*u*t*a[k]+3*u*t*t*b[k]+t**3*c[k] for k in range(2)))
        p=c
    return out
outline=path(re.search(r"outline=_curve\(\[([^\]]+)",source)[1])
letters=[path(s) for s in re.findall(r"paths\.append\(_curve\(\[([^\]]+)",source)]
assert len(letters)==8
def field(paths):
    field=[1.0]*(width*height)
    radius=.83
    for points in paths:
        for a,b in zip(points,points[1:]):
            ax,ay=a; bx,by=b; dx=bx-ax;dy=by-ay; l2=dx*dx+dy*dy
            if l2<=1e-12: continue
            x0=max(0,floor((min(ax,bx)-radius+span_x/2)*width/span_x))
            x1=min(width,ceil((max(ax,bx)+radius+span_x/2)*width/span_x))
            y0=max(0,floor((span_y/2-max(ay,by)-radius)*height/span_y))
            y1=min(height,ceil((span_y/2-min(ay,by)+radius)*height/span_y))
            for y in range(y0,y1):
                py=span_y/2-(y+.5)*span_y/height-ay
                for x in range(x0,x1):
                    px=(x+.5)*span_x/width-span_x/2-ax
                    t=max(0.,min(1.,(px*dx+py*dy)/l2))
                    ds=(px-t*dx)**2+(py-t*dy)**2
                    i=y*width+x
                    if ds<field[i]:field[i]=ds
    return field
def glow(d2):
    # C1-smooth finite support, prevents any straight texture border.
    f=max(0.,min(1.,(.83**2-d2)/(.83**2-.55**2)))
    return (.54*exp(-d2/(2*.115**2))+.46*exp(-d2/(2*.31**2)))*f*f*(3-2*f)
pink,white=field([outline]),field(letters)
rows=[]
for y in range(height):
    row=bytearray([0])
    for i in range(y*width,(y+1)*width):
        p=.22*glow(pink[i]); w=.15*glow(white[i])
        rgb=(p+w*.82,p*.10+w*.86,p*.32+w)
        row.extend(bytes([round(255*v) for v in rgb]+[255]))
    rows.append(row)
def chunk(tag,data):
    return struct.pack(">I",len(data))+tag+data+struct.pack(">I",zlib.crc32(tag+data))
png=b"\x89PNG\r\n\x1a\n"+chunk(b"IHDR",struct.pack(">2I5B",width,height,8,6,0,0,0))+chunk(b"IDAT",zlib.compress(b"".join(rows),9))+chunk(b"IEND",b"")
(root/"game/assets/lab_render/neon_wall_halo.png").write_bytes(png)
