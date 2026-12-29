#!/usr/bin/env python3
"""Original Last Directive music and game UI sound effects. No samples or external media.

Two synchronized, seamless loops in the same tempo: quiet headquarters and urgent battle.
Run from any directory with numpy, scipy and FFmpeg installed.
"""
from pathlib import Path
import subprocess
import tempfile
import wave
import numpy as np
from scipy.signal import butter, sosfilt

ROOT = Path(__file__).resolve().parents[1]
SR = 32000
BEAT = 60.0 / 122.0
BARS = 24
N = round(BARS * 4 * BEAT * SR)
RNG = np.random.default_rng(2026122917)
TAU = np.pi * 2


def time(sec):
    return np.arange(max(1, round(sec * SR)), dtype=np.float64) / SR


def f(midi):
    return 440 * 2 ** ((midi - 69) / 12)


def env(t, a, r, sustain=1):
    return np.minimum(t / max(a, .001), 1) * np.minimum((t[-1] - t) / max(r, .001), 1) * (sustain + (1-sustain)*np.exp(-t*3))


def lead(midi, sec, color):
    t = time(sec)
    hz = f(midi)
    ph = TAU*hz*t + .08*np.sin(TAU*4.8*t)*np.minimum(t, 1)
    if color == 'brass':
        # Short synth horns, dark low-mid body; synthetic additive signal only.
        z = sum(np.sin(ph*k + .04*k) * (1/k)**1.17 * (min(1.0, 1700/(hz*k))) for k in range(1,8))
        z = .72*z + .28*np.sin(TAU*hz*1.0038*t)
        z = np.tanh(z*.86)*env(t,.045,.15,.78)
    elif color == 'string':
        z = (.56*np.sin(ph) + .21*np.sin(ph*2) + .12*np.sin(ph*3) + .10*np.sin(TAU*hz*.997*t))
        z *= env(t,.26,.40,.96)
    elif color == 'key':
        z = np.sin(ph) + .29*np.exp(-t*7)*np.sin(ph*2) + .16*np.exp(-t*9)*np.sin(ph*3.007)
        z *= env(t,.008,.18,.72)*np.exp(-t*1.25)
    else:
        z = (.78*np.sin(ph)+.25*np.sin(ph*2)+.08*np.sin(ph*3)) * env(t,.023,.10,.65) * np.exp(-t*.35)
    return z.astype(np.float32)


def filtered_noise(t, low, high):
    return sosfilt(butter(2,[low,high], fs=SR,btype='bandpass',output='sos'), RNG.normal(0,1,len(t)))


def drum(kind, strength=1):
    if kind == 'kick':
        t = time(.34); z = np.sin(TAU*(44*t+90*.035*(1-np.exp(-t/.035))))*np.exp(-t*13)
        z += filtered_noise(t,800,4000)*np.exp(-t*45)*.13
    elif kind == 'tom':
        t = time(.34); z = (np.sin(TAU*(68*t+33*.052*(1-np.exp(-t/.052))))+.18*np.sin(TAU*115*t))*np.exp(-t*12)
    elif kind == 'snare':
        t = time(.22); z = filtered_noise(t,1100,8800)*np.exp(-t*20)*.77
        z += np.sin(TAU*179*t)*np.exp(-t*27)*.26
    elif kind == 'hat':
        t = time(.15); z = filtered_noise(t,5100,14200)*np.exp(-t*34)*.48
    else:
        t = time(1.1); z = filtered_noise(t,1100,11000)*np.exp(-t*4)*.36
        for freq in [411,687,1208,1839,2462]: z += .06*np.sin(TAU*freq*t)*np.exp(-t*6)
    return (z * env(t,.0015,.028) * strength).astype(np.float32)


def place(mix, audio, beat, gain, pan=0):
    start = round(beat*BEAT*SR)
    ids = (np.arange(len(audio)) + start) % len(mix)
    mix[ids,0] += audio * gain * np.sqrt((1-pan)/2)
    mix[ids,1] += audio * gain * np.sqrt((1+pan)/2)


# Deliberately original 24-bar harmonic path and staggered signatures.
CHORDS = [(38,[53,57,62]),(34,[50,53,60]),(41,[55,57,64]),(36,[51,58,62]),
          (43,[53,57,62]),(39,[50,55,62]),(45,[55,60,64]),(38,[53,57,60]),
          (38,[53,57,65]),(34,[50,55,57]),(41,[53,58,64]),(36,[55,58,63]),
          (43,[55,58,62]),(39,[53,58,62]),(45,[55,60,64]),(38,[53,57,65]),
          (34,[50,57,62]),(36,[51,55,62]),(43,[53,58,62]),(39,[55,58,65]),
          (45,[55,60,64]),(41,[53,57,64]),(36,[50,55,58]),(38,[53,57,62])]


def score(battle):
    z = np.zeros((N,2),dtype=np.float32)
    for bar,(root,chord) in enumerate(CHORDS):
        off=bar*4
        for k,m in enumerate(chord):
            place(z,lead(m, 4*BEAT+.45,'string'),off-.09,.07 if battle else .105,[-.62,.08,.56][k])
        for b in ([0,1.5,2.5,3.25] if battle else [0,2.25]):
            place(z,lead(root if b!=3.25 else root+7,.49*BEAT,'bass'),off+b,.18 if battle else .105,0)
        if battle:
            for b in [0, 2, 2.75] if bar%2==1 else [0,1.75,3.25]:
                place(z,drum('kick'),off+b,.19,0)
            for b in [1,3]: place(z,drum('snare'),off+b,.16,0.07)
            if bar%4==3:
                for b in [3.25,3.5,3.75]: place(z,drum('snare',.7),off+b,.11,-.10)
                place(z,drum('tom'),off+2.55,.18,-.34)
            for j in range(8):
                place(z,drum('hat',1 if j%2==0 else .6),off+j*.5,.10,(-1 if j%2 else 1)*.38)
            if bar%8==0: place(z,drum('cym'),off,.13,.22)
            # Three little calls alternate with chords, and an off-beat reply.
            if bar%4 in [0,2]:
                pitches = [chord[1]+12, chord[0]+12, chord[2]+12]
                for b,m,d in zip([.0,1.33,2.8],pitches,[.6,.38,.77]):
                    place(z,lead(m,d*BEAT,'brass'),off+b,.112,-.23)
                    place(z,lead(m-12,d*BEAT,'brass'),off+b+.035,.067,.32)
            else:
                for b,m,d in zip([.65,2.1,3.3],[chord[2],chord[1],chord[0]+12],[.44,.55,.31]):
                    place(z,lead(m,d*BEAT,'brass'),off+b,.102,.26)
            if bar>=16:
                for j in range(4): place(z,lead(chord[(j+bar)%3]+12,.27*BEAT,'key'),off+j+.18,.034,-.25)
        else:
            if bar%2==0: place(z,drum('tom'),off,.06,-.17)
            pitches = [chord[2],chord[0]+12,chord[1]+12]
            for k,(b,m) in enumerate(zip([.63,1.9,3.27],pitches)):
                place(z,lead(m,1.2*BEAT,'key'),off+b,.073,[-.42,.25,.5][k])
            if bar%4==3: place(z,drum('cym'),off+3.1,.021,.34)
    # Small circular delay adds space without a seam at the loop point.
    a=z.copy(); z += .105*np.roll(a[:,::-1],round(.137*SR),axis=0); z += .065*np.roll(a,round(.217*SR),axis=0)
    z=np.tanh(z*1.48)
    rms=np.sqrt(np.mean(z**2)); target = .178 if battle else .109
    z*=min(target / max(.001,rms),.88/max(.001,np.max(np.abs(z))))
    # Last and first samples interpolate smoothly across the sub-millisecond seam.
    r=64; target=(z[0]+z[-1])/2
    for k in range(r):
        w=(1-k/r)**2
        z[k]=z[k]*(1-w)+target*w
        z[-1-k]=z[-1-k]*(1-w)+target*w
    return z


def export(path,z):
    path.parent.mkdir(parents=True,exist_ok=True)
    z=np.asarray(z)
    if z.ndim==1: z=z[:,None]
    with tempfile.TemporaryDirectory() as td:
        source=Path(td)/'source.wav'
        with wave.open(str(source),'wb') as w:
            w.setnchannels(z.shape[1]); w.setsampwidth(2); w.setframerate(SR)
            w.writeframes((32767*np.clip(z,-.97,.97)).astype('<i2').tobytes())
        if path.suffix=='.wav': path.write_bytes(source.read_bytes())
        else: subprocess.run(['ffmpeg','-hide_banner','-loglevel','error','-y','-i',str(source),'-c:a','libvorbis','-q:a','3',str(path)],check=True)


def chime(pitches, dur=.37):
    t=time(dur); z=np.zeros_like(t)
    for k,m in enumerate(pitches):
        st=round(k*.065*SR); q=t[:len(t)-st]; phase=TAU*f(m)*q
        z[st:]+=.29*(np.sin(phase)+.20*np.sin(phase*2.013))*np.exp(-q*13)*env(q,.008,.035)
    return np.tanh(z*.83)


def noise_cue(dur, low, high, pitch, fall):
    t=time(dur); z=filtered_noise(t,low,high)*np.exp(-t*fall)*.24
    z+=.12*np.sin(TAU*(pitch*t+20*.03*(1-np.exp(-t/.03))))*np.exp(-t*(fall+2))
    return z*env(t,.008,.035)


def main():
    for key,battle in [('hq',False),('battle',True)]:
        z=score(battle); print(key,len(z)/SR,'RMS',float(np.sqrt(np.mean(z*z))),flush=True)
        export(ROOT/f'audio/score/{key}.ogg',z)
    sfx={'skill_ready.wav':chime([69,76,81]),'skill_used.wav':chime([55,62,69,76],.42),
         'piece.ogg':noise_cue(.25,280,2600,195,17),
         'squelch.ogg':noise_cue(.18,1350,4700,620,19),
         'stamp.ogg':noise_cue(.32,150,1800,102,12),
         'cutoff.ogg':noise_cue(.63,450,4600,158,5),
         'wave_clear.ogg':chime([57,62,65,69],.54),
         'boss.ogg':chime([40,41,52,58],.68),
         'preview.ogg':chime([60,67],.30)}
    for path,z in sfx.items(): export(ROOT/'audio/dispatch'/path,z)

if __name__=='__main__': main()
