#!/usr/bin/env python3
"""Original arcade dispatch illustrations; all fourteen portraits use the actual game GLBs.
Use --variants-only for the six special ordinary figures, --briefing-only
for the four base and four boss previews.
"""
from PIL import Image, ImageDraw
from pathlib import Path
import math, json, struct, io, sys
import numpy as np
OUT=Path(__file__).resolve().parents[1]/"assets/ui/dispatch"
OUT.mkdir(parents=True,exist_ok=True)
pal={"I":"#d4ad83","S":"#e7cb75","B":"#bc9d84","D":"#80c9df","R":"#ecad62","C":"#73d3b9","V":"#9dcbab","H":"#b9a2c9","M":"#d7b4e7","T":"#dfa37e","X":"#f8a363","Y":"#b9d1c9","Z":"#e4b7f5","Q":"#f6bafa"}
def rgb(h):return tuple(bytes.fromhex(h[1:]))

# Draw the actual game model geometry, including the base units' node transforms.
VARIANT_CODES=("S","R","H","V","C","M")
ROLE_MODELS={"I":"infantry","B":"apc","D":"drone","T":"tank","S":"runner","R":"spark","H":"heavy","V":"shield","C":"shade","M":"moth","X":"colossus","Y":"obelisk","Z":"raven","Q":"mirage"}

def node_matrix(node):
    if 'matrix' in node:
        return np.array(node['matrix'],dtype=float).reshape((4,4)).T
    x,y,z,w=node.get('rotation',[0,0,0,1]); scale=np.array(node.get('scale',[1,1,1]))
    rot=np.array([[1-2*(y*y+z*z),2*(x*y-z*w),2*(x*z+y*w)],
                  [2*(x*y+z*w),1-2*(x*x+z*z),2*(y*z-x*w)],
                  [2*(x*z-y*w),2*(y*z+x*w),1-2*(x*x+y*y)]])
    result=np.eye(4);result[:3,:3]=rot@np.diag(scale);result[:3,3]=node.get('translation',[0,0,0])
    return result

def scene_meshes(doc):
    def walk(index, parent):
        node=doc['nodes'][index];world=parent@node_matrix(node)
        if 'mesh' in node:
            yield doc['meshes'][node['mesh']],world
        for child in node.get('children',[]):
            yield from walk(child,world)
    for node in doc['scenes'][doc.get('scene',0)]['nodes']:
        yield from walk(node,np.eye(4))

def role_portrait(draw, code, ss):
    path=OUT.parents[1]/"art"/"enemies"/(ROLE_MODELS[code]+".glb")
    data=path.read_bytes()
    json_size=struct.unpack_from('<I',data,12)[0]
    doc=json.loads(data[20:20+json_size]); payload=data[28+json_size:]
    pitch,yaw=np.deg2rad([39,36]);eye=np.array([math.cos(pitch)*math.sin(yaw),math.sin(pitch),math.cos(pitch)*math.cos(yaw)])
    right=np.array([math.cos(yaw),0,-math.sin(yaw)]);up=np.cross(eye,right)
    light_dir=np.array([.38,.88,.29]); light_dir/=np.linalg.norm(light_dir)
    triangles=[]
    for mesh,transform in scene_meshes(doc):
        for p in mesh['primitives']:
            a=doc['accessors'][p['attributes']['POSITION']]; v=doc['bufferViews'][a['bufferView']]
            vertices=np.frombuffer(payload,dtype='<f4',count=a['count']*3,offset=v.get('byteOffset',0)+a.get('byteOffset',0)).reshape(-1,3)
            if not np.array_equal(transform,np.eye(4)):
                vertices=vertices@transform[:3,:3].T+transform[:3,3]
            material=doc['materials'][p['material']]['pbrMetallicRoughness']
            if 'baseColorTexture' in material:
                tex_id=material['baseColorTexture']['index']
                v=doc['bufferViews'][doc['images'][doc['textures'][tex_id]['source']]['bufferView']]
                texture=Image.open(io.BytesIO(payload[v['byteOffset']:v['byteOffset']+v['byteLength']])).convert('RGB')
                color=np.asarray(texture,dtype=float).mean(axis=(0,1))
            else:
                linear=np.array(material.get('baseColorFactor',[1,1,1,1])[:3],dtype=float)
                color=255*np.where(linear<=.0031308,12.92*linear,1.055*np.power(linear,1/2.4)-.055)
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

selected={code:col for code,col in pal.items() if ('--variants-only' not in sys.argv or code in VARIANT_CODES) and ('--briefing-only' not in sys.argv or code not in VARIANT_CODES)}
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
    role_portrait(d,code,ss)
    for x,y in [(17,25),(79,25),(17,75),(79,75)]:ell((x-1.6,y-1.6,x+1.6,y+1.6),c)
    im.resize((192,192),Image.Resampling.LANCZOS).save(OUT/f"{code.lower()}.png",optimize=True)
print("Created",len(selected),"original dispatch illustrations")
