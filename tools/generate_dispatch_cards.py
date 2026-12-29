#!/usr/bin/env python3
"""Original arcade dispatch illustrations; six portraits use the actual authored GLBs.
Use --variants-only to regenerate only the updated six figures.
"""
from PIL import Image, ImageDraw
from pathlib import Path
import math, json, struct, io, sys
import numpy as np
OUT=Path(__file__).resolve().parents[1]/"assets/ui/dispatch"
OUT.mkdir(parents=True,exist_ok=True)
pal={"I":"#d4ad83","S":"#e7cb75","B":"#bc9d84","D":"#80c9df","R":"#ecad62","C":"#73d3b9","V":"#9dcbab","H":"#b9a2c9","M":"#d7b4e7","T":"#dfa37e"}
def rgb(h):return tuple(bytes.fromhex(h[1:]))

# Our six compact, unindexed original GLBs have embedded textures. Draw their
# actual facets using one orthographic light/view, so portraits reflect the
# same shape as the unit rather than a generic recoloured symbol.
ROLE_MODELS={"S":"runner","R":"spark","H":"heavy","V":"shield","C":"shade","M":"moth"}

def role_portrait(draw, code, ss):
    path=OUT.parents[1]/"art"/"enemies"/(ROLE_MODELS[code]+".glb")
    data=path.read_bytes()
    json_size=struct.unpack_from('<I',data,12)[0]
    doc=json.loads(data[20:20+json_size]); payload=data[28+json_size:]
    pitch,yaw=np.deg2rad([39,36]);eye=np.array([math.cos(pitch)*math.sin(yaw),math.sin(pitch),math.cos(pitch)*math.cos(yaw)])
    right=np.array([math.cos(yaw),0,-math.sin(yaw)]);up=np.cross(eye,right)
    light_dir=np.array([.38,.88,.29]); light_dir/=np.linalg.norm(light_dir)
    triangles=[]
    for mesh in doc['meshes']:
        for p in mesh['primitives']:
            a=doc['accessors'][p['attributes']['POSITION']]; v=doc['bufferViews'][a['bufferView']]
            vertices=np.frombuffer(payload,dtype='<f4',count=a['count']*3,offset=v.get('byteOffset',0)).reshape(-1,3)
            material=doc['materials'][p['material']]
            tex_id=material['pbrMetallicRoughness']['baseColorTexture']['index']
            v=doc['bufferViews'][doc['images'][doc['textures'][tex_id]['source']]['bufferView']]
            texture=Image.open(io.BytesIO(payload[v['byteOffset']:v['byteOffset']+v['byteLength']])).convert('RGB')
            color=np.asarray(texture,dtype=float).mean(axis=(0,1))
            for tri in vertices.reshape(-1,3,3):
                normal=np.cross(tri[1]-tri[0],tri[2]-tri[0]); n=np.linalg.norm(normal)
                if n<1e-8:continue
                normal/=n
                shade=.66+.47*max(0.,float(normal@light_dir))
                rgb_color=np.clip(color*shade,0,255).astype(int)
                xy=np.stack((tri@right,-tri@up),axis=1)
                triangles.append((float((tri@eye).mean()),xy,tuple(rgb_color)))
    all_xy=np.concatenate([xy for _,xy,_ in triangles]);lo,hi=all_xy.min(0),all_xy.max(0)
    span=hi-lo; scale=min(64.0/span[0],55.0/span[1]); center=(lo+hi)*.5
    offset=np.array([48.,48. if code in ('C','M') else 49.])
    for _,xy,c in sorted(triangles,key=lambda t:t[0]):
        pts=(xy-center)*scale+offset
        draw.polygon([tuple(np.rint(v*ss).astype(int)) for v in pts], fill=c)

selected={code:col for code,col in pal.items() if '--variants-only' not in sys.argv or code in ROLE_MODELS}
for code,hexcol in selected.items():
    c=rgb(hexcol); dark=tuple(int(x*.37) for x in c); mid=tuple(int(x*.72) for x in c); light=tuple(min(255,int(x*.65+255*.35)) for x in c)
    ss=3; im=Image.new("RGBA",(96*ss,96*ss)); d=ImageDraw.Draw(im)
    def poly(a,f):d.polygon([(round(x*ss),round(y*ss)) for x,y in a],fill=f)
    def line(a,f,w=1):d.line([(round(x*ss),round(y*ss)) for x,y in a],fill=f,width=int(w*ss),joint="curve")
    def ell(a,f,o=None,w=1):d.ellipse(tuple(round(x*ss) for x in a),fill=f,outline=o,width=w*ss)
    def box(x,y,w,h,z):
        # Isometric-lifted abstract arcade silhouette, not an engineering model.
        a=[(x,y),(x+w,y-8),(x+w+h,y+7),(x+h,y+15)]
        poly(a,light); poly([a[3],a[2],(a[2][0],a[2][1]+z),(a[3][0],a[3][1]+z)],mid)
        poly([a[0],a[3],(a[3][0],a[3][1]+z),(a[0][0],a[0][1]+z)],dark)
    ell((7,13,89,87),(9,20,25,220),(84,111,113,255),1)
    ell((10,16,86,84),(28,48,51,255),(*c,200),1)
    for k in range(5):line([(16,31+k*11),(80,31+k*11)],(67,93,91,95),1)
    ell((20,67,77,80),(8,18,22,150))
    if code in ROLE_MODELS:
        role_portrait(d,code,ss)
    elif code in "ISR":
        for x,y in [(39,64),(53,61)]:box(x,y,11,5,7)
        box(34,43,22,10,20); ell((40,27,57,45),c,dark,1)
        if code=="R":
            box(29,43,9,6,17); line([(27,42),(20,38)],light,3); line([(28,49),(17,49)],light,2)
        elif code=="S":
            line([(25,50),(15,56)],light,3); line([(26,60),(19,64)],light,2)
    elif code in "DCM":
        for side in (-1,1):
            wing=[(48,43),(48+side*25,33),(48+side*34,42),(48+side*16,56),(48,55)]
            poly(wing,c);line(wing+[wing[0]],light,2)
            if code=="M":
                ell((48+side*27-5,33,48+side*27+5,43),mid,light,1)
                ell((48+side*18-4,56,48+side*18+4,64),dark,light,1)
        box(37,45,19,9,9)
        poly([(48,40),(56,48),(48,56),(39,48)],light)
        if code=="C":line([(17,68),(79,68)],(*c,160),1)
    else:
        box(22,51,41,12,13)
        box(28,43,34,11,10)
        if code=="V":
            poly([(59,37),(75,45),(75,64),(59,59)],c);line([(59,37),(75,45),(75,64),(59,59),(59,37)],light,2)
        elif code=="H":
            box(28,35,23,9,14); line([(29,62),(61,56)],dark,4)
        elif code=="T":
            box(36,33,23,8,11);line([(52,39),(75,28)],light,5)
        else:
            box(33,38,19,8,8)
    for x,y in [(17,25),(79,25),(17,75),(79,75)]:ell((x-1.6,y-1.6,x+1.6,y+1.6),c)
    im.resize((192,192),Image.Resampling.LANCZOS).save(OUT/f"{code.lower()}.png",optimize=True)
print("Created",len(selected),"original dispatch illustrations")
