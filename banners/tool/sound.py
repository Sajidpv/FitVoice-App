#!/usr/bin/env python3
"""Music for the films, made here so that nobody else owns it. The beat stops
at "Hold on" and returns at "Continue".
python3 banners/tool/sound.py out.wav SECONDS PAUSE_FROM PAUSE_TO [REST_FROM REST_TO]"""
import sys, wave
import numpy as np
R = 48000
out, sec, a, b, *rest = sys.argv[1:]
sec, a, b = float(sec), float(a), float(b)
r0, r1 = (float(rest[0]), float(rest[1])) if rest else (-1, -1)
N = int(sec * R); y = np.zeros((N, 2)); rng = np.random.default_rng(4)
def put(x, t, g=1.0, pan=0.0):
    i = int(t * R)
    if i >= N: return
    x = x[:N - i] * g
    y[i:i + len(x), 0] += x * (1 - max(0, pan)); y[i:i + len(x), 1] += x * (1 + min(0, pan))
def t_(s): return np.arange(int(R * s)) / R
def kick():
    t = t_(.28); return np.sin(2 * np.pi * (48 * t + 9 * (1 - np.exp(-t * 30)))) * np.exp(-t * 13)
def clap():
    t = t_(.16); n = rng.standard_normal(len(t)); n = n - np.convolve(n, np.ones(12) / 12, 'same')
    return n * (np.exp(-t * 34) + .5 * np.exp(-abs(t - .013) * 400)) * .4
def hat():
    t = t_(.05); n = rng.standard_normal(len(t)); return np.diff(n, prepend=0) * np.exp(-t * 95) * .22
def bass(f, s):
    t = t_(s); x = sum(np.sin(2 * np.pi * f * k * t) / k ** 1.6 for k in range(1, 7)); return np.tanh(x * 1.3) * np.exp(-t * 3.4) * np.minimum(1, t / .004) * np.minimum(1, (s - t) / .02)
def pluck(f):
    t = t_(.5); return sum(np.sin(2 * np.pi * f * k * t) * np.exp(-t * (6 + 5 * k)) / k for k in (1, 2, 3)) * np.minimum(1, t / .003)
def beep(f=1320, s=.12):
    t = t_(s); return (np.sin(2 * np.pi * f * t) + .25 * np.sin(4 * np.pi * f * t)) * np.minimum(1, t / .002) * np.minimum(1, (s - t) / .04)
beat = 60 / 112
def phrase(t0, t1, soft=False):
    k = 0; root = [55, 55, 65.41, 49]
    while t0 + k * beat < t1 - .05:
        t = t0 + k * beat; f = root[(k // 4) % 4]
        if not soft:
            put(kick(), t, .9)
            if k % 2: put(clap(), t, .55)
        for h in (0, .5): put(hat(), t + h * beat, .5 if h else .3, .3 if h else -.3)
        put(bass(f, beat * .7), t, .30); put(bass(f * (1.5 if k % 4 == 3 else 1), beat * .4), t + beat * .5, .20)
        for j, m in enumerate((4, 6, 8) if k % 2 == 0 else (6, 5)): put(pluck(f * m), t + j * beat / 4, .09, (-.4, .1, .5)[j])
        k += 1
if r0 < 0: phrase(0, a); phrase(b, sec - 1.0)
else: phrase(0, a); phrase(b, r0); phrase(r0, r1, True); phrase(r1, sec - 1.0)
put(beep(880, .09), a, .30); put(beep(660, .14), a + .11, .30)
put(beep(660, .09), b - .02, .30); put(beep(990, .16), b + .09, .30)
put(sum(pluck(f) for f in (220, 330, 440)), sec - 1.1, .3)
y = np.tanh(y * 1.05); y /= np.abs(y).max() / .8
y[-int(R * .4):] *= np.linspace(1, 0, int(R * .4))[:, None]
with wave.open(out, 'wb') as w: w.setparams((2, 2, R, 0, 'NONE', '')); w.writeframes((y * 32767).astype('<i2').tobytes())
