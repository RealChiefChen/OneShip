"""Builds the sounds of the ion storms, the titans, the kraken, the drone nests and the lock of the doors.

    python3 tools/build_sounds.py          (needs Python 3 with numpy)

Overwrites thunder.wav, cannon.wav, roar.wav, song.wav, nest.wav and lock.wav in assets/sounds, so make
changes to them here. Godot picks up the result the next time its window gets focus.
The other sounds are not made by this.
"""
import wave
from pathlib import Path

import numpy as np

FOLDER = Path(__file__).resolve().parent.parent / "assets/sounds"
RATE = 32000


def seconds(length):
    return np.arange(int(length * RATE)) / RATE


def noise(count, seed):
    return np.random.default_rng(seed).uniform(-1.0, 1.0, count)


def band(sound, low, high):
    """Keeps what is between two pitches, with soft edges."""
    pitch = np.fft.rfftfreq(len(sound), 1 / RATE)
    keep = 1 / (1 + (low / np.maximum(pitch, 1e-3)) ** 4) / (1 + (pitch / high) ** 4)
    return np.fft.irfft(np.fft.rfft(sound) * keep, len(sound))


def wander(count, per_second, seed):
    """A smooth line that wanders between 0 and 1."""
    points = np.random.default_rng(seed).uniform(0.0, 1.0, int(count / RATE * per_second) + 3)
    return np.interp(np.arange(count) / RATE * per_second, np.arange(len(points)), points)


def hum(pitch, overtones):
    """A voice whose pitch changes. `overtones` is how loud each multiple of it is."""
    turn = 2 * np.pi * np.cumsum(pitch) / RATE
    return sum(loud * np.sin(turn * (k + 1)) for k, loud in enumerate(overtones))


def echo(sound, length, seed, share):
    """The sound of something huge: what comes back from everywhere, fading away."""
    tail = seconds(length)
    room = noise(len(tail), seed) * np.exp(-tail * 5.0 / length)
    size = len(sound) + len(room)
    wet = np.fft.irfft(np.fft.rfft(sound, size) * np.fft.rfft(room, size), size)
    dry = np.pad(sound, (0, size - len(sound)))
    return dry / np.max(np.abs(dry)) * (1 - share) + wet / np.max(np.abs(wet)) * share


def write(name, sound, loudness=0.9, loops=False):
    """`loops` is for a sound that ends exactly where it begins."""
    fade = int(0.02 * RATE)
    sound = sound - np.mean(sound)
    if loops:
        return save(name, np.tanh(sound / np.max(np.abs(sound)) * 1.1) * loudness)
    heard = np.nonzero(np.abs(sound) > np.max(np.abs(sound)) * 0.004)[0]
    sound = sound[:heard[-1] + fade]  # nobody can hear the rest of the echo
    sound[:32] *= np.linspace(0, 1, 32)
    sound[-fade:] *= np.linspace(1, 0, fade)
    sound = np.tanh(sound / np.max(np.abs(sound)) * 1.3)
    save(name, sound / np.max(np.abs(sound)) * loudness)


def save(name, sound):
    with wave.open(str(FOLDER / f"{name}.wav"), "wb") as file:
        file.setnchannels(1)
        file.setsampwidth(2)
        file.setframerate(RATE)
        file.writeframes((sound * 32767).astype("<i2").tobytes())
    print(f"{name}.wav: {len(sound) / RATE:.1f} s")


def thunder():
    """Lightning in an ion storm: it crackles, then rolls away through the clouds."""
    t = seconds(2.8)
    crackle = band(noise(len(t), 1), 1800, 9000) * np.exp(-t * 6.0)
    crackle *= (np.random.default_rng(2).uniform(0, 1, len(t)) > 0.93) * 2.5 + 0.12
    zap = band(noise(len(t), 3), 300, 2400) * np.exp(-t * 11.0)
    rumble = band(noise(len(t), 4), 25, 130) * (0.25 + wander(len(t), 9, 5)) * np.minimum(t * 9, 1) * np.exp(-t * 1.25)
    return crackle * 0.5 + zap * 0.6 + rumble / np.max(np.abs(rumble)) * 0.85


def cannon():
    """One of a titan's guns."""
    t = seconds(1.3)
    thump = np.sin(2 * np.pi * np.cumsum(36 + 190 * np.exp(-t * 26)) / RATE) * np.exp(-t * 5.5)
    blast = band(noise(len(t), 6), 120, 3200) * np.exp(-t * 17.0)
    ring = sum(np.sin(2 * np.pi * pitch * t) * np.exp(-t * fade) for pitch, fade in ((212, 9), (341, 11), (547, 14))) * 0.12
    return echo(thump + blast * 0.8 + ring, 0.9, 7, 0.22)


def roar():
    """The kraken is angry."""
    t = seconds(2.7)
    way = t / t[-1]
    pitch = 44 + 34 * np.sin(np.pi * way ** 0.7) + 5 * wander(len(t), 14, 8)
    throat = hum(pitch, [1.0, 0.9, 0.85, 0.7, 0.62, 0.5, 0.45, 0.4, 0.3, 0.28, 0.2, 0.18, 0.14, 0.12, 0.1])
    throat *= 0.55 + 0.45 * np.sin(2 * np.pi * np.cumsum(23 + 9 * wander(len(t), 5, 9)) / RATE)  # it growls
    breath = band(noise(len(t), 10), 250, 1900) * (0.4 + 0.6 * wander(len(t), 20, 11))
    voice = band(throat, 30, 420) + 0.8 * band(throat, 420, 1300) + breath * 0.55
    voice *= np.minimum(t * 5, 1) * np.minimum((t[-1] - t) * 1.6, 1) ** 1.3
    return echo(voice, 1.7, 12, 0.34)


def song():
    """The kraken glides past and minds its own business."""
    t = seconds(4.2)
    way = t / t[-1]
    pitch = 92 - 38 * way + 26 * np.sin(np.pi * way * 1.5) ** 2 + 1.6 * np.sin(2 * np.pi * 4.6 * t)
    voice = hum(pitch, [1.0, 0.5, 0.22, 0.2, 0.08, 0.05])
    voice += 0.25 * hum(pitch * 2.51, [1.0, 0.3]) * np.sin(np.pi * way) ** 2
    voice *= np.sin(np.pi * way) ** 0.8 * (0.8 + 0.2 * wander(len(t), 6, 13))
    return echo(voice, 2.6, 14, 0.45)


def around(length, low, high, seed):
    """Noise between two pitches that ends where it begins."""
    count = int(length * RATE)
    pitch = np.fft.rfftfreq(count, 1 / RATE)
    turn = np.random.default_rng(seed).uniform(0, 2 * np.pi, len(pitch))
    sound = np.fft.irfft(np.exp(1j * turn) * ((pitch > low) & (pitch < high)), count)
    return sound / np.max(np.abs(sound))


def nest():
    """The machines of a drone nest: a deep hum that throbs, and small motors. It has to repeat, so
    every pitch in it fits into its length a whole number of times."""
    length = 4.0
    t = seconds(length)

    def tone(pitch):
        return np.sin(2 * np.pi * round(pitch * length) / length * t)

    throb = 0.62 + 0.38 * tone(1.5)
    deep = (tone(49) + 0.7 * tone(49.5) + 0.55 * tone(98) + 0.35 * tone(147.25) + 0.2 * tone(196)) * throb
    motors = around(length, 900, 1500, 21) * (0.5 + 0.5 * tone(3.0)) * 0.16 + around(length, 2500, 3400, 22) * (0.5 + 0.5 * tone(0.75)) * 0.07
    whine = (tone(622) + tone(624)) * 0.05 * (0.5 + 0.5 * tone(0.5))
    return deep + motors + whine


def lock():
    """Several tons of door that come to rest against the frame."""
    t = seconds(1.1)
    thud = np.sin(2 * np.pi * np.cumsum(41 + 58 * np.exp(-t * 26)) / RATE) * np.exp(-t * 7.5)
    metal = sum(loud * np.sin(2 * np.pi * pitch * t + pitch) * np.exp(-t * fade) for pitch, loud, fade in ((187, 0.50, 9), (263, 0.40, 11), (411, 0.30, 14), (655, 0.22, 19), (1013, 0.14, 26), (1670, 0.08, 34)))
    rng = np.random.default_rng(31)
    hit = band(rng.uniform(-1, 1, len(t)), 300, 3200) * np.exp(-t * 46)
    air = band(rng.uniform(-1, 1, len(t)), 1800, 6000) * np.exp(-t * 6.0) * np.clip(t / 0.10, 0, 1) * 0.10
    return echo(thud * 1.3 + metal * 0.55 + hit * 0.8 + air, 0.9, 32, 0.30)


if __name__ == "__main__":
    write("lock", lock())
    write("nest", nest(), 0.8, loops=True)
    write("thunder", thunder())
    write("cannon", cannon())
    write("roar", roar(), 0.95)
    write("song", song(), 0.8)
