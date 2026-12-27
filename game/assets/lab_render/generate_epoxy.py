"""Deterministic, tileable PBR maps for the original ChemLab bench material.
All content is procedural, no external textures.
"""
import math
import random
import struct
import zlib
from pathlib import Path

N = 256
random.seed(1407)
# Periodic low-frequency structure plus random high-frequency micro-grain.
terms = [(random.randint(1, 16), random.randint(1, 16), random.uniform(0, math.tau),
          random.uniform(.009, .036)) for _ in range(24)]
field = []
for y in range(N):
    for x in range(N):
        v = (sum(a*math.sin(math.tau*(fx*x+fy*y)/N+p) for fx,fy,p,a in terms)
             + random.uniform(-.025,.025))
        field.append(v)

def png(name, rgb):
    def chunk(key, data):
        return struct.pack('>I',len(data))+key+data+struct.pack('>I',zlib.crc32(key+data)&0xffffffff)
    rows = b''.join(b'\0'+bytes(rgb[y*N*3:(y+1)*N*3]) for y in range(N))
    out = b'\x89PNG\r\n\x1a\n'+chunk(b'IHDR',struct.pack('>2I5B',N,N,8,2,0,0,0))
    out += chunk(b'IDAT',zlib.compress(rows,9))+chunk(b'IEND',b'')
    (Path(__file__).parent / name).write_bytes(out)

def clamp(x): return max(0,min(255,round(x)))
albedo=[]; normal=[]; roughness=[]
for y in range(N):
    for x in range(N):
        i=y*N+x; n=field[i]
        # An epoxy-resin worktop has fine light and dark specks, not marble veins.
        speck = 0.10 if random.random() < .010 else 0
        tone=.70+n*.27+speck
        albedo.extend([clamp(tone*255)]*3)
        dx=(field[y*N+(x+1)%N]-field[y*N+(x-1)%N])*.32
        dy=(field[((y+1)%N)*N+x]-field[((y-1)%N)*N+x])*.32
        inv=1/math.sqrt(dx*dx+dy*dy+1)
        normal.extend([clamp((c*.5+.5)*255) for c in (-dx*inv,-dy*inv,inv)])
        roughness.extend([clamp((.36+n*.32)*255)]*3)
png('epoxy_albedo.png',albedo)
png('epoxy_normal.png',normal)
png('epoxy_roughness.png',roughness)
