#!/usr/bin/env python3
"""Makes the timer sounds. Needs numpy. Each second of the timer plays one."""
import pathlib
import wave

import numpy as np

RATE = 22050
out = pathlib.Path("assets/sounds")
out.mkdir(parents=True, exist_ok=True)


def tone(hz, seconds, fade):
    t = np.arange(int(RATE * seconds)) / RATE
    y = np.sin(2 * np.pi * hz * t) + 0.25 * np.sin(4 * np.pi * hz * t)
    y *= np.minimum(1, t / 0.002) * np.minimum(1, (seconds - t) / fade)
    return y / np.abs(y).max()


def click():
    t = np.arange(int(RATE * 0.03)) / RATE
    y = np.sin(2 * np.pi * 1900 * t) * np.exp(-t * 260)
    return y / np.abs(y).max()


def save(name, sound, level, times=(0,), length=None):
    x = np.zeros(int(RATE * (length or 0.9)))
    for at in times:
        i = int(at * RATE)
        x[i:i + len(sound)] += sound[: len(x) - i] * level
    with wave.open(str(out / f"{name}.wav"), "wb") as w:
        w.setparams((1, 2, RATE, 0, "NONE", ""))
        w.writeframes((x * 32767).astype("<i2").tobytes())


# One sound for each second, never more. Barely there at first, a clear beep
# only when the time is nearly up.
save("tick", click(), 0.16, length=0.1)
save("beep", tone(1000, 0.09, 0.04), 0.75, length=0.15)
save("end", tone(1320, 0.55, 0.25), 0.9, length=0.6)
# The reminder: three rising notes that ring on, for Android's notifications.
def bell(hz, seconds):
    t = np.arange(int(RATE * seconds)) / RATE
    y = np.sin(2 * np.pi * hz * t) + 0.4 * np.sin(4 * np.pi * hz * t) * np.exp(-t * 6)
    return y * np.exp(-t * 3.2) * np.minimum(1, t / 0.004)


raw = pathlib.Path("android/app/src/main/res/raw")
raw.mkdir(parents=True, exist_ok=True)
out = raw
ring = np.zeros(int(RATE * 2.2))
for at, hz in ((0, 659.3), (0.18, 830.6), (0.36, 987.8), (0.95, 830.6), (1.13, 987.8)):
    note = bell(hz, 2.2 - at)
    i = int(at * RATE)
    ring[i:i + len(note)] += note[: len(ring) - i]
save("reminder", ring / np.abs(ring).max(), 0.85, length=2.2)
print("Sounds written.")
