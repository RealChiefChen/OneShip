"""Builds what one can hear in the space bar: the band, the other guests, voices, steps and drinks.

    python3 tools/build_bar_sounds.py          (needs Python 3 with numpy)

Overwrites bar_music.wav, bar_crowd.wav, voice_1..3.wav, step.wav, pour.wav, sip.wav, glass.wav and beep.wav
in assets/sounds, so make changes to them here.

The band plays 16 bars of swing at 120 beats a minute, and then the same again. bar/space_bar.gd knows that
tempo, because everybody dances to it.
"""
import wave
from pathlib import Path

import numpy as np

FOLDER = Path(__file__).resolve().parent.parent / "assets/sounds"
RATE = 22050
BEAT = 0.5
BARS = 16
TAU = 2.0 * np.pi
rng = np.random.default_rng(5)


def times(length):
    return np.arange(int(length * RATE)) / RATE


def band(sound, low, high):
    """Only what is between two pitches."""
    spectrum = np.fft.rfft(sound)
    pitch = np.fft.rfftfreq(len(sound), 1 / RATE)
    edge = lambda x: np.clip(x, 0, 1)
    return np.fft.irfft(spectrum * edge((pitch - low * 0.8) / (low * 0.4 + 1)) * edge((high * 1.2 - pitch) / (high * 0.4 + 1)), len(sound))


def noise(length):
    return rng.uniform(-1, 1, int(length * RATE))


def save(name, sound, loudness=0.8):
    sound = np.tanh(sound / np.max(np.abs(sound)) * 1.15)
    sound = sound / np.max(np.abs(sound)) * loudness
    with wave.open(str(FOLDER / f"{name}.wav"), "wb") as file:
        file.setnchannels(1)
        file.setsampwidth(2)
        file.setframerate(RATE)
        file.writeframes((sound * 32767).astype("<i2").tobytes())
    print(f"{name}.wav: {len(sound) / RATE:.1f} s")


class Loop:
    """A stretch of time without an end: whatever is still sounding there goes on at the beginning."""

    def __init__(self, length):
        self.sound = np.zeros(int(round(length * RATE)))

    def add(self, at, sound, loud=1.0):
        start = int(round(at * RATE))
        spots = (start + np.arange(len(sound))) % len(self.sound)
        np.add.at(self.sound, spots, sound * loud)


# ------------------------------------------------------------------- the band

def hertz(note):
    return 440.0 * 2.0 ** ((note - 69) / 12.0)


def swing(beat):
    """The second half of every beat comes late."""
    whole = np.floor(beat)
    part = beat - whole
    return (whole + (part / 0.5 * 0.64 if part <= 0.5 else 0.64 + (part - 0.5) / 0.5 * 0.36)) * BEAT


def bass(note, length):
    t = times(length + 0.12)
    f = hertz(note)
    slide = f * (1.0 - 0.06 * np.exp(-t * 60))
    phase = TAU * np.cumsum(slide) / RATE
    body = np.sin(phase) + 0.45 * np.sin(2 * phase) * np.exp(-t * 7) + 0.20 * np.sin(3 * phase) * np.exp(-t * 14)
    return body * np.exp(-t * 2.6) * np.clip(t / 0.006, 0, 1) * np.clip((length + 0.12 - t) / 0.10, 0, 1) + 0.12 * band(noise(length + 0.12), 700, 2400)[:len(t)] * np.exp(-t * 70)


def reed(note, length, second=False):
    """Something like a clarinet, from a place with more moons."""
    t = times(length + 0.10)
    f = hertz(note)
    vibrato = 1.0 + 0.007 * np.sin(TAU * 5.6 * t) * np.clip((t - 0.18) / 0.2, 0, 1)
    scoop = 1.0 - 0.045 * np.exp(-t * 28)
    phase = TAU * np.cumsum(f * vibrato * scoop) / RATE
    index = (1.25 if not second else 2.1) * (0.55 + 0.45 * np.exp(-t * 5))
    tone = np.sin(phase + index * np.sin(2 * phase)) + 0.22 * np.sin(3 * phase) + (0.25 * np.sin(phase * 1.5) if second else 0.0)
    return tone * np.clip(t / 0.018, 0, 1) * np.clip((length + 0.10 - t) / 0.09, 0, 1) * (0.72 + 0.28 * np.exp(-t * 3.5)) + 0.03 * noise(length + 0.10)[:len(t)] * np.exp(-t * 20)


def organ(notes, length):
    t = times(length + 0.05)
    total = np.zeros(len(t))
    for note in notes:
        f = hertz(note)
        for k, loud in ((0.5, 0.35), (1, 1.0), (2, 0.55), (3, 0.40), (4, 0.20), (6, 0.10)):
            total += loud * np.sin(TAU * f * k * t + note + 0.10 * np.sin(TAU * 6.4 * t))
    return total * np.clip(t / 0.005, 0, 1) * np.clip((length + 0.05 - t) / 0.05, 0, 1) * (1.0 + 0.18 * np.sin(TAU * 6.4 * t)) * np.exp(-t * 3)


def ride(loud=1.0):
    t = times(0.55)
    metal = sum(np.sin(TAU * f * t + f) for f in (3170, 4230, 5410, 6320, 7480, 8890)) / 6
    return loud * (0.55 * metal * np.exp(-t * 9) + 0.75 * band(noise(0.55), 5000, 10000) * np.exp(-t * 16))


def hat():
    t = times(0.08)
    return band(noise(0.08), 6000, 10500) * np.exp(-t * 60)


def brush(length=0.20):
    t = times(length)
    return band(noise(length), 900, 5500) * np.exp(-t * 17) + 0.35 * np.sin(TAU * 185 * t) * np.exp(-t * 32)


def kick():
    t = times(0.22)
    return np.sin(TAU * np.cumsum(48 + 75 * np.exp(-t * 38)) / RATE) * np.exp(-t * 15)


def drip(note):
    """A drum that nobody on Earth has a name for."""
    t = times(0.18)
    return np.sin(TAU * np.cumsum(hertz(note) * (1.0 + 0.9 * np.exp(-t * 45))) / RATE) * np.exp(-t * 24)


D2, E2, F2, G2, A2, B2, C3, D3, E3, F3, G3, A3 = 38, 40, 41, 43, 45, 47, 48, 50, 52, 53, 55, 57
A4, Bb4, B4, C5, Cs5, D5, E5, F5, Fs5, G5, Gs5, A5, Bb5, B5, C6 = 69, 70, 71, 72, 73, 74, 76, 77, 78, 79, 80, 81, 82, 83, 84

WALK = [[D2, F2, A2, C3], [G2, Bb4 - 24, D3, F3], [A2, C3 + 1, E3, G3], [D3, A2, F2, E2],
        [D2, E2, F2, F2 + 1], [G2, A2, Bb4 - 24, G2], [E2, G2 + 1, A2, G2], [D2, A2, D3, C3],
        [F2, A2, C3, D3], [D3, C3, A2, F2 + 1], [G2, Bb4 - 24, D3, Bb4 - 24], [A2, G2, E2, C3 + 1 - 12],
        [D2, F2, A2, C3], [G2, F3, D3, Bb4 - 24], [A2, E2, A2, C3 + 1], [D3, A2, D2, A2]]
DM6, GM6, A7, E7, F6, D7 = [62, 65, 69, 71], [62, 67, 70, 76], [61, 64, 67, 70], [62, 64, 68, 74], [60, 65, 69, 74], [60, 66, 69, 72]
CHORDS = [DM6, GM6, A7, DM6, DM6, GM6, (E7, A7), DM6, F6, D7, GM6, A7, DM6, GM6, A7, DM6]
TUNE = {
    0: [(0, .5, A4), (.5, .5, D5), (1, .5, F5), (1.5, 1.0, E5), (2.5, .5, F5), (3, .5, E5), (3.5, .5, D5)],
    1: [(0, 1.2, Bb4), (1.5, .5, D5), (2, .5, G5), (2.5, 1.4, F5)],
    2: [(0, .5, E5), (.5, .5, G5), (1, .5, Bb5), (1.5, 1.0, A5), (2.5, .5, G5), (3, .5, E5), (3.5, .5, Cs5)],
    3: [(0, 1.8, D5), (2.5, .5, A4), (3, .5, C5), (3.5, .5, Cs5)],
    6: [(0, .5, Gs5), (.5, .5, B5), (1, .5, Gs5), (1.5, .5, E5), (2, .5, G5), (2.5, .5, E5), (3, .5, Cs5), (3.5, .5, A4)],
    7: [(0, 1.4, D5), (1.5, .3, D5), (2.5, .4, D5)],
    8: [(0, 1.4, C5), (1.5, .5, D5), (2, .5, F5), (2.5, 1.4, A5)],
    9: [(0, .5, Fs5), (.5, .5, A5), (1, .5, C6), (1.5, 1.4, B5), (3, .9, A5)],
    10: [(0, 1.4, Bb5), (1.5, .5, A5), (2, .5, G5), (2.5, .5, D5), (3, .9, Bb4)],
    11: [(0, .5, A4), (.5, .5, Cs5), (1, .5, E5), (1.5, .5, G5), (2, 1.8, A5)],
    15: [(0, .9, D5), (1, .5, A4), (1.5, .5, F5), (2, .5, E5), (2.5, 1.2, D5)],
}
TUNE[4], TUNE[5], TUNE[12], TUNE[13], TUNE[14] = TUNE[0], TUNE[1], TUNE[0], TUNE[1], TUNE[2]


def music():
    loop = Loop(BARS * 4 * BEAT)
    for bar in range(BARS):
        start = bar * 4
        for k, note in enumerate(WALK[bar]):
            loop.add(swing(start + k), bass(note, BEAT * 0.92), 0.85)
        chords = CHORDS[bar] if isinstance(CHORDS[bar], tuple) else (CHORDS[bar], CHORDS[bar])
        for beat, chord, length in ((0.0, chords[0], 0.10), (1.5, chords[0], 0.24), (3.5 if bar % 2 else 2.5, chords[1], 0.12)):
            loop.add(swing(start + beat), organ(chord, length), 0.075)
        for beat, length, note in TUNE[bar]:
            loop.add(swing(start + beat), reed(note, length * BEAT * 0.94), 0.30)
            if bar in (4, 5, 6, 8, 9, 10, 11):  # a second one joins in, a little lower
                loop.add(swing(start + beat) + 0.012, reed(note - (4 if note in (E5, A5, B5, Fs5, Cs5) else 3), length * BEAT * 0.90, True), 0.13)
        for beat, loud in ((0, 0.9), (1, 1.0), (1.5, 0.6), (2, 0.9), (3, 1.0), (3.5, 0.6)):
            loop.add(swing(start + beat), ride(loud * rng.uniform(0.85, 1.0)), 0.13)
        for beat in (1, 3):
            loop.add(swing(start + beat), hat(), 0.22)
            loop.add(swing(start + beat), brush(), 0.17)
        for beat in (0, 2):
            loop.add(swing(start + beat), kick(), 0.40)
        for beat in rng.choice([0.5, 1.5, 2.5, 3.5], 2, replace=False):
            loop.add(swing(start + beat), drip(rng.choice([62, 65, 69, 74])), 0.13)
        if bar % 8 == 7:
            for k in range(6):
                loop.add(swing(start + 2 + k / 3), brush(0.14), 0.10 + 0.03 * k)
                loop.add(swing(start + 2 + k / 3), drip(74 - 2 * k), 0.16)
    # The room answers a little.
    dry = loop.sound.copy()
    for late, loud in ((0.031, 0.20), (0.067, 0.14), (0.113, 0.10), (0.171, 0.06)):
        loop.sound += loud * np.roll(dry, int(late * RATE))
    return loop.sound


# ------------------------------------------------------------------ the guests

def syllable(pitch, length, mouth, rough=0.0):
    """One sound of a voice: a buzz, and what the mouth does to it."""
    t = times(length)
    f = pitch * (1.0 + 0.10 * np.sin(np.pi * t / length + mouth))
    phase = np.cumsum(f) / RATE
    buzz = 2.0 * (phase % 1.0) - 1.0
    opening = np.interp(t / length, [0, 0.4, 1], [mouth % 1.0, 0.9, 0.3])
    first, second = 300 + 520 * opening, 900 + 1300 * ((mouth * 7.3) % 1.0)
    low = band(buzz, 180, 420 + 500 * (mouth % 1.0))
    high = band(buzz, second * 0.8, second * 1.25)
    sound = low + 0.6 * high
    if rough:
        sound = sound * (1.0 - rough + rough * np.sin(TAU * 47 * t))
    return sound * np.sin(np.pi * np.clip(t / length, 0, 1)) ** 0.7 + 0.0 * first


def crowd():
    loop = Loop(9.0)
    for voice in range(17):
        pitch = rng.uniform(75, 230)
        at = rng.uniform(0, 9)
        end = at + 9.0 - rng.uniform(0.5, 2.5)
        while at < end:
            for _ in range(rng.integers(3, 12)):
                long_ = rng.uniform(0.09, 0.24)
                loop.add(at, syllable(pitch * rng.uniform(0.88, 1.16), long_, rng.uniform(0, 5), 0.5 * (voice % 3 == 0)), rng.uniform(0.35, 1.0))
                at += long_ * rng.uniform(0.75, 1.1)
            at += rng.uniform(0.25, 1.6)
    loop.sound = band(loop.sound, 110, 1500)
    loop.sound /= np.abs(loop.sound).max()
    for _ in range(5):
        loop.add(rng.uniform(0, 9), clink(rng.uniform(0.9, 1.3)), rng.uniform(0.06, 0.16))
    return loop.sound


def clink(high=1.0):
    t = times(0.7)
    return sum(loud * np.sin(TAU * f * high * t) * np.exp(-t * fade) for f, loud, fade in ((2310, 1.0, 7), (3790, 0.7, 10), (5230, 0.5, 14), (7110, 0.3, 20)))


def voice(k):
    """Short sounds that a voice is made of. The game plays them in many pitches."""
    sound = syllable([170, 190, 150][k], [0.13, 0.11, 0.15][k], [0.3, 2.7, 4.4][k], 0.25)
    t = times(len(sound) / RATE + 0.0001)[:len(sound)]
    return sound * (0.75 + 0.25 * np.sin(TAU * 73 * t))


def step():
    t = times(0.16)
    return np.sin(TAU * np.cumsum(62 + 60 * np.exp(-t * 60)) / RATE) * np.exp(-t * 34) + 0.30 * band(noise(0.16), 900, 3800) * np.exp(-t * 75) + 0.10 * np.sin(TAU * 410 * t) * np.exp(-t * 50)


def pour():
    t = times(1.7)
    rise = np.clip(t / 1.5, 0, 1)
    sound = np.zeros(len(t))
    for k in range(90):  # bubbles, higher and higher as the glass fills up
        at = rng.uniform(0.05, 1.5)
        s = times(0.06)
        f = (420 + 900 * at / 1.5) * rng.uniform(0.8, 1.25)
        blob = np.sin(TAU * np.cumsum(f * (1 + 2.5 * s)) / RATE) * np.exp(-s * 60)
        i = int(at * RATE)
        sound[i:i + len(blob)] += blob[:len(sound) - i] * rng.uniform(0.3, 1.0)
    return sound * 0.5 + 0.35 * band(noise(1.7)[:len(t)], 900, 4200) * np.sin(np.pi * np.clip(t / 1.6, 0, 1)) ** 0.6 * (0.6 + 0.4 * rise)


def sip():
    t = times(0.75)
    sound = np.zeros(len(t))
    for k in range(12):
        s = slice(k * len(t) // 12, (k + 1) * len(t) // 12)
        piece = band(noise(0.75)[:len(t)], 900 + 170 * k, 1700 + 260 * k)
        sound[s] = piece[s]
    gulp = np.sin(TAU * np.cumsum(190 - 90 * np.clip((t - 0.52) / 0.12, 0, 1)) / RATE) * np.exp(-((t - 0.60) / 0.05) ** 2)
    return sound * np.clip(t / 0.06, 0, 1) * np.clip((0.50 - t) / 0.05, 0, 1) * (0.7 + 0.3 * np.sin(TAU * 31 * t)) + 1.6 * gulp


def beep():
    t = times(0.34)
    first = np.sin(TAU * 880 * t) * (t < 0.12) * np.clip(t / 0.01, 0, 1) * np.clip((0.12 - t) / 0.02, 0, 1)
    second = np.sin(TAU * 1320 * t + 2 * np.sin(TAU * 22 * t)) * (t > 0.14) * np.clip((t - 0.14) / 0.01, 0, 1) * np.clip((0.33 - t) / 0.05, 0, 1)
    return first + second


if __name__ == "__main__":
    save("bar_music", music(), 0.85)
    save("bar_crowd", crowd(), 0.70)
    for k in range(3):
        save(f"voice_{k + 1}", voice(k), 0.75)
    save("step", step(), 0.8)
    save("pour", pour(), 0.7)
    save("sip", sip(), 0.7)
    save("glass", clink()[:int(0.6 * RATE)], 0.6)
    save("beep", beep(), 0.5)
