#!/usr/bin/env python3
"""Original, deterministic bitmap sprites for Last Directive's field-dossier UI.
No external assets or text. All texture margins and silhouettes are intentional.
Requires Pillow; generated PNGs are committed, runtime needs no generator.
"""
from pathlib import Path
from PIL import Image, ImageDraw
import random, math, sys

OUT = Path(__file__).resolve().parents[1] / "assets" / "ui" / "field_dossier"
OUT.mkdir(parents=True, exist_ok=True)

def cut(w, h, corner=9, inset=0):
    x,y,r,b = inset,inset,w-1-inset,h-1-inset
    c = max(2,corner-inset//3)
    return [(x+c,y),(r-c,y),(r,y+c),(r,b-c),(r-c,b),(x+c,b),(x,b-c),(x,y+c)]

class ScaledDraw:
    def __init__(self,img,scale):
        self.d,self.s=ImageDraw.Draw(img),scale
    def pts(self,pts):
        if pts and isinstance(pts[0],(int,float)):
            pts=list(zip(pts[::2],pts[1::2]))
        return [(round(x*self.s),round(y*self.s)) for x,y in pts]
    def box(self,rect):
        return tuple(round(v*self.s) for v in rect)
    def polygon(self,pts,fill):
        self.d.polygon(self.pts(pts),fill=fill)
    def line(self,pts,fill,width=1):
        self.d.line(self.pts(pts),fill=fill,width=max(1,round(width*self.s)))
    def ellipse(self,rect,fill,outline=None):
        self.d.ellipse(self.box(rect),fill=fill,outline=outline,width=max(1,self.s))
    def point(self,pts,fill):
        for x,y in self.pts(pts):
            self.d.rectangle((x,y,x+self.s-1,y+self.s-1),fill=fill)

def textured_plate(name, size, base, rim, shine, inset=3, focus=False, seed=71, heavy=False,scale=1):
    w,h=size
    rng=random.Random(seed)
    render_size=(w*scale,h*scale)
    img=Image.new("RGBA",render_size)
    draw=ScaledDraw(img,scale)
    if focus:
        draw.line(cut(w,h,9,2)+[cut(w,h,9,2)[0]], fill=(243,210,141,200), width=2)
        for x,y,sx,sy in [(3,3,1,1),(w-4,3,-1,1),(3,h-4,1,-1),(w-4,h-4,-1,-1)]:
            draw.line([(x+sx*12,y),(x+sx*5,y),(x,y+sy*5),(x,y+sy*12)],fill=(255,231,173,255),width=3)
    else:
        draw.polygon(cut(w,h,10,0),fill=(*rim,255))
        draw.polygon(cut(w,h,10,1),fill=(11,26,29,255))
        draw.polygon(cut(w,h,9,3),fill=(*shine,255))
        inner=Image.new("RGBA",render_size)
        pix=inner.load()
        for y in range(h*scale):
            # Layered enamel with fine brushed grain. Text remains legible: only
            # 2-4 channel fluctuations, no high-contrast speckling in the center.
            grad=5.5*(1-y/max(1,h*scale-1))-2.8*(y/max(1,h*scale-1))
            for x in range(w*scale):
                glint=1.3*math.sin(y*.75/scale)+0.8*math.sin((x*.31+y*.12)/scale)
                grain=rng.choice([-3,-2,-1,0,0,0,1,2,3])
                pix[x,y]=tuple(max(0,min(255,round(v+grad+grain+glint))) for v in base)+(255,)
        mask=Image.new("L",render_size); md=ScaledDraw(mask,scale)
        md.polygon(cut(w,h,8,inset+1),fill=255)
        img.paste(inner,(0,0),mask)
        draw=ScaledDraw(img,scale)
        draw.line([(12,5),(w-13,5)],fill=(*shine,240),width=1)
        draw.line([(12,h-6),(w-13,h-6)],fill=(12,28,30,225),width=1)
        # Recessed corner fasteners and small bevel ticks, anchored to the 9-patch margins.
        for cx,cy in [(10,10),(w-11,10),(10,h-11),(w-11,h-11)]:
            if heavy:
                draw.ellipse((cx-2,cy-2,cx+2,cy+2),fill=(10,24,27,255),outline=(*rim,255))
                draw.line((cx-1,cy,cx+1,cy),fill=(*shine,255))
            else:
                draw.point([(cx,cy),(cx+1,cy)],fill=(*shine,220))
        # Delicate notches in the rail, away from dynamic text.
        if heavy:
            for x in range(24,w-23,13):
                draw.line((x,2,x+3,2),fill=(*shine,190))
                draw.line((x,h-3,x+3,h-3),fill=(*rim,110))
    img.save(OUT/f"{name}.png",optimize=True)

# Separate assets for normal, hover, pressed and disabled states (no baked text).
textured_plate("button_normal",(192,72),(45,68,70),(112,132,128),(97,117,112),seed=7)
textured_plate("button_hover",(192,72),(63,86,84),(207,175,113),(149,146,112),seed=7)
textured_plate("button_pressed",(192,72),(52,59,48),(221,188,119),(99,89,61),seed=7)
textured_plate("button_disabled",(192,72),(32,47,51),(76,92,94),(61,75,77),seed=7)
textured_plate("focus",(96,64),(0,0,0),(0,0,0),(0,0,0),focus=True)
textured_plate("panel",(192,192),(27,43,47),(116,139,133),(94,114,110),inset=6,heavy=True,seed=19)
textured_plate("card",(160,120),(36,55,58),(112,130,124),(92,113,102),inset=5,heavy=True,seed=31)
textured_plate("tag",(120,48),(20,40,44),(112,137,129),(68,101,96),inset=3,seed=41)

# Native-density nine-slice canvas plates preserve corners and material grain.
textured_plate("panel_hi",(192,192),(27,43,47),(116,139,133),(94,114,110),inset=6,heavy=True,seed=19,scale=3)
textured_plate("card_hi",(160,120),(36,55,58),(112,130,124),(92,113,102),inset=5,heavy=True,seed=31,scale=3)
textured_plate("tag_hi",(120,48),(20,40,44),(112,137,129),(68,101,96),inset=3,seed=41,scale=3)

def supersampled(name,size,paint,ss=6):
    w,h=size;im=Image.new("RGBA",(w*ss,h*ss));d=ImageDraw.Draw(im)
    def poly(pts, fill):d.polygon([(round(x*ss),round(y*ss)) for x,y in pts],fill=fill)
    def line(pts, fill,width=1):d.line([(round(x*ss),round(y*ss)) for x,y in pts],fill=fill,width=max(1,round(width*ss)),joint="curve")
    def ell(rect,fill,outline=None,width=1):d.ellipse(tuple(round(x*ss) for x in rect),fill=fill,outline=outline,width=max(1,round(width*ss)))
    paint(d,poly,line,ell,ss)
    im.resize(tuple(v*3 for v in size),Image.Resampling.LANCZOS).save(OUT/f"{name}.png",optimize=True)

def pad(name, tint, free=False, symbol=""):
    def draw(d,poly,line,ell,ss):
        def hx(cx,cy,rx,ry):return [(cx+math.cos(i*math.tau/6)*rx,cy+math.sin(i*math.tau/6)*ry) for i in range(6)]
        top=hx(48,27,39,22)
        low=hx(48,33,39,22)
        if free:
            ell((7,13,91,57),(8,21,24,112))
            poly(low,(20,39,44,255))
            poly([top[0],top[1],low[1],low[0]],(35,58,62,255))
            poly([top[1],top[2],low[2],low[1]],(49,70,69,255))
            poly(top,(62,84,86,255))
            poly(hx(48,27,33,17),(39,64,69,255))
            poly(hx(48,27,29,13),(45,74,78,255))
            line([(40,27),(56,27)],(*tint,255),3)
            line([(48,21),(48,33)],(*tint,255),3)
            for x,y in [(19,27),(77,27),(34,12),(62,42)]:
                ell((x-1.6,y-1.6,x+1.6,y+1.6),(24,49,53,255),(*tint,175),1)
        line(low+[low[0]],(14,32,36,200),2.3)
        line(top+[top[0]],(*tint,230),2.1)
        inner=hx(48,27,33,17)
        line(inner+[inner[0]],(*tint,100 if not free else 180),1)
        if symbol=="repair":
            line([(41,43),(55,43)],(*tint,255),2)
            line([(48,40),(48,46)],(*tint,255),2)
        if symbol=="ruin":
            line([(42,40),(54,46)],(*tint,255),2)
            line([(42,46),(54,40)],(*tint,255),2)
    supersampled(name,(96,60),draw)
pad("pad_free",(181,213,198),True)
pad("pad_occupied",(140,205,186))
pad("pad_repair",(242,192,109),symbol="repair")
pad("pad_ruin",(227,128,112),symbol="ruin")
def pad_select(d,poly,line,ell,ss):
    # Corner brackets only: the center remains transparent over the 3D figure.
    for sign in (-1,1):
        cx=48+sign*41
        line([(cx+sign*4,19),(cx,24),(cx+sign*4,31)],(249,208,129,255),2.8)
    line([(32,8),(39,5),(57,5),(64,8)],(249,208,129,220),1.6)
supersampled("pad_selected",(96,60),pad_select)

def icon(name,color,symbol):
    def draw(d,poly,line,ell,ss):
        ell((6,7,74,75),(12,27,31,175))
        ell((7,6,73,72),(27,49,52,255),(98,121,118,255),2)
        ell((10,9,70,69),(21,43,47,255),(*color,210),1.5)
        if symbol=="heart":
            # Hand-drawn heart-like medallion.
            poly([(40,59),(21,41),(17,31),(20,23),(28,19),(35,22),(40,28),(45,22),(52,19),(60,23),(63,31),(59,41)],(*color,255))
            line([(24,34),(31,34),(36,28),(42,43),(48,34),(57,34)],(236,223,191,255),2)
        elif symbol=="coin":
            ell((20,19,60,59),(*color,255),(74,59,35,255),2)
            ell((25,24,55,54),None,(249,229,169,255),1.6)
            poly([(40,27),(48,39),(40,51),(32,39)],(105,79,43,255))
            line([(36,39),(40,34),(44,39),(40,44),(36,39)],(244,215,143,255),1.5)
        elif symbol=="wave":
            for i,h in enumerate((16,28,39)):
                x=23+i*14
                line([(x,55),(x,55-h)],(*color,255),5.5)
            line([(20,59),(60,59)],(207,227,203,255),1.8)
        elif symbol=="speed":
            for x in (20,38):
                poly([(x,21),(x+21,39),(x,57),(x,48),(x+11,39),(x,30)],(*color,255))
        elif symbol=="repair":
            # Simple fictional repair tool icon.
            poly([(21,20),(29,20),(37,30),(32,38),(53,58),(59,56),(59,50),(39,30),(45,22),(55,20),(59,26),(55,40),(44,45),(37,42),(26,48),(20,44),(24,35),(19,27)],(*color,255))
            ell((49,49,55,55),(29,50,53,255))
        elif symbol=="demolish":
            poly([(25,23),(55,23),(60,29),(60,54),(54,60),(26,60),(20,54),(20,29)],(85,57,51,255))
            line([(30,31),(50,51)],(*color,255),6)
            line([(50,31),(30,51)],(*color,255),6)
        for x,y in [(14,14),(65,14),(14,64),(65,64)]:
            ell((x-1,y-1,x+1,y+1),(174,184,167,220))
    supersampled("icon_"+name,(80,80),draw)

icon("heart",(224,135,118),"heart")
icon("coin",(226,183,99),"coin")
icon("wave",(148,205,194),"wave")
icon("speed",(185,213,196),"speed")
icon("repair",(234,199,116),"repair")
icon("demolish",(235,143,126),"demolish")
print("Field dossier UI:", len(list(OUT.glob("*.png"))), "original sprites")
