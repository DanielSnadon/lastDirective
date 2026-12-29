#!/usr/bin/env python3
"""Two original alternate music packs for fictional Last Directive.

No external music, sample banks, reference tracks, melodies or recordings are
used.  Instrument synthesis/export reuse the project's original Horizon
generator, but every harmony, motive, rhythm and arrangement below is authored
specifically for its pack.  Existing default tracks are never modified.
Requires NumPy, SciPy and FFmpeg.
"""
from pathlib import Path

import numpy as np

import generate_horizon_score as synth

PACKS = {
    # "Стальной горизонт": angular hybrid score, a moving brass figure over
    # low strings and a syncopated 3+3+2 pulse.
    "iron": {
        "bpm": 128, "seed": 1562,
        "chords": (
            (36, (48,51,55,62)), (33,(45,48,55,60)),
            (39, (51,54,58,62)), (43,(47,50,55,61)),
            (36, (48,51,55,63)), (32,(48,56,60,63)),
            (34, (50,53,58,64)), (35,(47,54,59,62)),
            (36, (48,51,55,62)), (41,(48,53,56,60)),
            (30, (42,49,54,57)), (43,(50,55,59,65)),
            (32, (48,51,56,63)), (39,(51,55,58,62)),
            (34, (46,53,57,62)), (35,(47,50,55,59)),
            (36, (48,51,55,60)), (33,(45,50,55,60)),
            (39, (51,54,58,64)), (43,(47,50,55,61)),
            (32, (48,51,56,60)), (41,(48,53,56,63)),
            (35, (47,54,59,65)), (36,(48,51,55,62)),
        ),
        # (position within bar, MIDI pitch, length in beats). Once written,
        # later statements retain the rhythmic signature rather than copying
        # any pre-existing tune or stock sequences.
        "calls": (
            ((0,60,.72),(1.2,67,.46),(2.24,63,.55),(3.25,62,.44)),
            ((.45,64,.55),(1.59,60,.42),(2.7,57,1.08)),
            ((0,66,.66),(.92,63,.49),(2.18,58,.81),(3.18,62,.46)),
            ((.28,61,.64),(1.58,67,.55),(2.75,59,.96)),
            ((0,72,.72),(1.25,67,.48),(2.26,63,.64),(3.34,68,.4)),
            ((.46,63,.52),(1.6,56,.56),(2.6,60,1.09)),
            ((0,65,.66),(1.28,62,.52),(2.24,58,.72),(3.26,64,.44)),
            ((.44,62,.56),(1.72,59,.47),(2.7,54,1.1)),
            ((0,60,.72),(1.26,63,.48),(2.21,67,.63),(3.3,70,.39)),
            ((.48,68,.59),(1.66,65,.49),(2.72,60,1.04)),
            ((0,69,.65),(1.2,66,.47),(2.23,61,.73),(3.25,57,.44)),
            ((.35,67,.58),(1.65,71,.52),(2.67,65,1.08)),
            ((0,63,.67),(1.22,68,.45),(2.3,72,.64),(3.3,67,.42)),
            ((.39,67,.63),(1.62,62,.45),(2.78,58,1.02)),
            ((0,65,.67),(1.2,62,.54),(2.35,58,.64),(3.34,57,.48)),
            ((.42,59,.6),(1.58,62,.55),(2.75,55,1.05)),
            ((0,72,.71),(1.25,67,.46),(2.23,60,.62),(3.31,63,.44)),
            ((.45,65,.59),(1.68,60,.47),(2.73,55,1.02)),
            ((0,66,.65),(1.28,63,.51),(2.28,58,.65),(3.33,64,.42)),
            ((.42,61,.62),(1.66,67,.5),(2.71,59,1.04)),
            ((0,68,.72),(1.27,63,.48),(2.22,60,.64),(3.27,56,.4)),
            ((.42,65,.58),(1.67,63,.53),(2.75,56,1.05)),
            ((0,59,.66),(1.26,54,.48),(2.34,59,.64),(3.28,65,.44)),
            ((.4,67,.52),(1.58,63,.62),(2.7,60,1.17)),
        ),
    },
    # "Северный дозор": broader, dignified procession. Deep drum accents,
    # restrained high strings, slowly turning minor/major color.
    "north": {
        "bpm": 104, "seed": 771,
        "chords": (
            (33,(45,48,52,59)), (29,(45,53,57,64)),
            (30,(42,45,54,57)), (28,(44,47,52,62)),
            (33,(45,48,52,60)), (35,(47,50,54,57)),
            (36,(48,52,55,59)), (28,(44,52,55,59)),
            (33,(45,48,53,60)), (38,(50,53,57,64)),
            (31,(43,47,50,57)), (36,(48,52,55,62)),
            (29,(45,53,57,60)), (34,(46,50,53,57)),
            (38,(50,53,57,64)), (28,(44,47,52,62)),
            (33,(45,48,52,57)), (29,(45,48,53,64)),
            (35,(47,50,54,60)), (28,(44,47,52,59)),
            (38,(50,53,57,64)), (34,(46,50,53,57)),
            (28,(44,47,52,62)), (33,(45,48,52,59)),
        ),
        "calls": (
            ((.15,57,1.24),(1.8,64,.71),(2.8,59,1.12)),
            ((.35,60,1.12),(2.08,57,1.54)),
            ((.10,66,.79),(1.2,61,.93),(2.65,54,1.25)),
            ((.23,56,1.4),(2.18,62,1.61)),
            ((.12,57,.92),(1.42,60,1.22),(3.0,64,.78)),
            ((.18,66,1.28),(2.2,59,1.35)),
            ((.2,67,.9),(1.47,64,1.12),(3.0,59,.72)),
            ((.3,56,1.5),(2.4,64,1.27)),
            ((.13,69,.94),(1.48,65,1.09),(2.9,60,.91)),
            ((.25,62,1.22),(2.1,69,1.52)),
            ((.32,67,.92),(1.52,62,1.09),(3.01,59,.85)),
            ((.13,64,1.12),(2.0,67,1.59)),
            ((.1,65,1.03),(1.5,60,1.04),(2.93,57,.93)),
            ((.23,62,1.24),(2.0,65,1.56)),
            ((.12,69,.9),(1.5,64,1.2),(3.17,62,.62)),
            ((.27,56,1.54),(2.4,59,1.33)),
            ((.12,57,1.23),(1.8,64,.7),(2.84,59,1.05)),
            ((.25,60,1.11),(2.08,65,1.52)),
            ((.1,66,.8),(1.22,62,.94),(2.68,59,1.19)),
            ((.28,56,1.45),(2.15,64,1.48)),
            ((.1,65,.96),(1.5,69,1.12),(2.96,64,.98)),
            ((.22,65,1.22),(2.18,58,1.45)),
            ((.10,56,.81),(1.32,62,1.05),(2.83,59,.97)),
            ((.17,64,1.02),(1.55,59,.9),(2.81,57,1.06)),
        ),
    },
}


def texture(note, duration, dark):
    """Slowly moving electronic color, additive components only."""
    t = synth.timeline(duration)
    f = synth.hz(note)
    p = synth.TAU*f*t
    mod = .11*np.sin(synth.TAU*.86*t)
    signal = np.sin(p+mod)+.37*np.sin(2.001*p+.22)+.20*np.sin(3.003*p+.11)
    signal += .13*np.sin(4*p+.05)*(.55+.45*np.cos(synth.TAU*.72*t))
    smooth = synth.shape(t,.085 if dark else .15,.30)
    return (smooth*np.tanh(signal*.84)).astype(np.float32)


def drums():
    return {name:synth.percussion(name) for name in ("drum","snare","rim","crash")}


def score(pack, kind):
    spec = PACKS[pack]
    synth.BEAT = 60.0/spec["bpm"]
    synth.LENGTH = round(synth.SR*synth.BEAT*4*len(spec["chords"]))
    # Independent deterministic seeds let any individual pack be generated.
    synth.RNG = np.random.default_rng(spec["seed"] + {"menu":17,"hq":54,"battle":99}[kind])
    place=synth.place
    beat=synth.BEAT
    z=np.zeros((synth.LENGTH,2),dtype=np.float32)
    per=drums()
    heavy=kind=="battle"
    menu=kind=="menu"
    iron=pack=="iron"
    energy=1.0 if heavy else (.81 if menu else .65)
    for bar,(root,chord) in enumerate(spec["chords"]):
        off=bar*4
        # Widely separated sustained color provides a shared harmonic bed.
        for j,note in enumerate(chord):
            pan=(-.72,-.34,.38,.71)[j]
            place(z,synth.bowed(note,beat*4+.24,phase_seed=j+bar),off-.08,
                  (.051 if heavy else .070)*(1.13 if 8<=bar<16 else 1),pan)
            if not iron and (bar%2==0 or heavy):
                place(z,synth.bowed(note+12,beat*4+.18,phase_seed=j+bar+3),off-.06,
                      (.026 if heavy else .023)*energy,-pan)
        place(z,texture(root,beat*3.97,iron),off,.103 if iron else .094,0)
        if iron:
            pulse=(0,.5,1.5,2,2.5,3.5) if heavy else (0,1.5,2.5,3.5)
            pitch=(root,root+12,root+7,root,root+12,root+3)
        else:
            pulse=(0,1,1.5,2,3,3.75) if heavy else (0,1.5,2,3.25)
            pitch=(root,root+7,root+12,root,root+7,root+12)
        for j,pos in enumerate(pulse):
            n=pitch[j]
            if j==len(pulse)-1 and bar%4==3:
                n=root+7
            place(z,synth.bowed(n,beat*(.38 if iron else .60),True,j+bar),off+pos,
                  energy*(.146 if j==0 else .109),-.37)
            if heavy or menu:
                place(z,synth.pizz(n+12,.37*beat),off+pos+.027,energy*.068,.43)
        kicks=(0,1.45,2.48,3.50) if iron and heavy else ((0,2.0,3.5) if heavy else (0,2.5))
        for j,pos in enumerate(kicks):
            place(z,per["drum"],off+pos,energy*(.177 if not j else .139),-.11)
        snares=(1,3,3.76) if iron and heavy else ((1.5,3) if not iron else (1,3))
        for j,pos in enumerate(snares):
            place(z,per["snare"],off+pos-.04,.042*energy,-.23)
            place(z,per["snare"],off+pos,energy*(.128 if not j else .107),.13)
        if iron or heavy:
            for j,pos in enumerate((.5,1.25,2.75,3.5)):
                place(z,per["rim"],off+pos,.039*energy,(-.5,.4)[j%2])
        if bar%4==3:
            for j,pos in enumerate((3.17,3.43,3.70,3.83)):
                place(z,per["snare"],off+pos,.036*energy*(1+j*.21),(-.28,.27)[j%2])
        if bar%8==0:
            place(z,per["crash"],off,.079*energy,.26)
        # Each pack has its own melodic contour. HQ presents a deeper,
        # smaller version of the call; menu and battle use fuller voicing.
        for j,(at,note,length) in enumerate(spec["calls"][bar]):
            if kind=="hq" and j==1 and bar%2==1:
                continue
            n=note-12 if kind=="hq" else note
            g=(.122 if menu else .112 if heavy else .076)*(.8 if j else 1)
            place(z,synth.brass(n,beat*length,bar+j,swell=(not iron or j==0)),off+at,g,-.22)
            if kind!="hq":
                place(z,synth.brass(n-12,beat*length,bar+j+2,not iron),off+at+.018,.062*energy,.32)
        if heavy or (menu and 8<=bar<20):
            counter=(.36,1.35,2.36,3.14) if iron else (.5,1.7,2.54)
            for j,at in enumerate(counter):
                note=chord[(j+bar)%len(chord)]+12
                place(z,synth.bowed(note,beat*(.28 if iron else .66),iron,j+bar),off+at,.067*energy,.52 if j%2 else -.54)
                if iron:
                    place(z,texture(note-12,beat*.48,True),off+at,.038*energy,.39)
        if not iron and (bar%4 in (1,3)):
            # An independently harmonized, long low answer and a timpani lift.
            place(z,synth.brass(chord[0]-12,beat*1.65,bar,True),off+1.93,.071*energy,.22)
            place(z,per["drum"],off+3.02,.079*energy,.22)
    dry=z.copy()
    # True circular room tail preserves loop endpoints across all layers.
    for sec,gain,cross in ((.046,.078,True),(.107,.064,False),(.203,.051,True),(.31,.031,False)):
        z+=np.roll(dry[:,::-1] if cross else dry,round(sec*synth.SR),axis=0)*gain
    z=np.tanh(z*1.68)
    rms=float(np.sqrt(np.mean(z**2))); peak=float(np.max(np.abs(z)))
    # Match the original game's mixer and leave headroom for radio + effects.
    target={"menu":.16,"hq":.132,"battle":.177}[kind]
    z *= min(target/max(.001,rms),.86/max(.001,peak))
    return synth.close_seam(z)


def main():
    root=Path(__file__).resolve().parents[1]
    for pack in PACKS:
        for kind in ("menu","hq","battle"):
            synth.export(root/"audio"/"score"/pack/f"{kind}.ogg",score(pack,kind))


if __name__=="__main__":
    main()
