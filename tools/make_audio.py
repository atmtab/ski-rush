"""Синтез всей музыки и звуков игры с нуля (только numpy, без сэмплов).
Запуск:  python tools/make_audio.py [track1|track2|track3|sfx]
Риффы, соло и партии ударных сочинены для этой игры."""
import os
import sys
import wave
import numpy as np

SR = 44100
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "audio")
os.makedirs(OUT, exist_ok=True)
rng = np.random.default_rng(7)
WANT = sys.argv[1:]  # например: track1  или  sfx ; без аргументов — всё


def hz(m):
    return 440.0 * 2 ** ((m - 69) / 12)


def fft_filter(x, curve):
    """Фильтр по произвольной АЧХ: curve(f) -> усиление."""
    n = len(x)
    size = 1 << int(np.ceil(np.log2(n + 4096)))
    f = np.fft.rfftfreq(size, 1 / SR)
    return np.fft.irfft(np.fft.rfft(x, size) * curve(f), size)[:n]


def lp(fc, order=2):
    return lambda f: 1 / np.sqrt(1 + (f / fc) ** (2 * order))


def hp(fc, order=2):
    return lambda f: 1 / np.sqrt(1 + (fc / np.maximum(f, 1e-3)) ** (2 * order))


def peak(fc, gain, q=1.0):
    return lambda f: 1 + (gain - 1) * np.exp(-((np.log2(np.maximum(f, 1) / fc)) ** 2) * q * 2)


def chain(*cs):
    def c(f):
        r = np.ones_like(f)
        for k in cs:
            r = r * k(f)
        return r
    return c


def write(name, x, peak_level=0.89):
    if WANT and name not in WANT and not ("sfx" in WANT and not name.startswith("track")):
        return
    x = np.asarray(x)
    x = x / (np.max(np.abs(x)) + 1e-9) * peak_level
    d = (x * 32767).astype("<i2")
    with wave.open(os.path.join(OUT, name + ".wav"), "wb") as w:
        w.setnchannels(1 if x.ndim == 1 else 2)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(d.tobytes())
    print(f"{name}.wav  {len(x) / SR:.1f} s")


# ---------------------------------------------------------------- струны
_pluck = {}


def pluck(m, dur, mute, seed):
    key = (m, round(dur, 3), mute, seed)
    if key in _pluck:
        return _pluck[key]
    r = np.random.default_rng(seed * 1000 + int(m * 10))
    P = max(8, int(round(SR / hz(m) - 0.5)))
    n = int(dur * SR)
    burst = r.uniform(-1, 1, P)
    burst = np.convolve(np.r_[burst, burst], np.ones(3 if not mute else 7) / (3 if not mute else 7), "same")[:P]
    g = 0.93 if mute else 0.9965
    blocks = [burst]
    prev_last = 0.0
    for _ in range(n // P + 1):
        b = blocks[-1]
        sh = np.empty(P)
        sh[0] = prev_last
        sh[1:] = b[:-1]
        prev_last = b[-1]
        blocks.append(g * 0.5 * (b + sh))
    y = np.concatenate(blocks)[:n]
    y -= y.mean()
    f = min(int(0.006 * SR), n // 2)
    y[-f:] *= np.linspace(1, 0, f)
    _pluck[key] = y
    return y


def add(buf, at, x, g=1.0):
    i = int(at * SR)
    if i >= len(buf):
        return
    e = min(len(buf), i + len(x))
    buf[i:e] += x[: e - i] * g


# ---------------------------------------------------------------- ударные
def mk_kick():
    t = np.arange(int(0.28 * SR)) / SR
    f = 48 + 130 * np.exp(-t * 38)
    y = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t * 13)
    c = rng.normal(size=len(t)) * np.exp(-t * 450) * 0.6
    return np.tanh((y + fft_filter(c, chain(hp(1800), lp(7000)))) * 1.7)


def mk_snare():
    t = np.arange(int(0.3 * SR)) / SR
    tone = np.sin(2 * np.pi * (185 * t + 1.2 * (1 - np.exp(-t * 60)))) * np.exp(-t * 24)
    tone += 0.5 * np.sin(2 * np.pi * 330 * t) * np.exp(-t * 32)
    n = fft_filter(rng.normal(size=len(t)), chain(hp(1300), lp(9500), peak(3500, 1.8)))
    return np.tanh((tone * 0.9 + n * np.exp(-t * 17) * 0.75) * 1.6)


def mk_metal(dur, dec, low):
    t = np.arange(int(dur * SR)) / SR
    y = sum(np.sign(np.sin(2 * np.pi * f * t + k)) for k, f in enumerate([317, 465, 562, 743, 811, 1033])) * 0.14
    y = y + rng.normal(size=len(t)) * 0.7
    return fft_filter(y, chain(hp(low, 3), lp(14000))) * np.exp(-t * dec)


def mk_tom(f0):
    t = np.arange(int(0.35 * SR)) / SR
    f = f0 * (1 + 0.7 * np.exp(-t * 28))
    return np.tanh((np.sin(2 * np.pi * np.cumsum(f) / SR) + 0.08 * rng.normal(size=len(t))) * np.exp(-t * 11) * 1.5)


KICK, SNARE = mk_kick(), mk_snare()
HAT, OHAT, CRASH, RIDE = mk_metal(0.09, 60, 7000), mk_metal(0.4, 10, 6000), mk_metal(1.9, 2.4, 3200), mk_metal(0.5, 9, 5200)
TOMS = [mk_tom(170), mk_tom(125), mk_tom(88)]

BEATS = {  # 16 шагов: бочка, малый, хэт (x/o), тарелка-райд (r)
    "punk":  ("x.x...x.x.x...x.", "....x.......x...", "x.x.x.x.x.x.x.x."),
    "rock":  ("x.....x.x.x.....", "....x.......x...", "x.x.x.x.x.x.x.o."),
    "drive": ("x..x..x.x..x..x.", "....x.......x..x", "o...o...o...o..."),
    "gallop":("x.xxx.xxx.xxx.xx", "....x.......x...", "r...r...r...r..."),
    "half":  ("x..x......x..x..", "........x.......", "o...o...o...o..."),
    "build": ("x...x...x...x...", "x.x.x.x.xxxxxxxx", "................"),
    "stomp": ("x.....x.........", "....x.......x...", "................"),
}


def cab():
    return chain(hp(95, 2), lp(4600, 3), peak(2300, 1.7), peak(420, 0.72), peak(130, 1.35))


def render(name, bpm, sections, lead_vol=0.5):
    """sections: [(кол-во тактов, бит, рифф[такты][(шаг, длит, нота, тип)], соло или None)]"""
    if WANT and name not in WANT:
        return
    step = 60 / bpm / 4
    bars = sum(s[0] for s in sections)
    body = bars * 16 * step
    n = int((body + 3.0) * SR)
    gl, gr, bass, lead = (np.zeros(n) for _ in range(4))
    dr = np.zeros((n, 2))
    snare_send = np.zeros(n)
    bar = 0
    for cnt, beat, riff, solo in sections:
        k, s, h = BEATS[beat]
        for b in range(cnt):
            t0 = (bar + b) * 16 * step
            last = b == cnt - 1
            if b == 0 and beat != "build":
                add(dr[:, 0], t0, CRASH, 0.33)
                add(dr[:, 1], t0 + 0.004, CRASH, 0.4)
            for i in range(16):
                t = t0 + i * step
                fill = last and i >= 12 and beat not in ("build", "stomp")
                if k[i] == "x":
                    add(dr[:, 0], t, KICK, 0.85)
                    add(dr[:, 1], t, KICK, 0.85)
                if fill:
                    tm = TOMS[min(2, i - 12)] if i < 15 else SNARE
                    add(dr[:, 0], t, tm, 0.75 - 0.12 * (i - 12))
                    add(dr[:, 1], t, tm, 0.42 + 0.12 * (i - 12))
                elif s[i] == "x":
                    v = 0.72 if beat != "build" else 0.3 + 0.45 * (b * 16 + i) / (cnt * 16)
                    v *= rng.uniform(0.93, 1.0)
                    add(dr[:, 0], t, SNARE, v)
                    add(dr[:, 1], t, SNARE, v)
                    add(snare_send, t, SNARE, v)
                if h[i] != ".":
                    c, v = {"x": (HAT, 0.3), "o": (OHAT, 0.26), "r": (RIDE, 0.27)}[h[i]]
                    v *= 1.0 if i % 4 == 0 else 0.72
                    add(dr[:, 0], t, c, v * 0.65)
                    add(dr[:, 1], t, c, v)
            for st, ln, note, kind in riff[b % len(riff)]:
                t, d = t0 + st * step, ln * step
                mute = kind == "m"
                notes = [note, note + 7, note + 12] if kind in "mc" else [note]
                for side, buf in ((1, gl), (2, gr)):
                    jit = rng.uniform(0, 0.006)
                    for q, nn in enumerate(notes):
                        add(buf, t + jit, pluck(nn + (0.06 if side == 2 else 0), d * (0.8 if mute else 0.985), mute, side * 10 + q), 1.0 if q == 0 else 0.8)
                add(bass, t, pluck(note - 12 if note - 12 >= 26 else note, d * 0.95, False, 77), 1.0)
            if solo:
                for st, ln, note in solo[b % len(solo)]:
                    t, d = t0 + st * step, ln * step
                    m = int((d + 0.03) * SR)
                    tt = np.arange(m) / SR
                    vib = 0.22 * np.sin(2 * np.pi * 5.8 * tt) * np.clip((tt - 0.12) * 5, 0, 1)
                    bend = -0.9 * np.exp(-tt * 45)
                    ph = np.cumsum(hz(note + vib + bend)) / SR
                    y = sum(np.sin(2 * np.pi * a * ph) / a for a in range(1, 9))
                    env = np.minimum(1, tt / 0.004) * np.exp(-tt * 1.2) * np.clip((d + 0.03 - tt) / 0.03, 0, 1)
                    add(lead, t, y * env)
        bar += cnt

    def amp(x, drive):
        x = fft_filter(x, chain(hp(110, 1), lp(5500, 1), peak(750, 1.6)))
        x = np.tanh(x * drive)
        x = np.tanh(x * 1.8 + 0.12) - np.tanh(0.12)
        return fft_filter(x, cab())

    gl, gr = amp(gl, 6.0), amp(gr, 5.4)
    lead = fft_filter(np.tanh(lead * 2.4), chain(hp(300), lp(5200, 2), peak(1500, 1.5)))
    d1, d2 = int(3 * step * SR), int(4 * step * SR)
    ll, lr = lead.copy(), lead.copy()
    ll[d1:] += 0.3 * lead[:-d1]
    lr[d2:] += 0.3 * lead[:-d2]
    bass = np.tanh(fft_filter(bass, chain(hp(38), lp(1500, 1), peak(90, 1.8))) * 2.2)
    bass = fft_filter(bass, lp(2600))
    # короткая «комната» для малого и соло
    ir_t = np.arange(int(0.7 * SR)) / SR
    mix = np.zeros((n, 2))
    size = 1 << int(np.ceil(np.log2(n + len(ir_t))))
    send = np.fft.rfft(snare_send * 0.5 + lead * 0.35, size)
    for ch, (g, l) in enumerate(((gl, ll), (gr, lr))):
        ir = rng.normal(size=len(ir_t)) * np.exp(-ir_t * 8)
        ir /= np.sqrt(np.sum(ir ** 2))
        wet = np.fft.irfft(send * np.fft.rfft(ir, size), size)[:n]
        other = gr if ch == 0 else gl
        mix[:, ch] = (g + other * 0.12) * 0.5 + bass * 0.42 + l * lead_vol + dr[:, ch] * 0.95 + wet * 0.35
    # компрессия шины
    lvl = np.sqrt(np.maximum(1e-9, fft_filter(np.mean(mix ** 2, axis=1), lp(6, 1))))
    mix *= (1 / np.maximum(1.0, (lvl / 0.32) ** 0.45))[:, None]
    # мастер-эквалайзер: меньше гнусавой середины, больше воздуха и низа
    for ch in (0, 1):
        mix[:, ch] = fft_filter(mix[:, ch], chain(peak(900, 0.62, 0.7), peak(75, 1.35), lambda f: 1 + 1.3 / (1 + (4200 / np.maximum(f, 1)) ** 3)))
    mix = np.tanh(mix * 0.95)
    # бесшовная петля: хвост переносится в начало
    L = int(body * SR)
    out = mix[:L].copy()
    out[: n - L] += mix[L:]
    write(name, out)


def bar_(pattern, notes):
    """'m' глушёная восьмая/шестнадцатая, 'C' открытый аккорд, '-' продолжение, '.' пауза"""
    out, i, ni = [], 0, 0
    while i < 16:
        c = pattern[i]
        if c in "mC":
            j = i + 1
            while j < 16 and pattern[j] == "-":
                j += 1
            out.append((i, j - i, notes[ni % len(notes)], "m" if c == "m" else "c"))
            ni += 1
            i = j
        else:
            i += 1
    return out


def mel(txt):
    """'0:2:76 2:2:79' -> [(шаг, длит, нота)]"""
    return [tuple(int(v) for v in p.split(":")) for p in txt.split()]


E, F, Fs, G, A, B, C, D = 40, 41, 42, 43, 45, 47, 48, 50

# 1. «Лавина» — панк-рок, ми минор
a_v = [bar_("m-m-C-m-m-C-m-m-", [E, E, G, E, E, A, E, E]), bar_("m-m-C-m-C---C---", [E, E, G, E, D, B]),
       bar_("m-m-C-m-m-C-m-m-", [E, E, G, E, E, A, E, E]), bar_("C---C---C-C-C---", [C, B, A, G, Fs])]
a_c = [bar_("C-C-C-C-C-C-C-C-", [E]), bar_("C-C-C-C-C-C-C-C-", [C]),
       bar_("C-C-C-C-C-C-C-C-", [G]), bar_("C-C-C-C-C-C-C-C-", [D])]
a_ch_l = [mel("0:4:71 4:2:74 6:6:76 12:4:79"), mel("0:6:79 6:4:76 10:6:72"),
          mel("0:4:71 4:4:74 8:6:79 14:2:81"), mel("0:6:78 6:4:74 10:6:69")]
a_solo = [mel("0:2:76 2:2:79 4:2:83 6:2:79 8:2:81 10:2:79 12:2:76 14:2:74"), mel("0:1:76 1:1:79 2:1:76 3:1:79 4:4:84 8:2:83 10:2:79 12:4:76"),
          mel("0:2:79 2:2:83 4:2:86 6:2:83 8:1:88 9:1:86 10:1:83 11:1:81 12:4:83"), mel("0:2:81 2:2:78 4:2:74 6:2:78 8:8:86"),
          mel("0:1:88 1:1:86 2:1:83 3:1:88 4:1:86 5:1:83 6:1:88 7:1:86 8:4:91 12:4:88"), mel("0:4:88 4:2:86 6:2:84 8:4:83 12:4:79"),
          mel("0:2:74 2:2:79 4:2:83 6:2:86 8:4:91 12:4:90"), mel("0:6:86 6:2:81 8:2:78 10:2:81 12:4:87")]
render("track1", 168, [(4, "stomp", a_v, None), (8, "punk", a_v, None), (8, "drive", a_c, a_ch_l), (8, "punk", a_v, None),
                       (8, "drive", a_c, a_ch_l), (4, "half", a_v, None), (8, "gallop", a_c, a_solo), (2, "build", a_c[2:], None),
                       (8, "drive", a_c, a_ch_l)])

# 2. «Свободное падение» — хард-рок грув, ля минор
b_v = [bar_("C---m-m-C-m-C---", [A, A, A, C, A, D]), bar_("C---m-m-C-C-m-m-", [A, A, A, G, E, E, G]),
       bar_("C---m-m-C-m-C---", [A, A, A, C, A, D]), bar_("C-C---C-C---C---", [51, D, C, A, G])]
b_c = [bar_("C-----C-----C---", [F, F, G]), bar_("C-----C-----C---", [A, A, G]),
       bar_("C-----C-----C---", [F, F, C]), bar_("C-----C---C-C-C-", [G, G, G, B, D])]
b_l = [mel("0:6:72 6:6:76 12:4:79"), mel("0:8:81 8:4:79 12:4:76"), mel("0:6:77 6:6:76 12:4:72"), mel("0:10:74 10:2:71 12:2:74 14:2:79")]
b_s = [mel("0:3:81 3:3:84 6:2:88 8:4:86 12:4:84"), mel("0:2:81 2:2:79 4:2:76 6:2:79 8:8:81"),
       mel("0:1:84 1:1:81 2:1:79 3:1:81 4:1:84 5:1:81 6:1:79 7:1:81 8:4:88 12:4:91"), mel("0:6:86 6:2:83 8:2:79 10:2:83 12:4:86")]
render("track2", 138, [(4, "stomp", b_v, None), (8, "rock", b_v, None), (8, "drive", b_c, b_l), (8, "rock", b_v, None),
                       (8, "drive", b_c, b_l), (8, "rock", b_v, b_s), (2, "build", b_c[2:], None), (8, "drive", b_c, b_l)])

# 3. «Чёрная трасса» — быстрый галоп, ре минор (drop D)
Dl, Fl, Gl, Al, Bb, C3 = 38, 41, 43, 45, 46, 48
c_v = [bar_("m-mmm-mmm-mmC---", [Dl] * 9 + [Fl]), bar_("m-mmm-mmC---C---", [Dl] * 6 + [Gl, 44]),
       bar_("m-mmm-mmm-mmC---", [Dl] * 9 + [Fl]), bar_("C-mmC-mmC---C---", [Bb, Bb, Bb, Al, Al, Al, Gl, Fl])]
c_c = [bar_("C-------C-mmC-mm", [Dl]), bar_("C-------C-mmC-mm", [Bb]), bar_("C-------C-mmC-mm", [Fl]), bar_("C-------C-mmC-mm", [C3])]
c_l = [mel("0:8:74 8:4:77 12:4:81"), mel("0:8:82 8:4:81 12:4:77"), mel("0:6:81 6:6:84 12:4:81"), mel("0:8:79 8:4:76 12:4:72")]
c_s = [mel(" ".join(f"{i}:1:{[74, 77, 81, 86][i % 4]}" for i in range(16))), mel(" ".join(f"{i}:1:{[74, 77, 82, 86][i % 4]}" for i in range(16))),
       mel(" ".join(f"{i}:1:{[77, 81, 84, 89][i % 4]}" for i in range(16))), mel("0:4:88 4:4:84 8:8:91"),
       mel("0:2:93 2:2:91 4:2:89 6:2:86 8:4:89 12:4:86"), mel("0:6:86 6:2:84 8:8:82"),
       mel("0:2:81 2:2:84 4:2:89 6:2:93 8:8:96"), mel("0:4:91 4:4:88 8:4:84 12:4:85")]
render("track3", 176, [(4, "stomp", c_v, None), (8, "gallop", c_v, None), (8, "drive", c_c, c_l), (8, "gallop", c_v, None),
                       (8, "drive", c_c, c_l), (4, "half", c_v, None), (8, "gallop", c_c, c_s), (2, "build", c_c[2:], None),
                       (8, "drive", c_c, c_l)])


# ---------------------------------------------------------------- эффекты
def T(d):
    return np.arange(int(d * SR)) / SR


def noise(d, curve):
    return fft_filter(rng.normal(size=int(d * SR)), curve)


def loop_noise(d, curve):
    """Шум с идеальной петлёй (фильтрация по кругу)."""
    n = int(d * SR)
    return np.fft.irfft(np.fft.rfft(rng.normal(size=n)) * curve(np.fft.rfftfreq(n, 1 / SR)), n)


write("wind", loop_noise(3.0, chain(hp(150, 1), lp(700, 1))), 0.7)
write("carve", loop_noise(2.0, chain(hp(1200, 1), lp(6500, 1))), 0.7)
write("rumble", loop_noise(3.0, chain(hp(28, 1), lp(130, 1))), 0.9)
t = T(0.3)
write("jump", noise(0.3, chain(hp(500), lp(5000))) * np.exp(-t * 14) * 0.7 + np.sin(2 * np.pi * (200 * t + 700 * t * t)) * np.exp(-t * 11), 0.6)
t = T(0.35)
write("land", np.sin(2 * np.pi * (70 * t)) * np.exp(-t * 16) + noise(0.35, chain(hp(700), lp(6000))) * np.exp(-t * 13) * 0.6, 0.8)
t = T(0.9)
write("crash", np.tanh(noise(0.9, chain(hp(80), lp(4500))) * np.exp(-t * 6) * 1.6 + np.sin(2 * np.pi * 55 * t) * np.exp(-t * 7) * 1.4
      + noise(0.9, chain(hp(1500), lp(8000))) * (np.exp(-np.abs(t - 0.22) * 40) + np.exp(-np.abs(t - 0.4) * 40))), 0.9)
t = T(0.32)
write("coin", (np.sin(2 * np.pi * 1318 * t) * (t < 0.07) + np.sin(2 * np.pi * 1976 * t) * (t >= 0.07)) * np.exp(-t * 9)
      + 0.25 * np.sin(2 * np.pi * 3952 * t) * np.exp(-t * 18), 0.5)
t = T(0.6)
write("boost", noise(0.6, chain(hp(400), lp(4000))) * np.sin(np.pi * t / 0.6) * 0.6 + np.tanh(3 * np.sin(2 * np.pi * (110 * t + 330 * t * t))) * np.exp(-t * 4) * 0.5, 0.6)
t = T(0.7)
write("trick", sum(np.where(t > i * 0.07, np.sin(2 * np.pi * hz(m) * t) * np.exp(-np.maximum(0, t - i * 0.07) * 7), 0) for i, m in enumerate([76, 80, 83, 88])), 0.55)
t = T(0.4)
write("gate", sum(np.sin(2 * np.pi * hz(m) * t) for m in (81, 88)) * np.exp(-t * 10), 0.45)
t = T(0.25)
write("snap", noise(0.25, chain(hp(1500), lp(9000))) * np.exp(-t * 40) + np.sin(2 * np.pi * 900 * t) * np.exp(-t * 35), 0.7)
t = T(0.18)
write("beep", np.tanh(2 * np.sin(2 * np.pi * 660 * t)) * np.exp(-t * 12), 0.5)
t = T(0.6)
write("go", np.tanh(2 * np.sin(2 * np.pi * 1320 * t)) * np.exp(-t * 6), 0.5)
t = T(1.6)
write("finish", sum(np.where(t > i * 0.13, np.tanh(2 * np.sin(2 * np.pi * hz(m) * t)) * np.exp(-np.maximum(0, t - i * 0.13) * 3), 0) for i, m in enumerate([64, 68, 71, 76, 80, 83])), 0.6)
