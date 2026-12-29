#!/usr/bin/env python3
"""Original, non-realistic arcade guardians using the project's textured GLB builder."""
from generate_visuals import ArcadeModel, ROOT
import math

def obelisk():
    m = ArcadeModel("Obelisk", {"plate":"#758f9b","dark":"#23343f","trim":"#b9d1c9","glow":"#72efcd","panel":"#466a70"})
    B,J,L=m.octbox,m.jewel,m.branch
    B((0,.10,0),(.62,.19,.54),"dark",.75)
    for i in range(6):
        a=i*math.tau/6
        x,z=.31*math.cos(a),.31*math.sin(a)
        B((x,.15,z),(.23,.14,.12),"plate",.9,yaw=a)
        L((x,.19,z),(x*.57,.56,z*.57),.048,.038,"trim",6)
        J((x*.65,.58,z*.65),(.11,.18,.11),"glow")
    B((0,.36,0),(.47,.37,.45),"panel",.85)
    J((0,.74,0),(.44,.80,.42),"plate")
    J((.24,.75,0),(.14,.28,.18),"glow")
    J((0,1.05,0),(.19,.21,.19),"trim")
    for a in range(4):
        t=a*math.pi/2
        J((.28*math.cos(t),.51,.28*math.sin(t)),(.15,.16,.15),"glow")
    return m

def raven():
    m = ArcadeModel("Raven", {"plate":"#323f64","dark":"#203245","trim":"#b9c9de","glow":"#e4b7f5","panel":"#7f83a9"})
    J,B,L=m.jewel,m.octbox,m.branch
    J((.03,.72,0),(.51,.21,.32),"plate")
    J((.29,.70,0),(.21,.12,.19),"glow")
    J((-.24,.70,0),(.24,.15,.13),"trim")
    for side in (-1,1):
        p=[(.11,.73,.11*side),(-.07,.75,.22*side),(-.42,.70,.57*side),(-.17,.69,.66*side),(.12,.70,.32*side),(.02,.77,.24*side)]
        m.poly(p,[[0,1,2,5],[2,3,4,5],[0,4,5],[0,1,2,3,4]],"panel")
        for i in range(3):
            x=-.13-i*.08; z=side*(.29+i*.11)
            J((x,.70,z),(.24,.045,.12),"trim" if i%2 else "plate")
        L((-.06,.72,side*.18),(-.28,.72,side*.51),.027,.023,"glow",6)
    J((-.16,.90,0),(.20,.24,.14),"dark")
    J((.04,.81,0),(.12,.10,.10),"glow")
    return m

def mirage():
    m = ArcadeModel("Mirage", {"plate":"#6c4d78","dark":"#292e48","trim":"#e1b5b3","glow":"#f6bafa","panel":"#ad83bf"})
    B,J,L=m.octbox,m.jewel,m.branch
    B((0,.10,0),(.38,.16,.38),"dark",.7)
    J((0,.43,0),(.33,.56,.33),"plate")
    J((0,.77,0),(.29,.50,.29),"glow")
    J((0,1.02,0),(.17,.18,.17),"trim")
    for i in range(5):
        a=i*math.tau/5
        x,z=.37*math.cos(a),.37*math.sin(a)
        J((x,.58,z),(.18,.48,.18),"panel")
        J((x,.82,z),(.14,.16,.14),"trim")
        J((x,.34,z),(.12,.10,.12),"glow")
        L((x*.45,.45,z*.45),(x*.78,.58,z*.78),.02,.016,"trim",5)
    return m

if __name__ == "__main__":
    for name, factory in (("obelisk",obelisk),("raven",raven),("mirage",mirage)):
        factory().export(ROOT / "assets/art/enemies" / (name+".glb"))
