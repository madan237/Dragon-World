#!/usr/bin/env python3
"""Dragon Kingdom - original audio source library.

Everything is synthesised from oscillators, noise, envelopes and simple
filters/reverb using the Python standard library. No samples, no downloads.

Output: 44.1 kHz, 16-bit PCM mono WAV.
One-shots are trimmed and peak-normalised to -3 dBFS.
Loops are peak-normalised to -6 dBFS and crossfade-seamed.

Run: python3 assets/audio/_build/make_audio.py
"""
import array
import json
import math
import os
import random
import sys
import wave

SR = 44100
OUT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
random.seed(20261216)

# --------------------------------------------------------------- helpers ----
def n_of(dur):
    return int(round(dur * SR))


def silence(dur):
    return [0.0] * n_of(dur)


def noise(n, seed=None):
    r = random.Random(seed) if seed is not None else random
    return [r.uniform(-1.0, 1.0) for _ in range(n)]


def add(buf, layer, start=0.0, gain=1.0):
    s = int(round(start * SR))
    n = min(len(layer), len(buf) - s)
    for i in range(max(0, n)):
        buf[s + i] += layer[i] * gain


def mix(*layers):
    n = max(len(x) for x in layers)
    out = [0.0] * n
    for x in layers:
        add(out, x)
    return out


def gain(x, g):
    return [v * g for v in x]


def env_ad(n, attack, tau, curve=1.0):
    a = max(1, int(attack * SR))
    out = [0.0] * n
    for i in range(n):
        if i < a:
            e = i / a
        else:
            e = math.exp(-((i - a) / SR) / max(0.001, tau))
        out[i] = e ** curve
    return out


def env_adsr(n, a, d, s, r):
    """a/d/r seconds, s sustain 0..1, r measured backwards from the end."""
    ai, di, ri = int(a * SR), int(d * SR), int(r * SR)
    out = [0.0] * n
    for i in range(n):
        if i < ai:
            e = i / max(1, ai)
        elif i < ai + di:
            e = 1 - (1 - s) * ((i - ai) / max(1, di))
        elif i >= n - ri:
            e = s * max(0.0, (n - i) / max(1, ri))
        else:
            e = s
        out[i] = e
    return out


def sine(freq, dur, phase=0.0):
    n = n_of(dur)
    w = 2 * math.pi * freq / SR
    return [math.sin(w * i + phase) for i in range(n)]


def sine_sweep(f0, f1, dur, curve=2.0):
    """exponential-ish glide"""
    n = n_of(dur)
    out = [0.0] * n
    ph = 0.0
    for i in range(n):
        t = i / max(1, n - 1)
        f = f0 + (f1 - f0) * (t ** (1.0 / curve))
        ph += 2 * math.pi * f / SR
        out[i] = math.sin(ph)
    return out


def sine_vibrato(freq, dur, vib_hz=5.0, vib_depth=0.01, phase=0.0):
    n = n_of(dur)
    out = [0.0] * n
    ph = phase
    for i in range(n):
        t = i / SR
        f = freq * (1 + vib_depth * math.sin(2 * math.pi * vib_hz * t))
        ph += 2 * math.pi * f / SR
        out[i] = math.sin(ph)
    return out


def saw(freq, dur, phase=0.0):
    n = n_of(dur)
    out = [0.0] * n
    ph = phase
    for i in range(n):
        ph += freq / SR
        out[i] = 2.0 * (ph % 1.0) - 1.0
    return out


def saw_sweep(f0, f1, dur, curve=2.0):
    n = n_of(dur)
    out = [0.0] * n
    ph = 0.0
    for i in range(n):
        t = i / max(1, n - 1)
        f = f0 + (f1 - f0) * (t ** (1.0 / curve))
        ph += f / SR
        out[i] = 2.0 * (ph % 1.0) - 1.0
    return out


def square(freq, dur):
    return [1.0 if math.sin(2 * math.pi * freq * i / SR) >= 0 else -1.0 for i in range(n_of(dur))]


def lowpass(x, fc):
    a = 1 - math.exp(-2 * math.pi * fc / SR)
    y = 0.0
    out = [0.0] * len(x)
    for i, v in enumerate(x):
        y += a * (v - y)
        out[i] = y
    return out


def highpass(x, fc):
    rc = 1.0 / (2 * math.pi * fc)
    dt = 1.0 / SR
    a = rc / (rc + dt)
    y = 0.0
    xp = 0.0
    out = [0.0] * len(x)
    for i, v in enumerate(x):
        y = a * (y + v - xp)
        xp = v
        out[i] = y
    return out


def bandpass(x, lo, hi):
    return lowpass(highpass(x, lo), hi)


def echo(x, delay_s, feedback=0.4, wet=0.25):
    d = max(1, int(delay_s * SR))
    y = [0.0] * len(x)
    for i in range(len(x)):
        y[i] = x[i] + (feedback * y[i - d] if i >= d else 0.0)
    return [x[i] + wet * y[i] for i in range(len(x))]


def reverb(x, wet=0.22, feedback=0.45):
    for d, w in ((0.031, wet), (0.047, wet * 0.8), (0.063, wet * 0.6)):
        x = echo(x, d, feedback, w)
    return x


def softclip(x, drive=2.0):
    return [math.tanh(v * drive) / math.tanh(drive) for v in x]


def fade_edges(x, fin_ms=3.0, fout_ms=6.0):
    n = len(x)
    fi = min(n, int(fin_ms * SR / 1000))
    fo = min(n, int(fout_ms * SR / 1000))
    for i in range(fi):
        x[i] *= i / max(1, fi)
    for i in range(fo):
        x[n - 1 - i] *= i / max(1, fo)
    return x


def trim_silence(x, thresh_db=-62.0, pad_ms=4.0):
    pk = max(abs(v) for v in x) or 1.0
    th = pk * (10 ** (thresh_db / 20))
    a = next((i for i, v in enumerate(x) if abs(v) > th), 0)
    b = len(x) - next((i for i, v in enumerate(reversed(x)) if abs(v) > th), 0)
    pad = int(pad_ms * SR / 1000)
    a = max(0, a - pad)
    b = min(len(x), b + pad)
    return x[a:b]


def normalize(x, peak_db=-3.0):
    pk = max(abs(v) for v in x) or 1.0
    g = (10 ** (peak_db / 20)) / pk
    return [v * g for v in x]


def bell(freq, dur, amp=1.0, tau=0.5):
    n = n_of(dur)
    partials = ((1.0, 1.0, 1.0), (2.0, 0.42, 0.7), (2.76, 0.3, 0.5),
                (4.07, 0.16, 0.35), (5.43, 0.1, 0.25))
    out = [0.0] * n
    for ratio, a, decay in partials:
        w = 2 * math.pi * freq * ratio / SR
        k = max(0.0001, tau * decay)
        for i in range(n):
            out[i] += a * math.sin(w * i) * math.exp(-(i / SR) / k)
    return [v * amp / 2.0 for v in out]


def pluck(freq, dur, amp=1.0):
    n = n_of(dur)
    out = [0.0] * n
    w = 2 * math.pi * freq / SR
    for i in range(n):
        t = i / SR
        env = math.exp(-t / (dur * 0.35))
        out[i] = amp * env * (math.sin(w * i) + 0.35 * math.sin(2 * w * i) + 0.15 * math.sin(3 * w * i))
    return out


def boom(freq=58.0, dur=0.5, amp=1.0):
    body = sine_sweep(freq * 1.6, freq, dur, 1.4)
    n = len(body)
    return [amp * body[i] * math.exp(-(i / SR) / (dur * 0.32)) for i in range(n)]


def whoosh(dur, f0, f1, seed=None, curve=1.6):
    n = n_of(dur)
    r = random.Random(seed) if seed is not None else random
    raw = [r.uniform(-1, 1) for _ in range(n)]
    # time-varying band-pass implemented as two moving one-poles
    out = [0.0] * n
    lp = 0.0
    hp = 0.0
    xp = 0.0
    for i in range(n):
        t = i / max(1, n - 1)
        fc = f0 + (f1 - f0) * (t ** (1.0 / curve))
        a = 1 - math.exp(-2 * math.pi * fc / SR)
        lp += a * (raw[i] - lp)
        rc = 1.0 / (2 * math.pi * max(120.0, fc * 0.35))
        hpa = rc / (rc + 1.0 / SR)
        hp = hpa * (hp + lp - xp)
        xp = lp
        out[i] = hp
    env = [math.sin(math.pi * (i / max(1, n - 1))) ** 1.4 for i in range(n)]
    return [out[i] * env[i] for i in range(n)]


def write_wav(name, x, peak_db=-3.0, trim=True):
    if trim:
        x = trim_silence(x)
    x = fade_edges(x, 3, 8)
    x = normalize(x, peak_db)
    ints = array.array("h", [int(max(-32768, min(32767, round(v * 32767)))) for v in x])
    if sys.byteorder == "big":
        ints.byteswap()
    path = os.path.join(OUT, name + ".wav")
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(ints.tobytes())
    print(f"{name:22s} {len(x)/SR:6.2f}s  peak {peak_db:5.1f} dBFS")


def seamless(x, L, fade_s=1.2):
    """x has L+fade extra samples; crossfade the tail over the head."""
    F = int(fade_s * SR)
    out = x[:L]
    for i in range(F):
        w = i / F
        out[i] = x[i] * w + x[L + i] * (1 - w)
    return out


# --------------------------------------------------------------- one-shots ---
def build_one_shots():
    # UI click ---------------------------------------------------------------
    n = n_of(0.09)
    click = [0.0] * n
    s = sine_sweep(1700, 720, 0.07)
    for i in range(len(s)):
        click[i] += s[i] * math.exp(-(i / SR) / 0.012)
    tick = highpass(noise(n_of(0.012), 11), 3500)
    add(click, tick, 0.0, 0.5)
    write_wav("ui_click", click)

    # UI open ----------------------------------------------------------------
    n = n_of(0.34)
    op = sine_sweep(520, 980, 0.26)
    op = [op[i] * env_ad(len(op), 0.012, 0.1)[i] for i in range(len(op))]
    air = bandpass(noise(n_of(0.3), 12), 700, 3800)
    air = [air[i] * math.sin(math.pi * i / len(air)) ** 2 for i in range(len(air))]
    write_wav("ui_open", mix(op, gain(air, 0.25), bell(1318, 0.3, 0.18, 0.16)))

    # UI close ---------------------------------------------------------------
    cl = sine_sweep(760, 380, 0.22)
    cl = [cl[i] * env_ad(len(cl), 0.008, 0.08)[i] for i in range(len(cl))]
    write_wav("ui_close", mix(cl, gain(bandpass(noise(n_of(0.14), 13), 500, 2400), 0.12)))

    # Coin -------------------------------------------------------------------
    c1 = bell(988, 0.16, 0.55, 0.09)
    c2 = bell(1318, 0.42, 0.85, 0.22)
    coin = mix(c1, gain(c2, 1.0))
    add(coin, highpass(noise(n_of(0.01), 14), 5000), 0.0, 0.35)
    write_wav("coin", coin)

    # Reward chime -----------------------------------------------------------
    chime = silence(1.7)
    for k, f in enumerate((1046.5, 1318.5, 1568.0, 2093.0)):
        add(chime, bell(f, 1.25 - k * 0.12, 0.5, 0.5 - k * 0.06), k * 0.075)
    shimmer = [0.0] * len(chime)
    for f in (2637.0, 3136.0, 4186.0):
        add(shimmer, bell(f, 1.3, 0.09, 0.6), 0.18)
    chime = reverb(mix(chime, shimmer), 0.24, 0.42)
    write_wav("reward_chime", chime)

    # Egg wobble -------------------------------------------------------------
    n = n_of(0.9)
    wob = [0.0] * n
    for k, t in enumerate((0.02, 0.34, 0.66)):
        thud = boom(110, 0.16, 0.45)
        add(wob, thud, t)
        creak = bandpass(noise(n_of(0.18), 30 + k), 500, 1400)
        creak = [creak[i] * math.sin(math.pi * i / len(creak)) for i in range(len(creak))]
        add(wob, creak, t + 0.01, 0.12)
    write_wav("egg_wobble", wob)

    # Egg crack --------------------------------------------------------------
    n = n_of(0.62)
    crack = [0.0] * n
    b = bandpass(noise(n_of(0.09), 21), 1200, 8000)
    add(crack, b, 0.0, 0.9)
    for k in range(7):
        t = 0.02 + random.uniform(0, 0.24)
        c = highpass(noise(n_of(0.012), 100 + k), 2400)
        add(crack, c, t, random.uniform(0.2, 0.6))
    add(crack, boom(95, 0.3, 0.5), 0.0)
    write_wav("egg_crack", crack)

    # Hatch fanfare ----------------------------------------------------------
    dur = 3.0
    fan = silence(dur)
    add(fan, boom(56, 0.9, 0.7), 0.0)
    notes = (523.25, 659.25, 783.99, 1046.5, 1318.5, 1568.0)
    for k, f in enumerate(notes):
        add(fan, bell(f, 2.0, 0.4, 0.55), 0.18 + k * 0.11)
    # warm pad chord under the sparkle
    for f in (261.63, 329.63, 392.0, 523.25):
        pad = saw(f, 2.4)
        pad = lowpass(pad, 1900)
        add(fan, [pad[i] * env_adsr(len(pad), 0.5, 0.4, 0.5, 1.4)[i] for i in range(len(pad))], 0.25, 0.1)
    gliss = bandpass(noise(n_of(1.4), 41), 1500, 8000)
    add(fan, [gliss[i] * math.sin(math.pi * i / len(gliss)) * 0.14 for i in range(len(gliss))], 0.2)
    fan = reverb(fan, 0.26, 0.5)
    write_wav("hatch_fanfare", fan)

    # Guardian roar ----------------------------------------------------------
    dur = 3.8
    n = n_of(dur)
    roar = [0.0] * n
    sub = sine_sweep(54, 31, dur, 1.5)
    sub = softclip(sub, 2.2)
    sub_env = env_adsr(n, 0.12, 0.3, 0.75, 1.5)
    for i in range(min(n, len(sub))):
        roar[i] += sub[i] * sub_env[i] * 0.9
    # throat saw with growl amplitude modulation
    throat = saw_sweep(112, 70, dur, 1.4)
    throat = softclip(throat, 3.0)
    throat = bandpass(throat, 180, 1700)
    growl = [0.62 + 0.38 * math.sin(2 * math.pi * 8.5 * i / SR + 1.4 * math.sin(2 * math.pi * 3.1 * i / SR)) for i in range(n)]
    tenv = env_adsr(n, 0.18, 0.4, 0.7, 1.3)
    for i in range(min(n, len(throat))):
        roar[i] += throat[i] * growl[i] * tenv[i] * 0.85
    # detuned second throat
    throat2 = saw_sweep(119, 74, dur, 1.4)
    throat2 = bandpass(softclip(throat2, 2.4), 250, 2100)
    for i in range(min(n, len(throat2))):
        roar[i] += throat2[i] * growl[i] * tenv[i] * 0.35
    # breath noise, three swells
    breath = bandpass(noise(n, 77), 320, 2600)
    benv = [0.0] * n
    for i in range(n):
        t = i / SR
        benv[i] = (0.5 + 0.5 * math.sin(math.pi * min(1, t / 0.5))) * math.exp(-max(0, t - 0.5) / 2.2)
    for i in range(n):
        roar[i] += breath[i] * benv[i] * 0.38
    roar = reverb(roar, 0.3, 0.53)
    write_wav("guardian_roar", roar)

    # Wing flap --------------------------------------------------------------
    flap = silence(1.0)
    for k, t in enumerate((0.0, 0.28, 0.56)):
        w = whoosh(0.34, 1800, 380, seed=50 + k)
        add(flap, w, t, 0.55)
        add(flap, boom(78, 0.18, 0.3), t, 0.5)
    write_wav("wing_flap", flap)

    # Pursuit whoosh ---------------------------------------------------------
    pw = whoosh(1.3, 240, 2600, seed=61, curve=1.3)
    dopp = sine_sweep(280, 90, 1.2, 1.2)
    pw = mix(pw, gain(dopp, 0.08))
    add(pw, boom(70, 0.5, 0.3), 0.0)
    write_wav("pursuit_whoosh", pw)

    # Caught impact ----------------------------------------------------------
    imp = silence(0.9)
    add(imp, boom(70, 0.5, 0.9), 0.0)
    crunch = bandpass(noise(n_of(0.22), 71), 300, 3200)
    add(imp, [crunch[i] * math.exp(-(i / SR) / 0.07) for i in range(len(crunch))], 0.0, 0.45)
    for f in (196.0, 293.0, 466.0):
        add(imp, bell(f, 0.5, 0.12, 0.18), 0.01)
    imp = reverb(imp, 0.18, 0.4)
    write_wav("caught_impact", imp)

    # Drop thud --------------------------------------------------------------
    thud = silence(0.6)
    add(thud, boom(66, 0.42, 0.9), 0.0)
    dirt = lowpass(noise(n_of(0.22), 81), 900)
    add(thud, [dirt[i] * math.exp(-(i / SR) / 0.06) for i in range(len(dirt))], 0.0, 0.35)
    write_wav("drop_thud", thud)

    # Sprint whoosh ----------------------------------------------------------
    sp = whoosh(0.9, 320, 2200, seed=91, curve=1.2)
    add(sp, boom(80, 0.22, 0.34), 0.0)
    add(sp, boom(72, 0.2, 0.26), 0.46)
    write_wav("sprint_whoosh", sp)

    # Treadmill loop (4s seamless) ------------------------------------------
    loop_s = 4.0
    xf = 0.25
    total = n_of(loop_s + xf)
    tm = [0.0] * total
    hum = sine(58, loop_s + xf)
    hum2 = sine(116, loop_s + xf)
    for i in range(total):
        tt = i / SR
        trem = 0.85 + 0.15 * math.sin(2 * math.pi * 0.5 * tt)
        tm[i] += 0.11 * (hum[i] + 0.5 * hum2[i]) * trem
    # 8 footfalls, offset so the loop seam sits between steps
    for k in range(8):
        t = 0.25 + k * 0.5
        add(tm, boom(88, 0.22, 0.65), t)
        scuff = bandpass(noise(n_of(0.1), 200 + k), 900, 5000)
        add(tm, [scuff[i] * math.exp(-(i / SR) / 0.03) for i in range(len(scuff))], t - 0.02, 0.27)
    tm = lowpass(tm, 6000)
    tm = seamless(tm, n_of(loop_s), xf)
    # normalize manually (no trim, keep loop length)
    tm = fade_edges(tm, 0, 0)
    write_wav("treadmill_loop", tm, -6.0, trim=False)

    # Level up ---------------------------------------------------------------
    lv = silence(1.8)
    add(lv, boom(62, 0.7, 0.55), 0.0)
    for k, f in enumerate((523.25, 659.25, 783.99, 1046.5, 1318.5)):
        add(lv, bell(f, 1.2, 0.4, 0.4), k * 0.085)
    for f in (523.25, 659.25, 783.99, 1046.5):
        p = lowpass(saw(f, 1.6), 2400)
        add(lv, [p[i] * env_adsr(len(p), 0.1, 0.2, 0.4, 1.0)[i] for i in range(len(p))], 0.42, 0.08)
    lv = reverb(lv, 0.2, 0.42)
    write_wav("level_up", lv)

    # Ability cast -----------------------------------------------------------
    ab = silence(1.05)
    cast = sine_sweep(320, 1450, 0.8)
    cast = [cast[i] * env_adsr(len(cast), 0.06, 0.2, 0.6, 0.3)[i] for i in range(len(cast))]
    add(ab, cast, 0.0, 0.5)
    add(ab, bell(2093, 0.8, 0.2, 0.4), 0.3)
    add(ab, bell(2637, 0.9, 0.14, 0.45), 0.42)
    air = bandpass(noise(n_of(0.9), 101), 1800, 8000)
    add(ab, [air[i] * math.sin(math.pi * i / len(air)) * 0.12 for i in range(len(air))], 0.05)
    ab = reverb(ab, 0.24, 0.4)
    write_wav("ability_cast", ab)

    # Fire burst -------------------------------------------------------------
    fb = silence(1.2)
    low = lowpass(noise(n_of(0.9), 111), 500)
    add(fb, [low[i] * env_adsr(len(low), 0.02, 0.2, 0.4, 0.5)[i] for i in range(len(low))], 0.0, 0.8)
    for k in range(16):
        t = random.uniform(0.0, 0.65)
        cr = highpass(noise(n_of(0.03), 300 + k), 1800)
        add(fb, [cr[i] * math.exp(-(i / SR) / 0.008) for i in range(len(cr))], t, random.uniform(0.1, 0.4))
    add(fb, boom(52, 0.7, 0.45), 0.0)
    fb = reverb(fb, 0.14, 0.35)
    write_wav("fire_burst", fb)

    # Ice burst --------------------------------------------------------------
    ib = silence(1.2)
    sh = highpass(noise(n_of(0.6), 121), 3500)
    add(ib, [sh[i] * math.exp(-(i / SR) / 0.18) for i in range(len(sh))], 0.0, 0.4)
    for k, f in enumerate((2093, 2637, 3136, 4186)):
        add(ib, bell(f, 0.8, 0.16, 0.3), 0.02 + k * 0.03)
    add(ib, boom(150, 0.3, 0.35), 0.0)
    crack = highpass(noise(n_of(0.06), 131), 2500)
    add(ib, [crack[i] * math.exp(-(i / SR) / 0.012) for i in range(len(crack))], 0.02, 0.5)
    ib = reverb(ib, 0.22, 0.4)
    write_wav("ice_burst", ib)

    # Storm crack ------------------------------------------------------------
    st = silence(1.9)
    crack = highpass(noise(n_of(0.12), 141), 1400)
    add(st, [crack[i] * math.exp(-(i / SR) / 0.035) for i in range(len(crack))], 0.0, 0.9)
    add(st, boom(44, 1.2, 0.6), 0.02)
    thunder = lowpass(noise(n_of(1.5), 151), 160)
    tenv = env_adsr(len(thunder), 0.08, 1.0, 0.5, 0.4)
    add(st, [thunder[i] * tenv[i] for i in range(len(thunder))], 0.12, 0.8)
    st = reverb(st, 0.2, 0.45)
    write_wav("storm_crack", st)

    # Victory sting ----------------------------------------------------------
    vs = silence(2.7)
    prog = [
        (0.0, 0.55, (261.63, 329.63, 392.0)),
        (0.55, 0.55, (349.23, 440.0, 523.25)),
        (1.1, 0.45, (392.0, 493.88, 587.33)),
        (1.5, 1.1, (523.25, 659.25, 783.99, 1046.5)),
    ]
    for start, dur, chord in prog:
        for f in chord:
            p = lowpass(saw(f, dur + 0.25), 2800)
            p = [p[i] * env_adsr(len(p), 0.04, 0.12, 0.55, 0.3)[i] for i in range(len(p))]
            add(vs, p, start, 0.16)
        add(vs, boom(70 if start == 0 else 90, 0.5, 0.3), start)
    for k, f in enumerate((659.25, 783.99, 1046.5, 1318.5)):
        add(vs, bell(f, 1.2, 0.3, 0.35), 1.45 + k * 0.07)
    vs = reverb(vs, 0.24, 0.45)
    write_wav("victory_sting", vs)

    # Defeat sting -----------------------------------------------------------
    df = silence(2.5)
    for k, f in enumerate((440.0, 349.23, 293.66, 220.0)):
        add(df, bell(f, 1.4, 0.3, 0.5), k * 0.28)
        p = lowpass(saw(f / 2, 1.3), 900)
        add(df, [p[i] * env_adsr(len(p), 0.15, 0.3, 0.4, 0.7)[i] for i in range(len(p))], k * 0.28, 0.12)
    drone = sine(55, 2.4)
    add(df, [drone[i] * env_adsr(len(drone), 0.2, 0.5, 0.5, 0.8)[i] for i in range(len(drone))], 0.0, 0.3)
    df = reverb(df, 0.3, 0.5)
    write_wav("defeat_sting", df)

    # Collect pop ------------------------------------------------------------
    cp = silence(0.36)
    pop = sine_sweep(540, 1180, 0.14)
    add(cp, [pop[i] * math.exp(-(i / SR) / 0.05) for i in range(len(pop))], 0.0, 0.7)
    add(cp, highpass(noise(n_of(0.02), 161), 3000), 0.0, 0.3)
    write_wav("collect_pop", cp)

    # Error low --------------------------------------------------------------
    er = silence(0.55)
    for k, f in enumerate((147.0, 110.0)):
        bz = square(f, 0.15)
        bz = lowpass(bz, 900)
        add(er, [bz[i] * env_adsr(len(bz), 0.01, 0.04, 0.6, 0.06)[i] for i in range(len(bz))], k * 0.2, 0.5)
    write_wav("error_low", er)


# ------------------------------------------------------------------- loops ---
def pad_note(buf, start, dur, freq, amp, attack=1.2, release=2.0, detune=0.0):
    n = n_of(dur)
    a = int(attack * SR)
    r = int(release * SR)
    w1 = 2 * math.pi * freq / SR
    w2 = 2 * math.pi * (freq * (1 + detune)) / SR
    for i in range(n):
        if i < a:
            e = i / a
        elif i >= n - r:
            e = max(0.0, (n - i) / r)
        else:
            e = 1.0
        s = math.sin(w1 * i) + 0.55 * math.sin(w2 * i) + 0.18 * math.sin(2 * w1 * i)
        idx = int(start * SR) + i
        if 0 <= idx < len(buf):
            buf[idx] += s * e * amp


def chirp(buf, start, f0, f1, dur, amp=0.08):
    n = n_of(dur)
    s = sine_sweep(f0, f1, dur, 1.2)
    for i in range(min(n, len(buf) - int(start * SR))):
        buf[int(start * SR) + i] += s[i] * math.sin(math.pi * i / n) ** 2 * amp


def build_loops():
    # HUB ----------------------------------------------------------------
    dur, xf = 40.0, 2.0
    n = n_of(dur + xf)
    hub = [0.0] * n
    # slow wind bed
    wind = lowpass(noise(n, 201), 420)
    for i in range(n):
        t = i / SR
        wind[i] *= 0.06 * (0.55 + 0.45 * math.sin(2 * math.pi * 0.035 * t + 0.4))
    hub = [wind[i] for i in range(n)]
    chords = [
        (0.0, (130.81, 164.81, 196.0, 246.94)),
        (10.0, (110.0, 130.81, 164.81, 196.0)),
        (20.0, (87.31, 110.0, 130.81, 164.81)),
        (30.0, (98.0, 123.47, 146.83, 164.81)),
    ]
    for start, chord in chords:
        for j, f in enumerate(chord):
            pad_note(hub, start, 11.5, f, 0.075 if j < 2 else 0.05, 1.6, 2.4, 0.002)
        pad_note(hub, start, 11.5, chord[0] / 2, 0.09, 1.5, 2.5)
    # distant birds and soft bell accents
    for t, f in ((7.5, 1760), (13.2, 2093), (23.4, 1568), (33.0, 1976)):
        chirp(hub, t, f, f * 1.28, 0.22, 0.035)
        chirp(hub, t + 0.26, f * 0.94, f * 1.12, 0.18, 0.025)
    hub = lowpass(hub, 5200)
    hub = reverb(hub, 0.2, 0.5)
    hub = seamless(hub, n_of(dur), xf)
    write_wav("hub_ambience", hub, -6.0, trim=False)

    # WILDERNESS ---------------------------------------------------------
    n = n_of(dur + xf)
    wl = [0.0] * n
    base = bandpass(noise(n, 211), 260, 1800)
    for i in range(n):
        t = i / SR
        lfo = 0.5 + 0.5 * math.sin(2 * math.pi * 0.021 * t + 1.2)
        wl[i] += base[i] * (0.05 + 0.05 * lfo)
    # leaf rustle clusters
    for k in range(28):
        t = random.uniform(0, dur)
        rs = highpass(noise(n_of(random.uniform(0.15, 0.4)), 500 + k), 1800)
        e = env_ad(len(rs), 0.05, random.uniform(0.08, 0.2))
        for i in range(len(rs)):
            wl[int(t * SR) + i if int(t * SR) + i < n else 0] += rs[i] * e[i] * random.uniform(0.03, 0.09)
    # low forest drone
    for f in (65.41, 98.0):
        d = sine(f, dur + xf)
        for i in range(n):
            wl[i] += d[i] * 0.025 * (0.7 + 0.3 * math.sin(2 * math.pi * 0.017 * (i / SR)))
    # birds
    for k, t in enumerate((4.0, 11.5, 19.2, 27.8, 34.6)):
        f = random.choice((1318.5, 1568.0, 1760.0, 2093.0))
        chirp(wl, t, f, f * 1.35, 0.2, 0.045)
        chirp(wl, t + 0.24, f * 0.9, f * 1.2, 0.16, 0.03)
    wl = lowpass(wl, 6200)
    wl = reverb(wl, 0.22, 0.5)
    wl = seamless(wl, n_of(dur), xf)
    write_wav("wilderness_ambience", wl, -6.0, trim=False)

    # CELESTIAL ----------------------------------------------------------
    dur2, xf2 = 36.0, 2.0
    n = n_of(dur2 + xf2)
    cel = [0.0] * n
    chords = [
        (0.0, (220.0, 277.18, 329.63, 493.88)),
        (12.0, (174.61, 220.0, 261.63, 392.0)),
        (24.0, (196.0, 246.94, 293.66, 440.0)),
    ]
    for start, chord in chords:
        for j, f in enumerate(chord):
            pad_note(cel, start, 13.0, f, 0.045 if j else 0.06, 2.2, 3.0, 0.003)
            # octave shimmer
            pad_note(cel, start + 0.4, 12.0, f * 2, 0.012, 2.5, 3.0, 0.004)
    air = highpass(noise(n, 221), 4000)
    for i in range(n):
        cel[i] += air[i] * 0.018 * (0.5 + 0.5 * math.sin(2 * math.pi * 0.023 * (i / SR)))
    for k in range(9):
        t = 2.0 + k * 3.8
        f = (1046.5, 1318.5, 1568.0, 2093.0, 2637.0)[k % 5]
        add(cel, bell(f, 2.0, 0.055, 0.7), t)
    cel = reverb(cel, 0.28, 0.55)
    cel = seamless(cel, n_of(dur2), xf2)
    write_wav("celestial_ambience", cel, -6.0, trim=False)


# ------------------------------------------------------------ verification ---
def verify():
    rows = []
    for fn in sorted(f for f in os.listdir(OUT) if f.endswith(".wav")):
        path = os.path.join(OUT, fn)
        with wave.open(path, "rb") as w:
            frames = w.getnframes()
            sr = w.getframerate()
            ch = w.getnchannels()
            raw = w.readframes(frames)
        a = array.array("h")
        a.frombytes(raw)
        if sys.byteorder == "big":
            a.byteswap()
        peak = max(abs(v) for v in a) / 32768.0 if a else 0.0
        peak_db = 20 * math.log10(peak) if peak > 0 else -999
        clipped = sum(1 for v in a if abs(v) >= 32767)
        dc = sum(a) / len(a) / 32768.0 if a else 0.0
        rms = math.sqrt(sum((v / 32768.0) ** 2 for v in a) / len(a)) if a else 0.0
        rows.append(dict(file=fn, seconds=round(frames / sr, 3), peak_dbfs=round(peak_db, 2),
                         clipped_samples=clipped, dc_offset=round(dc, 6),
                         rms_dbfs=round(20 * math.log10(rms) if rms else -999, 2),
                         sample_rate=sr, channels=ch, frames=frames))
    return rows


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    build_one_shots()
    build_loops()
    rows = verify()
    print("\nVERIFY")
    for r in rows:
        print(r)
