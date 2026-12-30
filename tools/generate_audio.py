#!/usr/bin/env python3
"""Генератор оригинальных звуков «Пивной деревни» (этап 8).

Все звуки и музыка синтезируются здесь с нуля: никаких внешних сэмплов,
библиотек музыки или чужих ассетов. Инструмент использует только numpy из
пакета разработки и пишет WAV 16 бит / 44,1 кГц моно в assets/audio/.

Запуск (из корня проекта):
    python tools/generate_audio.py
"""
from __future__ import annotations

import math
import os
import random
import wave

import numpy as np

SR = 44100
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT_DIR = os.path.join(ROOT, "assets", "audio")

NOTE_SEMITONES = {
    "C": 0, "C#": 1, "D": 2, "D#": 3, "E": 4, "F": 5, "F#": 6,
    "G": 7, "G#": 8, "A": 9, "A#": 10, "B": 11,
}


def note_freq(name: str) -> float:
    """'A4' -> 440.0; 'D2' -> 73.42."""
    pitch = name[:-1]
    octave = int(name[-1])
    midi = 12 * (octave + 1) + NOTE_SEMITONES[pitch]
    return 440.0 * (2.0 ** ((midi - 69) / 12.0))


def write_wav(name: str, samples: np.ndarray, peak: float = 0.9) -> None:
    os.makedirs(OUT_DIR, exist_ok=True)
    data = np.asarray(samples, dtype=np.float64)
    top = float(np.max(np.abs(data))) if data.size else 0.0
    if top > 0.0:
        data = data * (peak / top)
    data = np.clip(data, -1.0, 1.0)
    pcm = (data * 32767.0).astype("<i2")
    path = os.path.join(OUT_DIR, name)
    with wave.open(path, "wb") as wav:
        wav.setnchannels(1)
        wav.setsampwidth(2)
        wav.setframerate(SR)
        wav.writeframes(pcm.tobytes())
    print("  %-24s %6.2f с" % (name, len(data) / SR))


def t_axis(seconds: float) -> np.ndarray:
    return np.arange(int(SR * seconds)) / SR


def rng_noise(count: int, seed: int) -> np.ndarray:
    return np.random.default_rng(seed).standard_normal(count)


def lowpass(signal: np.ndarray, cutoff: float, slope: float = 4.0) -> np.ndarray:
    spectrum = np.fft.rfft(signal)
    freqs = np.fft.rfftfreq(len(signal), 1.0 / SR)
    gain = 1.0 / (1.0 + (freqs / max(cutoff, 1.0)) ** slope)
    return np.fft.irfft(spectrum * gain, n=len(signal))


def bandpass(signal: np.ndarray, low: float, high: float) -> np.ndarray:
    spectrum = np.fft.rfft(signal)
    freqs = np.fft.rfftfreq(len(signal), 1.0 / SR)
    gain = (1.0 / (1.0 + (low / np.maximum(freqs, 1.0)) ** 4.0)) / (
        1.0 + (freqs / max(high, 1.0)) ** 4.0
    )
    return np.fft.irfft(spectrum * gain, n=len(signal))


def envelope_ad(t: np.ndarray, attack: float, decay: float) -> np.ndarray:
    attack_env = np.clip(t / max(attack, 1e-5), 0.0, 1.0)
    return attack_env * np.exp(-np.maximum(t - attack, 0.0) * decay)


def pad(signal: np.ndarray, seconds: float) -> np.ndarray:
    n = int(SR * seconds)
    if len(signal) >= n:
        return signal[:n]
    return np.concatenate([signal, np.zeros(n - len(signal))])


# ---------------------------------------------------------------------------
# Лютня: щипковый синтез (аддитивные гармоники с быстрым затуханием)
# ---------------------------------------------------------------------------

def pluck(freq: float, seconds: float, amp: float = 0.5, bright: float = 1.0,
          seed: int = 1) -> np.ndarray:
    n = int(SR * seconds)
    t = np.arange(n) / SR
    # Лёгкое понижение тона в момент щипка — «дёрганье» струны.
    pitch_drop = 1.0 + 0.004 * np.exp(-t * 28.0)
    base_phase = 2.0 * np.pi * np.cumsum(freq * pitch_drop) / SR
    signal = np.zeros(n)
    for harmonic in range(1, 13):
        harmonic_freq = freq * harmonic
        if harmonic_freq > SR * 0.45:
            break
        inharmonic = 1.0 + 0.00012 * harmonic * harmonic
        decay = 2.1 + harmonic * 1.15 * bright
        amplitude = 1.0 / (harmonic ** 1.18)
        signal += amplitude * np.sin(base_phase * harmonic * inharmonic) * np.exp(-t * decay)
    # Щипок: короткий шумовой всплеск высоких частот.
    attack_noise = rng_noise(n, seed + int(freq * 100)) * np.exp(-t * 110.0)
    signal += attack_noise * 0.14 * bright
    # Мягкий спад в конце, чтобы петля/соседние ноты не щёлкали.
    release = min(n, int(0.04 * SR))
    if release > 0:
        signal[-release:] *= np.linspace(1.0, 0.0, release)
    return signal * amp


def add_note(track: np.ndarray, beat_seconds: float, start_beat: float, duration_beats: float,
             name: str, amp: float, bright: float = 1.0, seed: int = 1) -> None:
    start = int(round(start_beat * beat_seconds * SR))
    if start >= len(track):
        return
    length = int(duration_beats * beat_seconds * SR)
    signal = pluck(note_freq(name), length / SR + 0.4, amp, bright, seed)
    end = min(len(track), start + len(signal))
    track[start:end] += signal[: end - start]


def reverb(signal: np.ndarray, amount: float = 0.22) -> np.ndarray:
    out = signal.copy()
    for delay, gain in ((0.071, 0.20), (0.137, 0.14), (0.211, 0.09), (0.317, 0.06)):
        shift = int(delay * SR)
        if shift < len(signal):
            out[shift:] += signal[:-shift] * gain * amount / 0.2
    return out


CHORDS = {
    # bass, аккорд снизу вверх (для перебора), верхний тон для мягкого бурдона
    "Dm": ("D2", ["D3", "F3", "A3", "D4", "F4", "A4"]),
    "C": ("C3", ["C3", "E3", "G3", "C4", "E4", "G4"]),
    "G": ("G2", ["G2", "B2", "D3", "G3", "B3", "D4"]),
    "Am": ("A2", ["A2", "C3", "E3", "A3", "C4", "E4"]),
    "F": ("F2", ["F2", "A2", "C3", "F3", "A3", "C4"]),
    "Em": ("E2", ["E2", "G2", "B2", "E3", "G3", "B3"]),
}

VILLAGE_MELODY = [
    # 16 тактов по 4 доли: (имя ноты, начало в такте, длительность)
    ("A4", 0.0, 1.8), ("D5", 1.8, 0.9), ("C5", 2.8, 1.1),
    ("A4", 0.0, 1.8), ("F4", 1.9, 0.9), ("G4", 2.9, 1.0),
    ("G4", 0.0, 1.8), ("E4", 1.9, 0.9), ("G4", 2.9, 1.0),
    ("B4", 0.0, 1.8), ("D5", 1.8, 0.9), ("B4", 2.9, 1.0),
    ("A4", 0.0, 1.8), ("F4", 1.8, 0.9), ("A4", 2.9, 0.9),
    ("A4", 0.0, 1.8), ("C5", 1.8, 0.9), ("A4", 2.9, 0.9),
    ("G4", 0.0, 1.8), ("E4", 1.8, 0.9), ("G4", 2.9, 0.9),
    ("F4", 0.0, 1.8), ("E4", 1.8, 0.9), ("D4", 2.9, 0.9),
    ("A4", 0.0, 1.8), ("C5", 1.8, 0.9), ("A4", 2.9, 0.9),
    ("G4", 0.0, 1.8), ("E4", 1.8, 0.9), ("C5", 2.9, 0.9),
    ("B4", 0.0, 1.8), ("D5", 1.8, 0.9), ("B4", 2.9, 0.9),
    ("A4", 0.0, 1.8), ("C5", 1.8, 0.9), ("A4", 2.9, 0.9),
    ("D5", 0.0, 1.8), ("C5", 1.8, 0.9), ("A4", 2.9, 0.9),
    ("G4", 0.0, 1.8), ("A4", 1.8, 0.9), ("G4", 2.9, 0.9),
    ("D5", 0.0, 1.8), ("B4", 1.8, 0.9), ("G4", 2.9, 0.9),
    ("A4", 0.0, 1.8), ("D4", 2.4, 1.4),
]

VILLAGE_CHORDS = ["Dm", "Dm", "C", "G", "Dm", "Am", "C", "Dm",
                  "F", "C", "G", "Am", "Dm", "C", "G", "Dm"]


def build_village_theme() -> None:
    tempo = 68.0
    beat = 60.0 / tempo
    bars = len(VILLAGE_CHORDS)
    total = bars * 4 * beat + 1.2
    track = np.zeros(int(SR * total))
    # Мелодия.
    for bar, (name, start, duration) in enumerate(VILLAGE_MELODY):
        add_note(track, beat, bar * 4 + start, duration, name, 0.42, 1.05, seed=bar * 13 + 3)
    # Аккомпанемент: бас и перебор восьмыми.
    pattern = [None, 1, 2, 3, 2, 1, 3, 2]
    for bar, chord_name in enumerate(VILLAGE_CHORDS):
        bass_name, tones = CHORDS[chord_name]
        add_note(track, beat, bar * 4, 2.4, bass_name, 0.5, 0.8, seed=bar * 17 + 1)
        add_note(track, beat, bar * 4 + 2, 1.8, bass_name, 0.32, 0.8, seed=bar * 17 + 2)
        for eighth in range(8):
            index = pattern[eighth]
            if index is None:
                continue
            name = tones[min(index, len(tones) - 1)]
            add_note(track, beat, bar * 4 + eighth * 0.5, 1.5, name, 0.2, 1.0,
                     seed=bar * 29 + eighth * 3 + 5)
        # Тихое открытое трезвучие в начале такта.
        add_note(track, beat, bar * 4, 3.2, tones[-2], 0.13, 0.7, seed=bar * 31 + 9)
        add_note(track, beat, bar * 4, 3.0, tones[-4], 0.11, 0.7, seed=bar * 31 + 10)
    track = reverb(track, 0.26)
    # Плавное начало и конец петли.
    fade = int(0.05 * SR)
    track[:fade] *= np.linspace(0.0, 1.0, fade)
    track[-fade:] *= np.linspace(1.0, 0.0, fade)
    write_wav("village_theme.wav", track, 0.72)


BATTLE_CHORDS = ["Dm", "Dm", "C", "Dm", "F", "C", "G", "Dm", "F", "C", "G", "Dm"]


def build_battle_theme() -> None:
    tempo = 108.0
    beat = 60.0 / tempo
    bars = len(BATTLE_CHORDS)
    total = bars * 4 * beat + 0.8
    track = np.zeros(int(SR * total))
    drums = np.zeros(int(SR * total))
    pattern = [None, 1, 3, 2, 4, 3, 2, 3]
    for bar, chord_name in enumerate(BATTLE_CHORDS):
        bass_name, tones = CHORDS[chord_name]
        add_note(track, beat, bar * 4, 1.6, bass_name, 0.56, 1.0, seed=bar * 11 + 1)
        add_note(track, beat, bar * 4 + 2.5, 0.9, bass_name, 0.36, 1.0, seed=bar * 11 + 2)
        for eighth in range(8):
            index = pattern[eighth]
            if index is None:
                continue
            name = tones[min(index, len(tones) - 1)]
            add_note(track, beat, bar * 4 + eighth * 0.5, 0.9, name, 0.26, 1.25,
                     seed=bar * 23 + eighth * 5 + 7)
        # Короткая верхняя попевка.
        top = tones[4]
        add_note(track, beat, bar * 4 + 1.0, 1.1, top, 0.25, 1.2, seed=bar * 37 + 3)
        add_note(track, beat, bar * 4 + 2.0, 1.1, tones[5], 0.22, 1.2, seed=bar * 37 + 4)
        add_note(track, beat, bar * 4 + 3.45, 0.5, tones[3], 0.18, 1.1, seed=bar * 37 + 5)
        # Мягкая перкуссия: низкий барабан на 1 и 3, деревянный щелчок на 2 и 4.
        for b in range(4):
            start = int((bar * 4 + b) * beat * SR)
            if b in (0, 2):
                t = t_axis(0.24)
                thump = np.sin(2 * np.pi * (72.0 - 28.0 * t) * t) * np.exp(-t * 20.0)
                thump += lowpass(rng_noise(len(t), bar * 7 + b), 220.0) * np.exp(-t * 35.0) * 0.5
                end = min(len(drums), start + len(thump))
                drums[start:end] += thump[: end - start] * 0.42
            else:
                t = t_axis(0.09)
                click = np.sin(2 * np.pi * 920.0 * t) * np.exp(-t * 55.0)
                click += rng_noise(len(t), bar * 7 + b + 5) * np.exp(-t * 120.0) * 0.35
                end = min(len(drums), start + len(click))
                drums[start:end] += click[: end - start] * 0.16
    track = reverb(track, 0.2)
    track[: len(drums)] += drums[: len(track)]
    fade = int(0.04 * SR)
    track[:fade] *= np.linspace(0.0, 1.0, fade)
    track[-fade:] *= np.linspace(1.0, 0.0, fade)
    write_wav("battle_theme.wav", track, 0.78)


# ---------------------------------------------------------------------------
# Звуковые эффекты
# ---------------------------------------------------------------------------

def make_click() -> np.ndarray:
    t = t_axis(0.075)
    body = np.sin(2 * np.pi * 980.0 * t) * np.exp(-t * 85.0)
    body += np.sin(2 * np.pi * 1620.0 * t) * np.exp(-t * 110.0) * 0.5
    body += bandpass(rng_noise(len(t), 11), 1800.0, 6000.0) * np.exp(-t * 170.0) * 0.35
    return body


def make_deploy() -> np.ndarray:
    t = t_axis(0.32)
    env = np.sin(np.clip(t / 0.32, 0.0, 1.0) * np.pi) ** 1.3
    whoosh = bandpass(rng_noise(len(t), 21), 240.0, 2400.0) * env
    thump = np.sin(2 * np.pi * 92.0 * t) * np.exp(-t * 26.0) * 0.4
    return whoosh + thump


def make_cannon_fire() -> np.ndarray:
    t = t_axis(0.72)
    sweep_phase = 2 * np.pi * np.cumsum(128.0 * np.exp(-t * 3.0) + 46.0) / SR
    boom = np.sin(sweep_phase) * np.exp(-t * 8.0)
    rumble = lowpass(rng_noise(len(t), 31), 520.0) * np.exp(-t * 11.0) * 1.3
    crack = bandpass(rng_noise(len(t), 32), 1400.0, 7000.0) * np.exp(-t * 85.0) * 0.55
    return boom * 0.9 + rumble + crack


def make_crane_stream() -> np.ndarray:
    # 2 секунды шипения струи; края сшиваются кроссфейдом для бесшовного цикла.
    seconds = 2.0
    n = int(SR * seconds)
    t = np.arange(n) / SR
    noise = bandpass(rng_noise(n, 41), 500.0, 4200.0)
    modulation = 0.82 + 0.16 * np.sin(2 * np.pi * 5.0 * t) + 0.06 * np.sin(2 * np.pi * 11.0 * t + 0.7)
    stream = noise * modulation
    # Пузырьки — короткие восходящие «бульки».
    rng = random.Random(42)
    for _ in range(26):
        start = rng.randrange(0, n - int(0.09 * SR))
        length = int(rng.uniform(0.025, 0.07) * SR)
        tt = np.arange(length) / SR
        f0 = rng.uniform(380.0, 900.0)
        bubble_env = np.clip(np.sin(np.pi * tt / tt[-1]), 0.0, 1.0) ** 1.4
        bubble = np.sin(2 * np.pi * np.cumsum(f0 * (1.0 + 2.2 * tt)) / SR) * bubble_env
        stream[start:start + length] += bubble * 0.34
    # Бесшовная петля: конец подмешиваем в начало.
    cross = int(0.18 * SR)
    body = stream.copy()
    body[:cross] = stream[:cross] * np.linspace(0.0, 1.0, cross) + stream[n - cross:] * np.linspace(1.0, 0.0, cross)
    body = body[: n - cross]
    return body


def make_hit_melee() -> np.ndarray:
    t = t_axis(0.22)
    thud = np.sin(2 * np.pi * (118.0 - 46.0 * t) * t) * np.exp(-t * 24.0)
    slap = bandpass(rng_noise(len(t), 51), 300.0, 3200.0) * np.exp(-t * 42.0) * 0.8
    return thud + slap


def make_hit_ranged() -> np.ndarray:
    t = t_axis(0.14)
    pop = np.sin(2 * np.pi * (430.0 - 900.0 * t) * t) * np.exp(-t * 42.0)
    pop += bandpass(rng_noise(len(t), 52), 1500.0, 6000.0) * np.exp(-t * 80.0) * 0.5
    return pop


def make_building_destroyed() -> np.ndarray:
    t = t_axis(1.15)
    boom = np.sin(2 * np.pi * (72.0 - 34.0 * t) * t) * np.exp(-t * 6.0)
    rumble = lowpass(rng_noise(len(t), 61), 620.0) * np.exp(-t * 5.2) * 1.6
    crumble = bandpass(rng_noise(len(t), 62), 500.0, 3800.0) * np.exp(-t * 8.0) * 0.55
    rng = random.Random(63)
    for _ in range(16):
        start = int(rng.uniform(0.05, 0.8) * SR)
        length = int(rng.uniform(0.01, 0.045) * SR)
        tt = np.arange(length) / SR
        knock = np.sin(2 * np.pi * rng.uniform(180.0, 520.0) * tt) * np.exp(-tt * 70.0)
        crumble[start:start + length] += knock * rng.uniform(0.15, 0.4)
    return boom * 1.1 + rumble + crumble


def make_unit_died() -> np.ndarray:
    t = t_axis(0.42)
    fall = np.sin(2 * np.pi * np.cumsum(210.0 * np.exp(-t * 5.0) + 70.0) / SR) * np.exp(-t * 13.0)
    cloth = bandpass(rng_noise(len(t), 71), 200.0, 1700.0) * np.exp(-t * 18.0) * 0.6
    return fall * 0.8 + cloth


def make_shield() -> np.ndarray:
    t = t_axis(0.62)
    env = np.sin(np.clip(t / 0.62, 0.0, 1.0) * np.pi) ** 1.2
    shimmer = np.zeros_like(t)
    for index, freq in enumerate((523.25, 659.25, 783.99, 1046.5)):
        shimmer += np.sin(2 * np.pi * freq * t + index) * (0.5 - index * 0.07)
    shimmer *= 1.0 + 0.22 * np.sin(2 * np.pi * 9.0 * t)
    air = bandpass(rng_noise(len(t), 81), 900.0, 5200.0) * 0.35
    return (shimmer * 0.7 + air) * env


def make_volley() -> np.ndarray:
    seconds = 0.36
    t = t_axis(seconds)
    out = np.zeros_like(t)
    for offset, freq in ((0.0, 520.0), (0.085, 610.0), (0.17, 700.0)):
        start = int(offset * SR)
        tt = t_axis(0.11)
        pop = np.sin(2 * np.pi * freq * tt) * np.exp(-tt * 46.0)
        pop += bandpass(rng_noise(len(tt), 82 + int(offset * 100)), 1500.0, 6000.0) * np.exp(-tt * 80.0) * 0.5
        end = min(len(out), start + len(pop))
        out[start:end] += pop[: end - start]
    return out


def make_boost() -> np.ndarray:
    t = t_axis(0.7)
    env = np.clip(t / 0.18, 0.0, 1.0) * np.exp(-np.maximum(t - 0.18, 0.0) * 3.5)
    rumble = bandpass(rng_noise(len(t), 91), 70.0, 900.0) * env
    growl = np.sin(2 * np.pi * np.cumsum(80.0 + 120.0 * t / 0.7) / SR) * env * 0.55
    return rumble * 1.3 + growl


def make_salvo() -> np.ndarray:
    t = t_axis(0.72)
    env = np.exp(-t * 5.5)
    splash = bandpass(rng_noise(len(t), 101), 350.0, 3800.0) * env * 1.2
    boom = np.sin(2 * np.pi * (88.0 - 30.0 * t) * t) * np.exp(-t * 9.0) * 0.9
    droplets = np.zeros_like(t)
    rng = random.Random(102)
    for _ in range(10):
        start = int(rng.uniform(0.08, 0.5) * SR)
        length = int(0.05 * SR)
        tt = np.arange(length) / SR
        drop = np.sin(2 * np.pi * rng.uniform(700.0, 1600.0) * tt) * np.exp(-tt * 60.0)
        droplets[start:start + length] += drop * 0.35
    return splash + boom + droplets


def make_pressure() -> np.ndarray:
    t = t_axis(0.5)
    attack = np.clip(t / 0.015, 0.0, 1.0)
    hiss = bandpass(rng_noise(len(t), 111), 800.0, 7000.0) * attack * np.exp(-t * 7.5)
    low = lowpass(rng_noise(len(t), 112), 260.0) * np.exp(-t * 9.0) * 0.5
    return hiss + low


def make_slam() -> np.ndarray:
    t = t_axis(0.95)
    boom = np.sin(2 * np.pi * np.cumsum(96.0 * np.exp(-t * 5.0) + 34.0) / SR) * np.exp(-t * 6.5)
    rumble = lowpass(rng_noise(len(t), 121), 500.0) * np.exp(-t * 5.5) * 1.5
    crash = bandpass(rng_noise(len(t), 122), 900.0, 5000.0) * np.exp(-t * 18.0) * 0.5
    return boom * 1.25 + rumble + crash


def make_artem_hit() -> np.ndarray:
    t = t_axis(0.34)
    thud = np.sin(2 * np.pi * (84.0 - 32.0 * t) * t) * np.exp(-t * 16.0)
    knock = np.sin(2 * np.pi * 116.0 * t) * np.exp(-t * 44.0) * 0.6
    noise = lowpass(rng_noise(len(t), 131), 700.0) * np.exp(-t * 26.0) * 0.9
    return thud * 1.2 + knock + noise


def make_round_end() -> np.ndarray:
    t = t_axis(1.0)
    out = np.zeros_like(t)
    for index, (name, start) in enumerate((("D4", 0.0), ("A4", 0.09), ("D5", 0.18), ("A4", 0.4))):
        note = pluck(note_freq(name), 0.9, 0.4, 0.9, 140 + index)
        offset = int(start * SR)
        end = min(len(out), offset + len(note))
        out[offset:end] += note[: end - offset]
    return reverb(out, 0.18)


def make_victory() -> np.ndarray:
    t = t_axis(2.1)
    out = np.zeros_like(t)
    chord = [("D4", 0.0), ("F#4", 0.08), ("A4", 0.16), ("D5", 0.24),
             ("F#4", 0.62), ("A4", 0.9), ("D5", 1.18)]
    for index, (name, start) in enumerate(chord):
        note = pluck(note_freq(name), 1.1, 0.46, 1.1, 150 + index)
        offset = int(start * SR)
        end = min(len(out), offset + len(note))
        out[offset:end] += note[: end - offset]
    return reverb(out, 0.2)


def make_defeat() -> np.ndarray:
    t = t_axis(2.1)
    out = np.zeros_like(t)
    chord = [("D4", 0.0), ("A3", 0.12), ("F3", 0.26), ("D3", 0.46),
             ("A3", 0.86), ("D3", 1.16)]
    for index, (name, start) in enumerate(chord):
        note = pluck(note_freq(name), 1.2, 0.48, 0.7, 160 + index)
        offset = int(start * SR)
        end = min(len(out), offset + len(note))
        out[offset:end] += note[: end - offset]
    return reverb(out, 0.22)


def main() -> None:
    print("Генерация оригинальных звуков «Пивной деревни»...")
    write_wav("click.wav", make_click(), 0.55)
    write_wav("deploy.wav", make_deploy(), 0.6)
    write_wav("cannon_fire.wav", make_cannon_fire(), 0.9)
    write_wav("crane_stream.wav", make_crane_stream(), 0.55)
    write_wav("hit_melee.wav", make_hit_melee(), 0.65)
    write_wav("hit_ranged.wav", make_hit_ranged(), 0.55)
    write_wav("building_destroyed.wav", make_building_destroyed(), 0.92)
    write_wav("unit_died.wav", make_unit_died(), 0.55)
    write_wav("ability_shield.wav", make_shield(), 0.55)
    write_wav("ability_volley.wav", make_volley(), 0.55)
    write_wav("ability_boost.wav", make_boost(), 0.7)
    write_wav("ability_salvo.wav", make_salvo(), 0.85)
    write_wav("ability_pressure.wav", make_pressure(), 0.6)
    write_wav("ability_slam.wav", make_slam(), 0.9)
    write_wav("artem_hit.wav", make_artem_hit(), 0.85)
    write_wav("round_end.wav", make_round_end(), 0.6)
    write_wav("victory.wav", make_victory(), 0.65)
    write_wav("defeat.wav", make_defeat(), 0.65)
    print("Темы:")
    build_village_theme()
    build_battle_theme()
    print("Готово: %s" % OUT_DIR)


if __name__ == "__main__":
    main()
