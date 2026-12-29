#!/usr/bin/env python3
"""Deterministic, original illustrated levels and purely decorative arcade figures.
Run from anywhere with Python, Pillow and numpy. Rebuilds the nine new map PNGs
and seven unique enemy GLBs; the original river artwork is not modified.
Use --variants-only to regenerate only the six updated ordinary role figures.
"""
from pathlib import Path
import math, random, json, struct, io, sys
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

ROOT=Path(__file__).resolve().parents[1]
W,H=1280,720
MAPS={
 # route, six build points, light terrain, dark terrain, accent
 'port': ([(0,540),(380,540),(380,180),(910,180),(910,540),(1280,540)],[(200,450),(470,400),(520,90),(790,270),(1000,350),(1130,630)],'#c0bba4','#8d947f','#a28561'),
 'canyon': ([(0,160),(840,160),(840,340),(330,340),(330,540),(1280,540)],[(165,250),(490,245),(940,245),(220,450),(650,435),(1100,630)],'#daa36a','#aa694c','#c48652'),
 'tundra': ([(0,200),(1060,200),(1060,540),(1280,540)],[(135,300),(360,100),(590,300),(845,100),(960,410),(1130,630)],'#dce7dc','#879f9b','#aec6c7'),
 'marsh': ([(0,370),(220,370),(220,180),(510,180),(510,470),(800,470),(800,240),(1050,240),(1050,540),(1280,540)],[(110,275),(365,270),(410,415),(675,375),(922,340),(1150,440)],'#a5a05e','#586f50','#7b8d51'),
 'forest': ([(0,540),(290,540),(290,180),(690,180),(690,330),(1020,330),(1020,540),(1280,540)],[(120,440),(380,450),(510,265),(800,240),(925,410),(1160,630)],'#adb36e','#526e4a','#748b53'),
 'station': ([(0,330),(240,330),(240,120),(800,120),(800,570),(1280,570)],[(130,220),(360,210),(590,210),(710,400),(920,490),(1170,650)],'#bec4a8','#7f927a','#acaa85'),
 'quarry': ([(0,130),(1000,130),(1000,310),(420,310),(420,550),(1280,550)],[(170,220),(590,220),(890,220),(320,430),(680,460),(1100,640)],'#d1c5a6','#9b947d','#b29b77'),
 'islands': ([(0,435),(230,435),(230,240),(490,240),(490,490),(780,490),(780,170),(1100,170),(1100,490),(1280,490)],[(125,345),(365,315),(380,560),(665,405),(875,260),(1190,395)],'#aab979','#5f815c','#83a16a'),
 'ridge': ([(0,170),(200,170),(200,300),(470,300),(470,155),(900,155),(900,490),(1280,490)],[(110,260),(300,230),(560,240),(790,240),(1020,400),(1170,580)],'#b6bd9c','#657d71','#92a485'),
}

def rgb(x):
 return tuple(bytes.fromhex(x.lstrip('#'))) if isinstance(x,str) else tuple(x)
def mix(a,b,t):
 return tuple(int(np.clip(x*(1-t)+y*t,0,255)) for x,y in zip(rgb(a),rgb(b)))

def noise(seed,scales=(8,23,70,190),weights=(.45,.3,.16,.09)):
 rng=np.random.default_rng(seed); out=np.zeros((H,W),np.float32)
 for s,t in zip(scales,weights):
  n=Image.fromarray(np.uint8(rng.random((max(2,round(s*H/W)),s))*255)).resize((W,H),Image.Resampling.BICUBIC)
  out += np.asarray(n,dtype=np.float32)*t/255
 return out

def textured(seed,light,dark,accent):
 v=noise(seed); n=noise(seed+777,(30,100,330),(0.37,0.34,0.29))
 base=np.array(rgb(dark))[None,None,:]*(1-v[:,:,None])+np.array(rgb(light))[None,None,:]*v[:,:,None]
 base=base*.88+np.array(rgb(accent))[None,None,:]*.12
 yy,xx=np.mgrid[0:H,0:W]; lightv=1.02+0.07*(1-yy/H)-0.055*((xx-W/2)/(W/2))**2-0.07*((yy-H/2)/(H/2))**2
 base=base*lightv[:,:,None]+(n[:,:,None]-.5)*18
 return Image.fromarray(np.uint8(np.clip(base,0,255)))

def line_distance(x,y,p,q):
 a,b=p; c,d=q; t=max(0,min(1,((x-a)*(c-a)+(y-b)*(d-b))/((c-a)**2+(d-b)**2)))
 return math.hypot(x-a-t*(c-a),y-b-t*(d-b))

def valid(x,y,r,route,slots):
 return min(line_distance(x,y,a,b) for a,b in zip(route,route[1:]))>r+42 and all(math.hypot(x-a,y-b)>r+49 for a,b in slots)

def organic_poly(cx,cy,rx,ry,rng,n=30,vari=.18):
 return [(cx+math.cos(a*math.tau/n)*rx*rng.uniform(1-vari,1+vari),cy+math.sin(a*math.tau/n)*ry*rng.uniform(1-vari,1+vari)) for a in range(n)]

def water_mask(name,rng):
 m=Image.new('L',(W,H)); d=ImageDraw.Draw(m)
 if name=='port':
  d.polygon([(0,0),(325,0),(325,99),(190,99),(190,216),(326,216),(326,354),(150,354),(150,407),(0,407)],fill=255)
 elif name=='marsh':
  for p in [(80,92,140,68),(620,80,150,55),(705,585,95,115),(1115,80,115,98),(85,620,130,100),(1230,630,65,58),(585,300,75,92),(870,530,88,38)]:
   d.polygon(organic_poly(*p,rng),fill=255)
 elif name=='islands':
  d.rectangle((0,0,W,H),fill=255)
  for p in [(80,400,280,185),(335,210,210,155),(455,561,225,147),(690,390,162,165),(935,160,210,185),(1250,436,205,185)]:
   d.polygon(organic_poly(*p,rng,vari=.10),fill=0)
 elif name=='tundra':
  for p in [(132,490,128,75),(466,490,160,76),(740,570,115,58),(1240,260,125,155)]:
   d.polygon(organic_poly(*p,rng),fill=255)
 elif name=='forest':
  d.polygon(organic_poly(1090,118,112,77,rng),fill=255)
  d.polygon(organic_poly(575,631,155,60,rng),fill=255)
 elif name=='quarry':
  d.polygon(organic_poly(180,630,165,85,rng),fill=255)
 elif name=='ridge':
  d.polygon(organic_poly(610,530,155,84,rng),fill=255)
 return m

def add_water(im,name,mask,seed,rng):
 if not mask.getbbox(): return
 # sandy / icy / stony bank, dark wet rim and narrow highlights
 palette={'tundra':('#e9eeeb','#9ab8bb','#87b8c5','#527f94'), 'marsh':('#a9a368','#596f48','#4d7770','#285855'),'port':('#b7b3a5','#777e76','#609892','#326b70'),'quarry':('#c7b78d','#a49372','#58928c','#34666a'),'ridge':('#9ba59a','#6c8c88','#79aeb9','#406f82'),'islands':('#b8bd84','#778f60','#65a5a0','#2d6c77'),'forest':('#a3a773','#526d4e','#61989a','#2e6670')}[name]
 shore=mask.filter(ImageFilter.MaxFilter(17)); rim=mask.filter(ImageFilter.MaxFilter(7)); im.paste(rgb(palette[0]),mask=shore); im.paste(rgb(palette[1]),mask=rim)
 water=textured(seed+3,palette[2],palette[3],palette[2]); im.paste(water,mask=mask)
 layer=Image.new('RGBA',(W,H)); d=ImageDraw.Draw(layer)
 for _ in range(750):
  x=rng.randrange(W); y=rng.randrange(H)
  if mask.getpixel((x,y)):
   l=rng.randrange(8,38); col=mix(palette[2], '#f0f9e9', rng.uniform(.14,.55))
   d.line([(x,y),(x+l*.42,y-1),(x+l*.8,y),(x+l,y+1)],fill=(*col,rng.randint(35,120)),width=rng.choice([1,1,2]))
 a=np.minimum(np.asarray(layer.getchannel('A')),np.asarray(mask)); layer.putalpha(Image.fromarray(a)); im.paste(layer,mask=layer.getchannel('A'))

def ellipse(d,x,y,rx,ry,col):
 d.ellipse((int(x-rx),int(y-ry),int(x+rx),int(y+ry)),fill=col)

def pine(d,x,y,s,rng,snow=False):
 # Layered foliage silhouette with jagged branches, warm highlights and a trunk.
 shadow='#48604b' if not snow else '#849f9f'
 ellipse(d,x+s*.42,y+s*.09,s*.76,s*.22,shadow)
 ellipse(d,x+s*.11,y+s*.06,s*.42,s*.14,mix(shadow,'#304b40',.18))
 d.polygon([(x-2,y),(x+3,y),(x+3,y-s*.48),(x-2,y-s*.45)],fill='#675140' if not snow else '#7c7261')
 green=('#305b43','#3c6b49','#577b51','#778e55') if not snow else ('#506f69','#6f9691','#aecac3','#e3e9d8')
 for j in range(5):
  t=j/5; cy=y-s*(.21+t*.45); w=s*(.43-t*.24); top=cy-s*.40
  left=[(x,top),(x-w*.25,cy-s*.15),(x-w*.18,cy-s*.10),(x-w*.68,cy-s*.065),(x-w*.58,cy-s*.015),(x-w,cy),(x-w*.78,cy+s*.045),(x-w*.46,cy+s*.035),(x-w*.51,cy+s*.085),(x,cy-s*.015)]
  right=[(x,top),(x+w*.49,cy-s*.16),(x+w*.37,cy-s*.09),(x+w*.81,cy-s*.055),(x+w*.7,cy-s*.01),(x+w*.95,cy),(x+w*.55,cy+s*.05),(x+w*.61,cy+s*.08),(x,cy-s*.015)]
  d.polygon(left,fill=mix(green[j%3+1],green[2],.22));d.polygon(right,fill=green[j%2]);
  for k in range(3):
   t2=(k+1)/4;xx=x-w*t2*.86; yy=cy-s*.022-(1-t2)*s*.17
   col=green[-1] if snow else mix(green[-1],green[1],rng.uniform(.10,.45))
   d.line([(xx-w*.15,yy+s*.035),(xx,yy),(xx+w*.11,yy-s*.045)],fill=col,width=max(1,int(s*.032)))
  if snow:d.line([(x+w*.7,cy),(x+w*.35,cy-s*.04),(x+w*.17,cy-s*.08)],fill=green[2],width=max(1,int(s*.035)))
 d.line([(x,y-s*.93),(x-1,y-s*.77)],fill=green[-1],width=1)

def rock(d,x,y,s,rng,base='#8a8973',snow=False):
 ellipse(d,x+s*.19,y+s*.14,s*.69,s*.26,'#63746a' if snow else '#7a765c')
 p=[(x-s*.65,y-s*.1),(x-s*.38,y-s*.52),(x+s*.2,y-s*.64),(x+s*.62,y-s*.19),(x+s*.4,y+s*.12),(x-s*.3,y+s*.18)]
 d.polygon(p,fill=mix(base,'#2e423e',.30)); d.polygon([p[0],p[1],p[2],(x+s*.06,y-s*.17),p[5]],fill=mix(base,'#ffffe1',.21)); d.polygon([p[2],p[3],p[4],(x+s*.06,y-s*.17)],fill=mix(base,'#4e5850',.18));d.line([p[1],p[2]],fill=mix(base,'#f4efd6',.4),width=1)
 if snow:d.polygon([p[1],p[2],p[3],(x+s*.21,y-s*.2),(x-s*.1,y-s*.25)],fill='#dce6da')

def shrub(d,x,y,s,rng,base='#698850'):
 ellipse(d,x+s*.22,y+s*.15,s*.8,s*.36,mix(base,'#314639',.36))
 for i in range(6):
  a=rng.uniform(0,math.tau);r=rng.uniform(0,s*.65);xx=x+math.cos(a)*r;yy=y+math.sin(a)*r*.53
  ellipse(d,xx,yy,s*.44,s*.31,mix(base,'#d7c584',rng.uniform(.02,.25)))
  d.arc((xx-s*.38,yy-s*.3,xx+s*.34,yy+s*.18),196,285,fill=mix(base,'#f7dea0',.28))

def grass(d,x,y,s,rng,col):
 for i in range(3):
  dx=(i-1)*s*.23; d.line([(x+dx,y),(x+dx+rng.uniform(-s*.2,s*.2),y-rng.uniform(s*.35,s))],fill=col,width=1)

def building(d,x,y,w,h,roof='#768675',wall='#a89d7a'):
 # Decorative station sheds / warehouses, never gameplay objects.
 f=w*.15; top=y-h*.25
 d.polygon([(x+f,y+h*.25),(x+w+f,y+h*.25),(x+w+f,y+h),(x+f,y+h)],fill='#71786a')
 d.rectangle((x,top,x+w,y+h*.58),fill=wall)
 d.polygon([(x+w,top),(x+w+f,top-h*.14),(x+w+f,y+h*.43),(x+w,y+h*.58)],fill=mix(wall,'#344942',.32))
 d.polygon([(x-f,top),(x+w*.5,top-h*.52),(x+w+f,top),(x+w*.5,top+h*.2)],fill=roof)
 d.polygon([(x-f,top),(x+w*.5,top-h*.52),(x+w*.5,top+h*.2)],fill=mix(roof,'#d8dbc1',.25))
 d.line([(x+w*.5,top-h*.52),(x+w*.5,top+h*.2)],fill=mix(roof,'#e1ddc2',.4),width=2)
 for i in range(2, max(3,int(w/10))):
  xx=x+i*10
  if xx<x+w-5: d.rectangle((xx,top+h*.22,xx+5,top+h*.37),fill='#52676b')

def container(d,x,y,w,h,c):
 d.rectangle((x+4,y+6,x+w+4,y+h+6),fill='#61736f'); d.rectangle((x,y,x+w,y+h),fill=c)
 d.polygon([(x,y),(x+6,y-5),(x+w+6,y-5),(x+w,y)],fill=mix(c,'#f3d9a6',.26)); d.polygon([(x+w,y),(x+w+6,y-5),(x+w+6,y+h-5),(x+w,y+h)],fill=mix(c,'#33413b',.32))
 for a in range(int(x)+4,int(x+w)-2,5):d.line([(a,y+2),(a,y+h-2)],fill=mix(c,'#decc9e',.27))

def contour(d,points,color,width=2):d.line(points,fill=color,width=width,joint='curve')

def cliff(d,x,y,w,h,rng,colors):
 points=[(x,y),(x+w*.10,y-h*.20),(x+w*.23,y-h*.17),(x+w*.34,y-h*.44),(x+w*.47,y-h*.19),(x+w*.62,y-h*.45),(x+w*.78,y-h*.26),(x+w,y-h*.09)]
 d.polygon(points+[(x+w,y+h*.82),(x,y+h*.7)],fill=colors[0]);
 for j in range(1,5):
  offset=h*j*.15; pts=[(px,py+offset+(i%3)*h*.045) for i,(px,py) in enumerate(points)];
  d.polygon(pts+[(x+w,y+h*.9),(x,y+h*.82)],fill=colors[min(j,len(colors)-1)])
  contour(d,pts,mix(colors[min(j,len(colors)-1)],'#e5d7af',.20),2)
 for i in range(5):
  xx=x+w*(i+.4)/5;yy=y+h*.25;d.polygon([(xx-3,yy-h*.2),(xx+4,yy-h*.13),(xx+w*.03,yy+h*.53),(xx-w*.05,yy+h*.23)],fill=mix(colors[2],colors[-1],.70))

def ground_details(im,name,route,slots,mask,rng):
 d=ImageDraw.Draw(im)
 # Deliberately keep roads and placement circles clear. Micro-brush marks make a drawn map instead of random rectangles.
 for _ in range(10500):
  x=rng.randrange(W);y=rng.randrange(H)
  if mask.getpixel((x,y)):continue
  if not valid(x,y,0,route,slots) and rng.random()<.78: continue
  c=im.getpixel((x,y)); rr=rng.random(); length=rng.randint(2,9)
  if name in ('canyon','quarry','tundra','ridge','station','port'):
   col=mix(c,'#f1e2bb' if rr<.5 else '#5e665a',rng.uniform(.12,.25));d.line([(x,y),(x+length,y-rng.choice([0,1,2]))],fill=col,width=1)
  else:
   col=mix(c,'#e3cf83' if rr<.55 else '#546b3f',rng.uniform(.18,.37));grass(d,x,y,rng.randint(2,6),rng,col)
 # Terrain-specific architectural silhouettes and geological ridges.
 if name in ('canyon','quarry','ridge'):
  colors={'canyon':['#e2af77','#cb9364','#bd7e54','#a96246','#93513a'],'quarry':['#ddd1ab','#bfb49a','#aca489','#8f8e78','#7e806d'],'ridge':['#c1cbbb','#a3b2a1','#82968b','#70877e','#607b78']}[name]
  for y in (22,690):
   for x in range(-20,W,160):
    s=rng.randint(120,215);h=rng.randint(24,70)
    if valid(x+s*.5,y+h*.1,s*.45,route,slots): cliff(d,x,y,s,h,rng,colors)
  if name=='quarry':
   for cx,cy in [(225,355),(740,370)]:
    if valid(cx,cy,32,route,slots):
     for j in range(6,0,-1):
      rx=j*15;ry=j*7; ellipse(d,cx,cy,rx,ry,mix('#7a867d','#c5b89b',j/6));
  if name=='ridge':
   for x,y in [(560,70),(1020,85),(1180,120),(180,620),(940,655)]:
    if valid(x,y,22,route,slots):cliff(d,x-45,y,125,54,rng,colors)
 if name=='station':
  # Rail yard below the main road, with sleepers and oxidised lines.
  for yy in (628,679):
   d.line([(15,yy),(675,yy)],fill='#9d927d',width=22)
   for x in range(15,675,17):d.line([(x,yy-9),(x,yy+9)],fill='#786a57',width=4)
   for p in (-7,7):d.line([(0,yy+p),(680,yy+p)],fill='#596963',width=2)
  building(d,435,340,130,60,'#677f70','#c3b699'); building(d,900,110,155,64,'#a28b67','#b8bca7')
  for x in range(80,320,58):container(d,x,585,46,16,rng.choice(['#859884','#a99165','#728f99']))
 elif name=='port':
  for x in range(10,300,55):
   for y in (425,470):container(d,x,y,39,20,rng.choice(['#a49863','#7b9d92','#a66e54','#627d8c']))
  for y in (99,216,354):
   for i in range(7):d.line([(0,y+i*4),(185 if y!=354 else 151,y+i*4)],fill=mix('#9c937d','#c1ae88',i/9),width=2)
  building(d,600,315,125,58,'#788d86','#b8b5a4');building(d,1018,82,125,56,'#9b795a','#b3ac92')
 if mask.getbbox():
  # Short causeway pilings only beneath route where it crosses water.
  for p,q in zip(route,route[1:]):
   dx,dy=q[0]-p[0],q[1]-p[1];l=math.hypot(dx,dy);ux,uy=dx/l,dy/l
   for j in range(20,int(l),30):
    x=p[0]+ux*j; y=p[1]+uy*j
    if 0<=x<W and 0<=y<H and mask.getpixel((int(x),int(y))):
     for side in (-1,1):
      tx=x+uy*side*35;ty=y-ux*side*35;d.line([(tx,ty),(tx+3,ty+10)],fill='#78684b',width=5);ellipse(d,tx,ty,3,2,'#d3bc7d')
 # Large details: sorted by depth so pines overlap physically, clusters at map edges.
 objs=[]
 # Taller scenic clusters at the edges frame the main playable clearing. These
 # are placed by the same route/slot clearance test, including their canopy.
 if name in ('forest','ridge','tundra','marsh','islands'):
  for _ in range(420):
   if len(objs)>=({'forest':38,'ridge':14,'tundra':20,'marsh':15,'islands':16}[name]):break
   x=rng.randrange(12,W-12);y=rng.choice([rng.randrange(38,155),rng.randrange(520,H-8)]);size=rng.uniform(40,70)
   if not valid(x,y,size*.8,route,slots) or not valid(x,y-size*.5,size*.66,route,slots):continue
   if mask.getpixel((x,y)) or any(math.hypot(x-a,y-b)<min(size,c)*.65 for a,b,c,_ in objs):continue
   objs.append((x,y,size,'pine'))
 count={'forest':275,'marsh':190,'tundra':155,'ridge':160,'islands':145,'canyon':145,'quarry':135,'station':85,'port':65}[name]
 for _ in range(count*4):
  x=rng.randrange(8,W-8);y=rng.randrange(8,H-8);s=rng.uniform(10,34)
  if len(objs)>=count:break
  if not valid(x,y,s*.6,route,slots) or mask.getpixel((x,y)):continue
  if any(math.hypot(x-a,y-b)<min(s,c)*.75 for a,b,c,_ in objs):continue
  if name=='forest': kind=rng.choices(['pine','shrub','rock'],[.62,.29,.09])[0];s*=1.24
  elif name in ('tundra','ridge'):kind=rng.choices(['pine','rock','shrub'],[.44,.45,.11])[0]
  elif name in ('canyon','quarry'):kind=rng.choices(['rock','shrub'],[.75,.25])[0]
  elif name=='marsh':kind=rng.choices(['shrub','reed','pine','rock'],[.54,.31,.07,.08])[0]
  else:kind=rng.choices(['pine','shrub','rock'],[.31,.45,.24])[0]
  objs.append((x,y,s,kind))
 for x,y,s,kind in sorted(objs,key=lambda k:k[1]):
  if kind=='pine':pine(d,x,y,s,rng,name=='tundra' or (name=='ridge' and y<265))
  elif kind=='rock':rock(d,x,y,s*.83,rng,{'canyon':'#b47c56','quarry':'#b6ad91','tundra':'#a7bbb6','ridge':'#8c9f96'}.get(name,'#919980'),name=='tundra')
  elif kind=='reed':
   for _ in range(8):grass(d,x+rng.uniform(-s*.4,s*.4),y+rng.uniform(-s*.15,s*.15),s*.55,rng,rng.choice(['#b3b06b','#587949','#788b4d']))
  else:shrub(d,x,y,s*.5,rng,{'canyon':'#b2a36e','quarry':'#8d9970','tundra':'#9aada2','ridge':'#809873','marsh':'#7f8e4f'}.get(name,'#748e4d'))
 # Small flowers/pebbles and a subtle vignette to preserve text legibility.
 for _ in range(340):
  x=rng.randrange(W);y=rng.randrange(H)
  if valid(x,y,2,route,slots) and not mask.getpixel((x,y)):
   ellipse(d,x,y,rng.choice([1,2]),1,rng.choice(['#d5c485','#ccc4a0','#839279','#a2ad83']))

def make_map(name,index,data):
 seed=9100+index*1093;rng=random.Random(seed);route,slots,light,dark,accent=data
 im=textured(seed,light,dark,accent);mask=water_mask(name,rng)
 # Keep all construction labels on dry pads even next to marsh banks.
 md=ImageDraw.Draw(mask)
 for x,y in slots:
  if any(mask.getpixel((int(x+47*math.cos(j*math.tau/24)),int(y+47*math.sin(j*math.tau/24)))) for j in range(24)):
   md.ellipse((x-50,y-50,x+50,y+50),fill=0)
 add_water(im,name,mask,seed,rng);ground_details(im,name,route,slots,mask,rng)
 path=ROOT/'assets/art/maps'/f'{name}_backdrop.png'; im.save(path,optimize=True)
 print(path.name,path.stat().st_size)

if __name__=='__main__' and '--variants-only' not in sys.argv:
 for i,(name,data) in enumerate(MAPS.items()):make_map(name,i,data)

# Compact glTF writer. Every part is non-functional sculptural geometry: no real
# equipment design, engineering dimensions, markings or component simulation.
class ArcadeModel:
 def __init__(self,name,palette):
  self.name=name;self.palette=palette;self.geometry={k:[] for k in palette}
 def poly(self,vertices,faces,material):
  v=np.asarray(vertices,dtype=float);c=v.mean(axis=0)
  for face in faces:
   for j in range(1,len(face)-1):
    p=v[[face[0],face[j],face[j+1]]]; normal=np.cross(p[1]-p[0],p[2]-p[0]); n=np.linalg.norm(normal)
    if n<1e-8:continue
    normal/=n
    if np.dot(normal,p.mean(axis=0)-c)<0:p=p[[0,2,1]];normal=-normal
    # Texture coordinates are scaled across each small facet, with repeatable
    # edge highlights and mottled material visible at the game's model size.
    self.geometry[material].append((p, np.tile(normal,(3,1)),np.array([[.05,.05],[.95,.05],[.56,.95]])))
 def octbox(self,c,s,m,bevel=.22,yaw=0):
  x,y,z=c; a,b,d=np.asarray(s)/2; b1=bevel*min(a,d)
  ring=[(-a+b1,-d),(a-b1,-d),(a,-d+b1),(a,d-b1),(a-b1,d),(-a+b1,d),(-a,d-b1),(-a,-d+b1)]
  vv=[]
  for yy in (-b,b):
   for xx,zz in ring:
    vv.append((x+xx*math.cos(yaw)-zz*math.sin(yaw),y+yy,z+xx*math.sin(yaw)+zz*math.cos(yaw)))
  faces=[list(range(8)),list(range(8,16))]+[[i,(i+1)%8,(i+1)%8+8,i+8] for i in range(8)]
  self.poly(vv,faces,m)
 def sph(self,c,s,m,rings=4,segments=8):
  cx,cy,cz=c;a,b,d=np.asarray(s)/2
  vv=[(cx,cy-b,cz)]
  for r in range(1,rings):
   a1=-math.pi/2+math.pi*r/rings
   for i in range(segments):
    th=i*math.tau/segments;vv.append((cx+a*math.cos(a1)*math.cos(th),cy+b*math.sin(a1),cz+d*math.cos(a1)*math.sin(th)))
  vv.append((cx,cy+b,cz));top=len(vv)-1;faces=[]
  for i in range(segments):faces.append([0,1+i,1+(i+1)%segments]);faces.append([top,top-segments+i,top-segments+(i+1)%segments])
  for r in range(rings-2):
   off=1+r*segments
   for i in range(segments):faces.append([off+i,off+(i+1)%segments,off+segments+(i+1)%segments,off+segments+i])
  self.poly(vv,faces,m)
 def branch(self,p,q,r1,r2,m,n=8):
  p,q=np.asarray(p,dtype=float),np.asarray(q,dtype=float); axis=q-p; axis/=np.linalg.norm(axis);tmp=np.array([0.,1.,0.]) if abs(axis[1])<.9 else np.array([1.,0.,0.]);a=np.cross(axis,tmp);a/=np.linalg.norm(a);b=np.cross(axis,a)
  vv=[]
  for c,r in [(p,r1),(q,r2)]:
   for i in range(n):vv.append(c+(a*math.cos(i*math.tau/n)+b*math.sin(i*math.tau/n))*r)
  self.poly(vv,[list(range(n)),list(range(n,2*n))]+[[i,(i+1)%n,(i+1)%n+n,i+n]for i in range(n)],m)
 def jewel(self,c,s,m):
  x,y,z=c;a,b,d=np.asarray(s)/2
  self.poly([(x-a,y,z),(x,y,z-d),(x+a,y,z),(x,y,z+d),(x,y+b,z),(x,y-b,z)],[[i,(i+1)%4,4]for i in range(4)]+[[i,(i+1)%4,5]for i in range(4)],m)
 def export(self,path):
  blob=bytearray();views=[];access=[];mats=[];images=[];textures=[];prims=[]
  def append(b,target=None):
   while len(blob)%4:blob.append(0)
   start=len(blob);blob.extend(b);d={'buffer':0,'byteOffset':start,'byteLength':len(b)}
   if target:d['target']=target
   views.append(d);return len(views)-1
  def acc(a,typ,minmax=False):
   f=np.asarray(a,dtype='<f4');j={'bufferView':append(f.tobytes(),34962),'componentType':5126,'count':f.shape[0],'type':typ}
   if minmax:j['min']=f.min(axis=0).tolist();j['max']=f.max(axis=0).tolist()
   access.append(j);return len(access)-1
  for idx,(key,col) in enumerate(self.palette.items()):
   if not self.geometry[key]:continue
   base=np.array(rgb(col),dtype=float); rng=np.random.default_rng(len(self.name)*131+idx*709)
   m=rng.normal(0,4,(32,32,1)); arr=np.uint8(np.clip(base[None,None,:]+m,0,255));
   if key not in ('glow','eye'):
    arr[0:2,:,:]=np.uint8(np.clip(base+12,0,255));arr[-2:,:,:]=np.uint8(np.clip(base-10,0,255));arr[8:10,3:20,:]=np.uint8(np.clip(base+6,0,255))
   img=Image.fromarray(arr,'RGB');ib=io.BytesIO();img.save(ib,format='PNG');images.append({'bufferView':append(ib.getvalue()),'mimeType':'image/png'}); textures.append({'source':len(images)-1})
   mat={'name':key,'pbrMetallicRoughness':{'baseColorTexture':{'index':len(textures)-1},'metallicFactor':.12 if key in ('dark','plate') else .04,'roughnessFactor':.84},'doubleSided':False}
   if key in ('glow','eye'):mat['emissiveFactor']=(base/255*.48).tolist()
   mats.append(mat)
   p,n,u=[np.concatenate(x,axis=0) for x in zip(*self.geometry[key])]
   prims.append({'attributes':{'POSITION':acc(p,'VEC3',True),'NORMAL':acc(n,'VEC3'),'TEXCOORD_0':acc(u,'VEC2')},'material':len(mats)-1,'mode':4})
  document={'asset':{'version':'2.0','generator':'Last Directive original arcade art'},'scene':0,'scenes':[{'nodes':[0]}],'nodes':[{'name':self.name,'mesh':0}],'meshes':[{'name':self.name,'primitives':prims}],'buffers':[{'byteLength':len(blob)}],'bufferViews':views,'accessors':access,'materials':mats,'images':images,'textures':textures}
  js=json.dumps(document,separators=(',',':')).encode();js+=b' '*((-len(js))%4);blob+=b'\0'*((-len(blob))%4)
  path.write_bytes(struct.pack('<III',0x46546C67,2,12+8+len(js)+8+len(blob))+struct.pack('<II',len(js),0x4E4F534A)+js+struct.pack('<II',len(blob),0x004E4942)+blob)
  print(path.name,path.stat().st_size)

def figure(name):
 palettes={
 'runner':{'cloth':'#b97949','plate':'#d9b670','dark':'#38474a','skin':'#e6c6a0','glow':'#f2df99','scarf':'#b94b32'},
 'heavy':{'plate':'#aa9cbe','dark':'#3e414d','panel':'#5f6b80','trim':'#e7c68e','glow':'#f7ba77'},
 'shade':{'plate':'#2f6d79','dark':'#244452','panel':'#76b5bb','glow':'#95f4ef','trim':'#bad7ce'},
 'shield':{'plate':'#d3a85e','dark':'#374d4d','panel':'#5b897d','glow':'#bff7d4','trim':'#f5d894'},
 'spark':{'cloth':'#506a73','plate':'#ca8d50','dark':'#384f4f','skin':'#c6ac89','glow':'#e9dc7c','scarf':'#c18a48'},
 'moth':{'plate':'#8398bb','dark':'#4a4b64','panel':'#a9b5ca','glow':'#e0c3f6','trim':'#d6ecdf'},
 'colossus':{'plate':'#a18469','dark':'#605755','panel':'#bdb196','glow':'#f8a363','trim':'#dfbf7d'},
 }
 m=ArcadeModel(name.title(),palettes[name]);B=m.octbox;S=m.sph;J=m.jewel;L=m.branch
 if name=='runner':
  # Tall orange messenger with a streaming scarf, narrow shoulders and tall crest.
  # Its profile is unmistakably upright, unlike the low Spark prism below.
  for side in (-1,1):
   z=side*.073; x=side*.13
   B((x,.035,z),(.15,.070,.075),'dark',.7)
   L((-.015,.24,z),(x,.075,z),.039,.028,'cloth',5)
   J((-.015,.22,z),(.09,.12,.08),'plate')
   L((0,.365,side*.12),(.08 if side<0 else -.10,.22,side*.165),.036,.025,'cloth',5)
   J((.08 if side<0 else -.10,.22,side*.165),(.075,.085,.075),'skin')
  B((.01,.31,0),(.18,.22,.21),'cloth',.8)
  J((.11,.34,0),(.12,.17,.13),'plate')
  S((.035,.49,0),(.18,.16,.17),'skin',3,6)
  B((.016,.53,0),(.20,.085,.20),'plate',.7)
  B((.117,.50,0),(.028,.045,.15),'dark',.7)
  B((.135,.51,0),(.015,.020,.10),'glow')
  J((-.025,.605,0),(.10,.10,.08),'plate')
  B((-.035,.416,0),(.19,.047,.22),'scarf')
  # Trailing scarf with a clean triangular fork for a visible top-down signature.
  m.poly([(-.07,.435,-.07),(-.08,.44,.07),(-.28,.36,.15),(-.23,.32,.01),(-.37,.28,-.04),(-.16,.37,-.11),(-.15,.42,0)],[[0,1,6],[1,2,3,6],[0,6,3,4,5]],'scarf')
  B((-.12,.305,0),(.11,.16,.16),'dark',.8)
 elif name=='spark':
  # Low, three-pointed amber energy crawler with a tall, luminous central crystal.
  # Uses no humanoid body or vehicle chassis; fins and glowing jewel are decorative.
  J((0,.17,0),(.46,.20,.35),'dark')
  B((.055,.16,0),(.29,.12,.30),'cloth',.8)
  for side in (-1,1):
   for x in (-.14,.12):
    z=side*.165
    L((x,.17,z*.65),(x-.04,.075,z*1.35),.034,.042,'plate',5)
    J((x-.045,.06,z*1.35),(.19,.12,.13),'plate')
    J((x-.035,.115,z*1.35),(.095,.06,.085),'glow')
   m.poly([(-.12,.18,side*.12),(-.26,.15,side*.25),(-.10,.19,side*.24),(.08,.22,side*.13),(-.12,.25,side*.18)],[[0,1,2,3],[0,1,4],[1,2,4],[2,3,4],[3,0,4]],'scarf')
  J((-.05,.37,0),(.21,.36,.23),'glow')
  J((-.10,.27,0),(.32,.23,.33),'plate')
  J((-.05,.40,0),(.115,.24,.125),'skin')
  J((.22,.19,0),(.18,.15,.13),'glow')
 elif name=='heavy':
  # Broad, squat violet cargo-creature silhouette: four feet and stacked slabs.
  # Strongly geometric, with two shoulder blocks and a luminous central crest.
  for z in (-.23,.23):
   for x in (-.19,.18):
    B((x,.08,z),(.28,.15,.17),'dark',.65)
    B((x,.16,z),(.25,.10,.19),'plate',.6)
    B((x,.16,z+(.085 if z>0 else -.085)),(.13,.035,.025),'trim',.5)
  B((-.03,.19,0),(.65,.20,.40),'panel',.65)
  B((-.055,.31,0),(.43,.19,.37),'plate',.88)
  for z in (-.19,.19):
   B((-.075,.34,z),(.38,.17,.16),'plate',.8)
   J((-.19,.43,z),(.16,.095,.15),'trim')
  B((.235,.26,0),(.13,.14,.27),'dark',.7)
  B((.31,.27,0),(.018,.04,.18),'glow')
  J((-.08,.48,0),(.18,.17,.18),'glow')
  B((-.08,.39,0),(.27,.055,.25),'trim',.6)
 elif name=='shield':
  # Upright six-sided shield-bearing beetle sculpture, distinguished by a tall
  # crest and bright central emblem instead of the heavy unit's stacked slabs.
  B((-.08,.08,0),(.45,.145,.32),'dark',.9)
  J((-.08,.21,0),(.52,.25,.37),'panel')
  B((-.05,.25,0),(.23,.18,.27),'plate',.8)
  for z in (-.17,.17):
   J((-.13,.11,z),(.30,.18,.17),'plate')
  # Two hexagonal planes around the same decorative plaque; beveled rim.
  for inset,x,material in ((1.0,.205,'plate'),(.77,.245,'trim'),(.63,.268,'panel')):
   yz=[(.11,-.19),(.30,-.24),(.56,-.17),(.63,0),(.56,.17),(.30,.24),(.11,.19),(.055,0)]
   front=[(x,.32+(y-.32)*inset,z*inset) for y,z in yz]
   back=[(x-.028,y,z) for _,y,z in front]
   m.poly(front+back,[list(range(8)),list(range(8,16))]+[[i,(i+1)%8,(i+1)%8+8,i+8] for i in range(8)],material)
  J((.29,.34,0),(.11,.25,.19),'glow')
  J((-.10,.38,0),(.12,.14,.14),'trim')
 elif name=='shade':
  # Dark narrow floating chevron, two independent swept fins and a bright eye.
  J((.02,.46,0),(.52,.13,.19),'plate')
  J((.23,.466,0),(.13,.09,.11),'glow')
  J((-.24,.465,0),(.19,.09,.09),'trim')
  J((0,.53,0),(.27,.11,.14),'panel')
  for side in (-1,1):
   z=side
   # Slender curved fins, pronounced open space behind each body edge.
   vv=[(.10,.45,.055*z),(.01,.47,.105*z),(-.31,.44,.32*z),(-.41,.42,.25*z),(-.17,.44,.13*z),(-.06,.53,.15*z)]
   m.poly(vv,[[0,1,2,3,4],[0,1,5],[1,2,5],[2,3,5],[3,4,5],[4,0,5]],'dark')
   J((-.22,.469,.235*z),(.23,.042,.085),'panel')
   J((-.34,.462,.29*z),(.11,.045,.06),'glow')
   J((-.03,.517,.12*z),(.12,.06,.085),'trim')
 elif name=='moth':
  # Broad four-petal floating moth like porcelain wings, generous curved profile
  # and two decorative antenna bulbs; contrasts against Shade's narrow chevron.
  J((0,.50,0),(.37,.13,.18),'dark')
  J((.09,.55,0),(.21,.17,.16),'glow')
  J((-.22,.49,0),(.16,.10,.13),'plate')
  for side in (-1,1):
   z=side
   for x,radius in ((-.13,.26),(.13,.31)):
    # Broad, rounded asymmetric petal with solid thickness and prominent jewel.
    vv=[(x*.55,.505,.06*z),(x+radius*.67,.50,.23*z),(x+.10,.49,.39*z),(x-.05,.50,.43*z),(x-radius*.60,.49,.28*z),(x-.10,.51,.12*z),(x,.445,.255*z),(x,.58,.265*z)]
    m.poly(vv,[[i,(i+1)%6,6]for i in range(6)]+[[i,(i+1)%6,7]for i in range(6)],'plate' if x<0 else 'panel')
    J((x,.58,.27*z),(.18,.05,.22),'trim')
    J((x+.03,.585,.35*z),(.105,.07,.095),'glow')
   L((.16,.55,.06*z),(.31,.645,.13*z),.015,.009,'panel',5)
   J((.315,.648,.13*z),(.085,.075,.075),'glow')
 elif name=='colossus':
  # A sculptural arcade golem boss with asymmetric slabs and visible orange runes.
  for side in (-1,1):
   z=side*.205;B((.055,.10,z),(.32,.20,.23),'dark',.55);B((-.02,.27,z),(.24,.22,.19),'plate',.68);S((.05,.38,z),(.19,.18,.18),'glow');B((-.055,.45,z),(.28,.22,.20),'panel',.75)
   L((0,.75,side*.34),(.11,.45,side*.42),.095,.105,'dark');S((0,.76,side*.32),(.28,.24,.31),'plate');B((.12,.40,side*.44),(.26,.26,.26),'panel',.72);J((.20,.50,side*.44),(.13,.17,.12),'trim')
   J((-.06,.88,side*.30),(.25,.24,.18),'trim')
  B((-.015,.57,0),(.43,.34,.46),'dark',.86);B((.08,.7,0),(.41,.25,.43),'plate',.7);J((.31,.69,0),(.13,.17,.15),'glow');S((.04,.91,0),(.28,.24,.29),'panel');B((.18,.93,0),(.05,.07,.23),'dark');B((.211,.94,0),(.024,.024,.18),'glow');B((-.19,.76,0),(.13,.30,.35),'trim',.8)
  for z in (-.14,0,.14):J((-.26,.83,z),(.07,.14,.08),'glow')
 m.export(ROOT/'assets/art/enemies'/f'{name}.glb')

if __name__=='__main__':
 variants=('runner','heavy','shade','shield','spark','moth')
 for name in variants if '--variants-only' in sys.argv else variants+('colossus',):figure(name)
