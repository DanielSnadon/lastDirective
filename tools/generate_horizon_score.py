#!/usr/bin/env python3
"""Original Horizon 0.9.2 score and radio texture.

All events are authored here and every sound is additive/subtractive synthesis:
no sample bank, borrowed tune, protected recording or external music.
HQ and battle share tempo, key, time signature and exact loop length.
Run with NumPy, SciPy and FFmpeg.
"""
from pathlib import Path
import math
import subprocess
import tempfile
import wave

import numpy as np
from scipy.signal import butter, sosfilt

ROOT = Path(__file__).resolve().parents[1]
SR = 32000
BPM = 116
BEAT = 60.0 / BPM
BARS = 24
LENGTH = round(SR * BEAT * 4 * BARS)
TAU = np.pi * 2.0
RNG = np.random.default_rng(2026122922)


def timeline(seconds):
    return np.arange(max(2, round(seconds * SR)), dtype=np.float64) / SR


def hz(note):
    return 440.0 * 2.0 ** ((note - 69) / 12.0)


def shape(t, attack, release):
    a = np.minimum(t / max(attack, .001), 1.0)
    r = np.minimum((t[-1] - t) / max(release, .001), 1.0)
    return np.maximum(0.0, a * r)


def noise(t, low, high):
    filt = butter(2, [low, high], btype="bandpass", fs=SR, output="sos")
    return sosfilt(filt, RNG.normal(0.0, 1.0, t.size))


def brass(note, duration, seed=0, swell=False):
    """Breathing low brass choir with evolving spectral brightness and detune."""
    t = timeline(duration)
    f = hz(note)
    vibrato = .075 * np.sin(TAU * (4.1 + .21 * (seed % 3)) * t + seed*.17)
    ph = TAU * f * t + vibrato * np.minimum(1, t*3)
    brightness = .70 + .30 * np.exp(-t*3.1) + (.17*t/t[-1] if swell else 0)
    s = np.zeros_like(t)
    for k in range(1, 10):
        amp = (1.0 / k**1.05) * math.exp(-((f*k)/2300.0)**2)
        s += amp * brightness**(k/2) * np.sin(k*ph + .035*k*k)
    s = .80*s + .12*np.sin(TAU*f*.9960*t + .15) + .13*np.sin(TAU*f*1.0046*t + .24)
    breath = noise(t, 350, 2400) * (.028 + .020*np.exp(-t*9))
    dynamics = (.75 + .25*np.minimum(t/.19,1)) * (1 if swell else .80 + .20*np.exp(-t*1.4))
    return (np.tanh(.94*s + breath) * shape(t, .048 if swell else .029, .23) * dynamics).astype(np.float32)


def bowed(note, duration, short=False, phase_seed=0):
    """Tight string ostinato and bowed sustained layers, three detuned voices."""
    t = timeline(duration)
    f = hz(note)
    s = np.zeros_like(t)
    for voice, detune in enumerate((-0.0031, 0.0, 0.0027)):
        ph = TAU*f*(1+detune)*t + .035*np.sin(TAU*(4.5+.24*voice)*t + voice + phase_seed)
        s += sum((.72/k**1.35)*math.exp(-((k*f)/2200)**2)*np.sin(k*ph + .08*k*k)
                 for k in range(1, 7))/3
    if short:
        env = shape(t, .013, .070)*(.46+.54*np.exp(-t*9.5))
    else:
        env = shape(t, .18, .35)*(.85+.15*np.sin(TAU*2.7*t+phase_seed)**2)
    return (s*env).astype(np.float32)


def pizz(note, duration):
    t = timeline(duration)
    ph = TAU*hz(note)*t
    s = np.sin(ph) + .27*np.sin(2*ph)*np.exp(-t*8) + .17*np.sin(3.003*ph)*np.exp(-t*10)
    return (s*shape(t,.008,.075)*np.exp(-t*4.6)).astype(np.float32)


def percussion(kind):
    if kind == "drum":
        t = timeline(.43)
        s = .94*np.sin(TAU*(48*t+61*.041*(1-np.exp(-t/.041))))*np.exp(-t*10.0)
        s += .13*np.sin(TAU*112*t)*np.exp(-t*18)+.08*noise(t,220,2200)*np.exp(-t*24)
    elif kind == "snare":
        t = timeline(.29)
        # Multiple short snare-wire rebounds, with a low wooden body.
        n = noise(t, 1000, 6200)
        rebound = np.exp(-t*14) * (.71 + .29*np.cos(TAU*29*t)**2)
        s = n*.67*rebound + .23*np.sin(TAU*(156*t + 28*.025*(1-np.exp(-t/.025))))*np.exp(-t*23)
        s += .065*noise(t,500,1650)*np.exp(-t*11)
    elif kind == "rim":
        t = timeline(.12)
        s = noise(t, 1600, 4700)*.32*np.exp(-t*48)
        s += .18*np.sin(TAU*705*t)*np.exp(-t*52)
    else:
        t = timeline(1.15)
        s = .35*noise(t, 1000, 7800)*np.exp(-t*4.8)
        s += sum(.052*np.sin(TAU*f*t)*np.exp(-t*(4.5+i*.3)) for i, f in enumerate((293,441,741,1037,1621,2293)))
    return (s * shape(t,.0016,.035)).astype(np.float32)


def place(z, sample, beat, level, pan=0.0):
    pos = (np.arange(sample.size) + round(beat*BEAT*SR)) % z.shape[0]
    z[pos,0] += sample * level * math.sqrt(.5*(1-pan))
    z[pos,1] += sample * level * math.sqrt(.5*(1+pan))


# Original 24-bar harmonic arc: minor pedal, chromatical inner voice, wider
# middle section, then a different contour returning to the root. Harmonies
# are specified independently here rather than derived from any reference.
CHORDS = (
    (38,(50,53,57,64)), (43,(50,55,58,62)), (34,(50,53,57,62)), (37,(49,52,55,58)),
    (38,(50,53,57,63)), (39,(51,55,58,62)), (36,(48,52,55,62)), (45,(49,52,57,63)),
    (38,(50,53,57,64)), (41,(48,53,57,62)), (35,(47,50,53,57)), (43,(50,55,58,64)),
    (34,(50,53,58,62)), (39,(51,55,58,65)), (36,(48,52,55,62)), (45,(49,52,57,64)),
    (38,(50,53,57,62)), (43,(50,55,58,65)), (39,(51,55,58,62)), (34,(50,53,57,62)),
    (36,(48,52,55,63)), (37,(49,52,55,58)), (45,(49,52,57,64)), (38,(50,53,57,64))
)

# The main call is an authored five-tone contour with asymmetrical rests.
# The returns vary pitches and placement, and battle adds a counterline.
# (Beat within bar, MIDI note, note length in beats.)
CALLS = {
    0: ((.0,62,1.0),(1.50,65,.34),(2.0,57,.75),(3.32,64,.40)),
    1: ((.25,62,.70),(1.27,58,.48),(2.52,55,.82)),
    2: ((.0,62,.56),(.92,57,.38),(1.7,53,.82),(3.1,65,.46)),
    3: ((.34,61,.64),(1.51,55,.37),(2.72,58,.76)),
    4: ((.0,62,.93),(1.5,63,.48),(2.38,57,.58),(3.2,65,.46)),
    5: ((.32,67,.66),(1.72,62,.47),(2.66,58,.88)),
    6: ((.0,60,.62),(1.26,64,.38),(2.0,55,.70),(3.08,62,.48)),
    7: ((.32,61,.62),(1.52,64,.42),(2.7,57,1.0)),
    8: ((.0,74,.72),(1.38,69,.47),(2.36,65,.83)),
    9: ((.33,65,.72),(1.62,62,.44),(2.8,60,.75)),
    10: ((.1,59,.65),(1.00,65,.38),(2.25,62,.68),(3.3,57,.45)),
    11: ((.0,67,.8),(1.55,64,.42),(2.7,58,.93)),
    12: ((.0,62,1.12),(1.7,65,.34),(2.4,58,.8)),
    13: ((.33,67,.56),(1.3,63,.5),(2.78,70,.87)),
    14: ((.16,64,.70),(1.5,60,.38),(2.13,55,.85)),
    15: ((.32,61,.53),(1.9,64,.56),(3.06,69,.55)),
    16: ((.0,62,.7),(1.0,65,.48),(2.18,57,.85),(3.55,64,.31)),
    17: ((.35,67,.66),(1.5,62,.5),(2.5,58,.82)),
    18: ((.0,63,.76),(1.36,67,.41),(2.24,58,.8),(3.22,62,.39)),
    19: ((.28,62,.62),(1.8,57,.52),(2.72,65,.72)),
    20: ((.0,60,.66),(1.25,63,.46),(2.0,55,.68)),
    21: ((.36,61,.50),(1.45,58,.47),(2.44,52,.84)),
    22: ((.12,57,.62),(1.5,64,.47),(2.14,61,.59),(3.15,64,.42)),
    23: ((.0,65,.53),(1.26,57,.52),(2.3,62,1.32)),
}


def score(kind):
    assert kind in ("menu", "hq", "battle")
    z = np.zeros((LENGTH,2),dtype=np.float32)
    strong = kind == "battle"
    menu = kind == "menu"
    level = 1.0 if strong else (.88 if menu else .65)
    drum = {name: percussion(name) for name in ("drum","snare","rim","crash")}
    for bar, (root,chord) in enumerate(CHORDS):
        off = bar*4
        # A soft string bed with held common tones; still the atmosphere is
        # determined by the marching rhythm, not by calm piano arpeggiation.
        for k, note in enumerate(chord):
            gain = (.058 if strong else .076) * (1.1 if 8 <= bar < 16 else 1)
            place(z,bowed(note,4*BEAT+.26,phase_seed=k+bar),off-.08,gain,(-.68,-.21,.38,.69)[k])
        place(z,bowed(root,3.94*BEAT,phase_seed=bar),off,.082 if strong else .095,0)
        pulse = [(0,root),(0.75,root),(1.5,root+7),(2.0,root),(2.75,root),(3.5,root+12)]
        if bar%4==3:
            pulse[-1] = (3.5,root+7)
        for k,(b,note) in enumerate(pulse):
            if kind=="hq" and k in (1,5):
                continue
            gain = (.15 if strong else .105 if menu else .075) * (1.05 if k in (0,3) else .75)
            for pan,tune in ((-.36,0),(.38,12)):
                place(z,bowed(note+tune,(.41 if k<5 else .28)*BEAT,True,phase_seed=k+bar),off+b,gain*(.78 if tune else 1.0),pan)
        # Restrained field-drum style cadence; accented halves and an
        # occasional syncopated flourish, not a quotation of a military song.
        kick_hits = [0,2.50] if kind=="hq" else ([0,1.78,2.75] if bar%2==0 else [0,2,3.32])
        for k,b in enumerate(kick_hits):
            place(z,drum["drum"],off+b,level*(.18 if strong else .16)*(.82 if k else 1),-.12)
        for b in [1.0,3.0]:
            place(z,drum["snare"],off+b-.037,.044*level,-.12)
            place(z,drum["snare"],off+b,(.145 if strong else .123 if menu else .088),.07)
        if bar%2==1 or strong:
            for k,b in enumerate([.50,1.75,2.50,3.58]):
                place(z,drum["rim"],off+b,.044*level,(-.40,.32)[k%2])
        if bar%4==3:
            for k,b in enumerate([3.25,3.50,3.75]):
                place(z,drum["snare"],off+b,(.064+.017*k)*level,(-.25,.25)[k%2])
        if bar%8==0:
            place(z,drum["crash"],off,.092*level,.29)
        # HQ carries the lower answer while battle and menu state the main
        # horn phrase. HQ still has a deliberate procession and solid accents.
        for k,(beat,note,dur) in enumerate(CALLS[bar]):
            if kind=="hq" and (k==1 or (bar%2==1 and k==3)):
                continue
            low_note = note-12 if kind=="hq" or (menu and bar>=8 and bar<12) else note
            g = .137 if menu else (.122 if strong else .073)
            g *= .84 if k==1 else 1.0
            place(z,brass(low_note,dur*BEAT,bar*4+k,k==0),off+beat,g,-.19)
            if strong or menu:
                place(z,brass(low_note-12,dur*BEAT,bar*4+k+1,k==0),off+beat+.023,.066 if strong else .052,.29)
        # Counter-line entrances are varied by section. The mid-section of
        # the menu builds dramatic tension but leaves room for UI and radio.
        if strong or (menu and 8<=bar<24):
            for j,b in enumerate([.35,1.2,2.3,3.05]):
                tone=chord[(j+bar)%len(chord)] + (12 if bar>=16 else 0)
                place(z,bowed(tone,.32*BEAT,True,phase_seed=j+bar),off+b,.071 if strong else .052,.52 if j%2 else -.56)
        if (menu or strong) and bar%4 in (1,3):
            place(z,brass(chord[0]-12,1.5*BEAT,bar,True),off+1.98,.049 if strong else .062,.15)
        if bar>=16:
            place(z,pizz(chord[1]+12,.35*BEAT),off+1.85,.042*level,-.35)
    # A short true circular ambience keeps the exact loop endpoint intact.
    dry=z.copy()
    for seconds,gain,cross in ((.049,.085,True),(.107,.064,False),(.183,.043,True),(.276,.024,False)):
        z+= np.roll(dry[:,::-1] if cross else dry,round(seconds*SR),axis=0)*gain
    z = np.tanh(z*1.63)
    rms = max(.001, float(np.sqrt(np.mean(z**2))))
    peak = max(.001,float(np.max(np.abs(z))))
    target = {"menu":.160,"hq":.132,"battle":.177}[kind]
    z *= min(target/rms,.87/peak)
    return close_seam(z)


def close_seam(samples):
    z=samples.copy()
    size=80
    edge=(z[0]+z[-1])/2
    for i in range(size):
        w=(1-i/size)**2
        z[i]=z[i]*(1-w)+edge*w
        z[-1-i]=z[-1-i]*(1-w)+edge*w
    return z


def radio_sound(kind):
    if kind=="carrier":
        t=timeline(1.72)
        n=noise(t,850,3250)
        texture=(.65+.35*np.sin(TAU*7.1*t+.4)**2)*n*.19
        texture+=.033*np.sin(TAU*1120*t)*(.72+.28*np.sin(TAU*3.7*t))
        return close_seam(texture.astype(np.float32))
    t=timeline(.13)
    # Short transmitter relay, not a recording of real equipment.
    s=.29*noise(t,800,4000)*np.exp(-t*38)
    s+=.18*np.sin(TAU*(530*t+130*.02*(1-np.exp(-t/.02))))*np.exp(-t*33)
    return (s*shape(t,.0015,.025)).astype(np.float32)


def export(path,z,quality=2.8):
    path.parent.mkdir(parents=True,exist_ok=True)
    data = z if z.ndim==2 else z[:,None]
    with tempfile.TemporaryDirectory() as td:
        tmp=Path(td)/"audio.wav"
        with wave.open(str(tmp),"wb") as w:
            w.setnchannels(data.shape[1])
            w.setsampwidth(2)
            w.setframerate(SR)
            w.writeframes((32767*np.clip(data,-.97,.97)).astype("<i2").tobytes())
        subprocess.run(["ffmpeg","-hide_banner","-loglevel","error","-y","-i",str(tmp),
                        "-c:a","libvorbis","-q:a",str(quality),str(path)],check=True)
    print(path.relative_to(ROOT),f"{len(z)/SR:.3f}s peak={np.max(np.abs(z)):.3f} RMS={np.sqrt(np.mean(z*z)):.3f} {path.stat().st_size} bytes",flush=True)


def main():
    for kind in ("menu","hq","battle"):
        export(ROOT/"audio"/"score"/f"{kind}.ogg",score(kind))
    for kind in ("carrier","open"):
        export(ROOT/"audio"/"dispatch"/f"radio_{kind}.ogg",radio_sound(kind),3)


if __name__=="__main__":
    main()
