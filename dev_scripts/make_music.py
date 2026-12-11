# -*- coding: utf-8 -*-
"""Музичні петлі: місто, ліс, бос (WAV, 22050 Гц, моно). Власний синтез, без чужих ліцензій.

Хвости нот, що виходять за кінець петлі, переносяться на її початок — шва не чути.
Запуск: python make_music.py <тека assets/audio>
"""
import os
import sys
import wave

import numpy as np

RATE = 22050
OUT = sys.argv[1]
RNG = np.random.default_rng(11)


def hz(midi):
    return 440.0 * 2.0 ** ((midi - 69) / 12.0)


def clock(duration):
    return np.arange(int(RATE * duration)) / RATE


def shape(duration, attack, release):
    time = clock(duration)
    return np.clip(time / attack, 0, 1) * np.clip((duration - time) / release, 0, 1)


def pluck(midi, duration):
    """Лютня: кілька гармонік, вищі гаснуть швидше."""
    time = clock(duration)
    f = hz(midi)
    out = sum(np.sin(2 * np.pi * f * k * time) / k ** 1.4 * np.exp(-time * (2.2 + 1.8 * k)) for k in range(1, 7))
    return out * shape(duration, 0.004, 0.05)


def pad(midi, duration):
    """Тягучий фон: дві трохи розстроєні хвилі."""
    time = clock(duration)
    f = hz(midi)
    out = sum(np.sin(2 * np.pi * f * d * time) + 0.3 * np.sin(4 * np.pi * f * d * time) for d in (0.997, 1.003))
    return out * 0.4 * shape(duration, duration * 0.3, duration * 0.35)


def flute(midi, duration):
    time = clock(duration)
    f = hz(midi)
    phase = 2 * np.pi * f * time + 0.9 * np.sin(2 * np.pi * 5.0 * time) * np.clip(time / 0.5, 0, 1)
    tone = np.sin(phase) + 0.18 * np.sin(2 * phase) + 0.06 * np.sin(3 * phase)
    return tone * shape(duration, 0.12, min(0.35, duration * 0.5))


def brass(midi, duration):
    time = clock(duration)
    f = hz(midi)
    out = sum(np.sin(2 * np.pi * f * k * time) / k for k in range(1, 9))
    return out * shape(duration, 0.03, 0.08)


def drum(f_start, f_end, duration):
    time = clock(duration)
    freq = f_end + (f_start - f_end) * np.exp(-time * 28)
    return np.sin(2 * np.pi * np.cumsum(freq) / RATE) * np.exp(-time * 11)


def hiss(duration, decay, smooth):
    x = RNG.uniform(-1, 1, int(RATE * duration))
    soft = np.convolve(x, np.ones(smooth) / smooth, mode='same')
    return (x - soft if smooth < 4 else soft) * np.exp(-clock(duration) * decay)


class Track:
    def __init__(self, bpm, bars):
        self.beat = 60.0 / bpm
        self.data = np.zeros(int(round(RATE * self.beat * 4 * bars)))

    def add(self, sample, beats, gain):
        start = int(RATE * self.beat * beats)
        index = (start + np.arange(sample.size)) % self.data.size
        np.add.at(self.data, index, sample * gain)

    def save(self, name, level):
        x = self.data / np.max(np.abs(self.data)) * level
        with wave.open(os.path.join(OUT, name), 'w') as f:
            f.setnchannels(1)
            f.setsampwidth(2)
            f.setframerate(RATE)
            f.writeframes(np.int16(x * 32767).tobytes())
        print('%-18s %5.1f с, rms %.3f' % (name, x.size / RATE, np.sqrt(np.mean(x ** 2))))


def town():
    """Прихисток: теплий мажор, лютня перебором і наспівна сопілка."""
    s = Track(92, 12)
    chords = [[48, 55, 64], [43, 55, 62], [45, 57, 64], [41, 53, 65]] * 3
    melody = [[(76, 2), (79, 1), (76, 1)], [(74, 3), (71, 1)], [(72, 2), (76, 2)], [(77, 2), (74, 2)],
              [(79, 2), (84, 1), (79, 1)], [(79, 1), (77, 1), (74, 2)], [(76, 3), (72, 1)], [(69, 2), (72, 2)]]
    for bar, chord in enumerate(chords):
        at = bar * 4
        s.add(pluck(chord[0], s.beat * 4), at, 0.55)
        for step, i in enumerate([0, 1, 2, 1, 0, 2, 1, 2]):
            s.add(pluck(chord[i] + 12, s.beat * 1.6), at + step * 0.5, 0.2)
        for n in chord:
            s.add(pad(n + 12, s.beat * 4.4), at, 0.07)
        if bar >= 4:
            offset = 0
            for midi, length in melody[bar - 4]:
                s.add(flute(midi, s.beat * length * 0.96), at + offset, 0.17)
                offset += length
    s.save('music_town.wav', 0.7)


def forest():
    """Ліс і дикі землі: повільний простір, вітер, птахи, рідкі ноти сопілки."""
    s = Track(70, 12)
    chords = [[50, 57, 62, 65], [46, 53, 58, 62], [48, 55, 60, 64], [45, 52, 57, 60]] * 3
    for bar, chord in enumerate(chords):
        at = bar * 4
        for n in chord:
            s.add(pad(n, s.beat * 5.0), at, 0.16)
        for step, i in enumerate([0, 2, 3]):
            s.add(pluck(chord[i] + 12, s.beat * 2.5), at + step * 1.5, 0.2)
        wind = hiss(s.beat * 4.5, 0.0, 40)
        s.add(wind * shape(s.beat * 4.5, s.beat * 2, s.beat * 2), at, 0.35)
    for bar, notes in {2: [(74, 1.5), (77, 2.5)], 3: [(72, 3)], 6: [(69, 1.5), (74, 1.5), (72, 1)],
                       7: [(69, 3.5)], 10: [(77, 2), (74, 2)], 11: [(72, 1), (69, 3)]}.items():
        offset = 0.0
        for midi, length in notes:
            s.add(flute(midi, s.beat * length), bar * 4 + offset, 0.2)
            offset += length
    for at in [1.5, 9.25, 14.0, 22.5, 27.75, 35.5, 41.25]:
        base = 2600 + RNG.uniform(-400, 500)
        for k in range(int(RNG.integers(2, 5))):
            time = clock(0.09)
            chirp = np.sin(2 * np.pi * (base * time + 5200 * time ** 2)) * shape(0.09, 0.01, 0.04)
            s.add(chirp, at + k * 0.18, 0.045)
    s.save('music_forest.wav', 0.65)


def boss():
    """Бій з босом: швидкі барабани, бас вісімками, мідні вигуки в мінорі."""
    s = Track(140, 16)
    roots = [38, 38, 34, 33] * 4
    for bar, root in enumerate(roots):
        at = bar * 4
        for step in range(8):
            s.add(brass(root + (12 if step in (3, 6) else 0), s.beat * 0.45), at + step * 0.5, 0.2)
        for b in (0, 1.5, 2, 3.5):
            s.add(drum(150, 48, 0.32), at + b, 0.85)
        for b in (1, 3):
            s.add(hiss(0.18, 24, 2), at + b, 0.3)
            s.add(drum(260, 150, 0.14), at + b, 0.3)
        for step in range(8):
            s.add(hiss(0.05, 90, 2), at + step * 0.5 + 0.25, 0.1)
        for n in (root + 24, root + 31):
            s.add(pad(n, s.beat * 4.2), at, 0.1)
        if bar % 4 == 3:
            for step in range(4):
                s.add(drum(190, 80, 0.2), at + 2 + step * 0.5, 0.55)
    motif = [(62, 0, 1.5), (65, 1.5, 0.5), (69, 2, 2), (68, 4, 1.5), (65, 5.5, 0.5), (62, 6, 2),
             (65, 8, 1.5), (70, 9.5, 0.5), (69, 10, 2), (68, 12, 1), (69, 13, 3)]
    for start in (16, 48):
        for midi, at, length in motif:
            s.add(brass(midi, s.beat * length * 0.95), start + at, 0.17)
            s.add(brass(midi - 12, s.beat * length * 0.95), start + at, 0.12)
    s.save('music_boss.wav', 0.8)


town()
forest()
boss()
