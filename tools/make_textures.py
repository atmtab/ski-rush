"""Бесшовные текстуры для трипланарного шейдера (только numpy + Pillow).
Каналы: R,G — наклон (карта нормалей), B — яркость, A — затенение впадин.
Запуск: python tools/make_textures.py"""
import os
import numpy as np
from PIL import Image

N = 512
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "textures")
rng = np.random.default_rng(5)
V, U = np.mgrid[0:N, 0:N] / N
FY, FX = np.meshgrid(np.fft.fftfreq(N) * N, np.fft.fftfreq(N) * N, indexing="ij")


def norm(a):
    return (a - a.mean()) / (a.std() + 1e-9)


def spectral(beta, lo=1, hi=200, sx=1.0, sy=1.0):
    """Тайлящийся шум со спектром 1/f^beta; sx, sy вытягивают рисунок"""
    f = np.hypot(FX * sx, FY * sy)
    amp = np.where((f >= lo) & (f <= hi), np.maximum(f, 1e-6) ** -beta, 0)
    return norm(np.fft.ifft2(np.fft.fft2(rng.normal(size=(N, N))) * amp).real)


def save(name, h, bump, tone, tone_k):
    gx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * bump
    gy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * bump
    f = np.hypot(FX, FY)
    blur = np.fft.ifft2(np.fft.fft2(h) * np.exp(-(f / 14) ** 2)).real
    ao = np.clip(0.8 + (h - blur) * 0.22, 0.25, 1)
    ch = [np.clip(0.5 - gx, 0, 1), np.clip(0.5 - gy, 0, 1), np.clip(0.5 + tone * tone_k, 0, 1), ao]
    Image.fromarray((np.dstack(ch) * 255).astype("uint8"), "RGBA").save(os.path.join(OUT, name + ".png"))
    print(name, "наклон", round(float(np.hypot(gx, gy).mean()), 3))


# снег: мягкие наддувы, вытянутые ветром, и зерно
soft = spectral(1.7, 2, 40, 1.0, 2.2)
save("snow", soft + 0.10 * spectral(0.4, 40, 200), 0.55, 0.7 * soft + 0.5 * spectral(0.3, 30, 200), 0.10)
# песок: рябь с изгибами (целое число волн — без швов)
warp = spectral(2.0, 1, 12)
rip = np.sin(2 * np.pi * (18 * V + 0.34 * warp))
rip = np.where(rip > 0, np.abs(rip) ** 0.7, -np.abs(rip) ** 1.3)
save("sand", rip * 0.9 + 0.12 * spectral(0.3, 50, 220), 0.5, rip * 0.6 + 0.4 * spectral(0.4, 20, 220), 0.12)
# пепел: комковатый шлак
clod = np.abs(spectral(1.0, 6, 60))
save("ash", norm(-clod) * 0.9 + 0.2 * spectral(0.4, 50, 220), 0.32, norm(-clod) * 0.6 + 0.5 * spectral(0.5, 10, 220), 0.14)
# лёд: гладкий, с паутиной трещин
web = np.minimum(np.abs(spectral(1.6, 2, 24)), np.abs(spectral(1.6, 2, 24)))
web = np.exp(-(web / 0.035) ** 2)
save("ice", 0.8 * spectral(2.0, 2, 30) + 0.5 * web, 0.8, 0.35 * spectral(1.4, 1, 60) + 2.6 * web, 0.16)
# скала: пласты, гребни и трещины
ridge = norm(1 - np.abs(spectral(1.5, 2, 90)))
layer = V * 9 + 0.33 * spectral(2.1, 1, 14)
fr = layer - np.floor(layer)
strata = norm(np.minimum(fr / 0.8, (1 - fr) / 0.2))
crack = np.abs(spectral(1.3, 3, 45))
crack = -np.exp(-(crack / 0.05) ** 2)
rock = 0.6 * ridge + 0.55 * strata + 1.1 * crack + 0.2 * spectral(0.6, 30, 200)
save("rock", rock, 0.34, 0.5 * strata + 0.5 * ridge + 1.2 * crack, 0.16)


# ------------------------------------------------------------ материалы предметов (слои Texture2DArray)
def saw(x):
    return np.abs((x % 1.0) * 2 - 1)


# ткань: полотняное плетение, армирующая сетка рипстоп и мягкие заломы
warp_t = np.sin(2 * np.pi * 64 * U) ** 2 * (np.sin(2 * np.pi * 32 * V) > 0)
weft_t = np.sin(2 * np.pi * 64 * V) ** 2 * (np.sin(2 * np.pi * 32 * U) > 0)
grid = np.maximum(np.exp(-((saw(U * 8) - 1) / 0.05) ** 2), np.exp(-((saw(V * 8) - 1) / 0.05) ** 2))
fold = spectral(2.0, 1, 10)
save("m_fabric", 0.25 * norm(warp_t + weft_t) + 0.5 * grid + 1.3 * fold, 0.30, 0.35 * norm(warp_t + weft_t) + 0.6 * grid + 0.7 * fold, 0.08)
# кора: вертикальные борозды и чешуйки
fis = np.abs(spectral(1.1, 3, 80, 0.8, 3.6))
plates = -np.exp(-(fis / 0.22) ** 2)
save("m_bark", 1.1 * plates + 0.45 * spectral(0.8, 10, 200, 1, 2), 0.40, 1.2 * plates + 0.5 * spectral(0.9, 4, 200, 1, 3) + 0.7, 0.17)
# дерево: волокно вдоль V, поры, стыки
gr = np.sin(2 * np.pi * (14 * U + 0.55 * spectral(2.0, 1, 7, 1, 4)))
save("m_wood", 0.5 * gr + 0.55 * spectral(0.5, 20, 220, 1, 14), 0.22, 0.8 * gr + 0.9 * spectral(0.6, 8, 220, 1, 12), 0.10)
# металл: шлифовка и царапины
brush = spectral(0.2, 10, 240, 1, 18)
scr = np.exp(-(np.abs(spectral(1.8, 2, 20)) / 0.012) ** 2)
save("m_metal", 0.5 * brush - 1.2 * scr, 0.10, 0.6 * brush + 1.4 * scr + 0.7 * spectral(1.5, 1, 20), 0.09)
# краска и пластик: шагрень, потёртости
scr2 = np.exp(-(np.abs(spectral(1.7, 2, 26)) / 0.010) ** 2)
save("m_paint", spectral(0.6, 20, 60) * 0.5 - scr2, 0.07, -0.9 * np.maximum(spectral(1.4, 2, 60) - 0.9, 0) + 1.0 * scr2 + 0.35 * spectral(1.5, 1, 10), 0.13)
# резина, кожа
leather = -np.exp(-(np.abs(spectral(0.7, 20, 90)) / 0.35) ** 2)
save("m_rubber", leather, 0.30, leather + 0.6 * spectral(1.3, 2, 30), 0.08)
# ржавая сталь
blot = np.clip(spectral(1.6, 2, 60), -0.4, 2)
save("m_rust", 0.8 * blot + 0.5 * spectral(0.5, 30, 220), 0.26, 1.0 * blot + 0.5 * spectral(0.7, 10, 220), 0.15)
# вязка: косички
kx = (U * 24) % 1.0
ky = (V * 24 + np.where(kx < 0.5, kx, 1 - kx) * 1.3) % 1.0
st = np.sin(np.pi * ky) ** 0.7 * np.sin(np.pi * ((kx * 2) % 1.0)) ** 0.6
save("m_knit", 1.6 * norm(st) + 0.3 * spectral(0.5, 40, 220), 0.17, norm(st) + 0.4 * spectral(0.6, 5, 200), 0.15)

# ------------------------------------------------------------ вырезные текстуры: хвоя, листва, сетка
# R — яркость, G — снег, B — древесина, A — прозрачность. Цвет задаёт модель.
from PIL import ImageDraw, ImageFilter
S = 1024
rd = np.random.default_rng(12)


class Sheet:
    def __init__(self):
        self.im = {k: Image.new("L", (S, S), 135 if k == "tone" else 0) for k in ("tone", "snow", "wood", "a")}
        self.d = {k: ImageDraw.Draw(v) for k, v in self.im.items()}

    def line(self, p, q, w, tone, wood=0):
        for k, v in (("tone", tone), ("wood", wood), ("snow", 0), ("a", 255)):
            self.d[k].line([tuple(p), tuple(q)], fill=int(v), width=int(w))

    def blob(self, p, r, tone):
        n = 11
        an = np.linspace(0, 2 * np.pi, n, endpoint=False)
        rr = r * rd.uniform(0.7, 1.2, n)
        poly = [(p[0] + np.cos(t) * q * 1.25, p[1] + np.sin(t) * q) for t, q in zip(an, rr)]
        for k, v in (("tone", tone), ("wood", 0), ("snow", 255), ("a", 255)):
            self.d[k].polygon(poly, fill=int(v))

    def out(self):
        return np.dstack([np.asarray(self.im[k].resize((512, 512), Image.LANCZOS)) for k in ("tone", "snow", "wood", "a")])


def needles(sh, p, q, ln, step, spread, tone):
    p, q = np.array(p, float), np.array(q, float)
    n = max(2, int(np.hypot(*(q - p)) / step))
    ax = (q - p) / (np.hypot(*(q - p)) + 1e-6)
    nr = np.array([-ax[1], ax[0]])
    for i in range(n):
        t = i / (n - 1)
        c = p + (q - p) * t
        for sd in (-1, 1):
            a = spread * rd.uniform(0.75, 1.25)
            v = ax * np.cos(a) + nr * sd * np.sin(a)
            sh.line(c, c + v * ln * rd.uniform(0.7, 1.15) * (1 - 0.35 * t), rd.choice([3, 4, 5]), np.clip(tone + rd.normal(0, 30) + 22 * t, 40, 245))


def branch(tufts, snow_k):
    sh = Sheet()
    root, tip = np.array([S / 2, S - 4.0]), np.array([S / 2, 24.0])
    twigs = []
    n = 15
    for i in range(n):
        t = 0.05 + 0.86 * i / n
        c = root + (tip - root) * t
        for sd in (-1, 1):
            ln = 430 * (1 - t) ** 0.72 * min(1, 0.55 + t * 2.2) * rd.uniform(0.82, 1.1) + 34
            a = rd.uniform(0.80, 1.02)
            e = c + np.array([sd * np.sin(a), -np.cos(a)]) * ln
            e[0] = np.clip(e[0], 26, S - 26)
            twigs.append((c, e, ln))
    rd.shuffle(twigs)
    for c, e, ln in twigs:
        sh.line(c, e, 5, 90, 255)
        for k in range(int(ln / 80)):                 # боковые побеги
            m = c + (e - c) * rd.uniform(0.25, 0.85)
            sd = rd.choice([-1, 1])
            ax = (e - c) / ln
            v = ax * 0.75 + np.array([-ax[1], ax[0]]) * sd * 0.66
            f = np.clip(m + v * ln * 0.3, 20, S - 20)
            if not tufts:
                needles(sh, m, f, 34, 5, 0.75, 110)
        if tufts:                                     # лиственница: пучки
            for k in range(int(ln / 26)):
                m = c + (e - c) * (k + 0.6) / (ln / 26)
                for j in range(17):
                    an = rd.uniform(0, 2 * np.pi)
                    sh.line(m, m + np.array([np.cos(an), np.sin(an)]) * rd.uniform(18, 40), 4, np.clip(150 + rd.normal(0, 38), 50, 250))
        else:
            needles(sh, c, e, 42, 5, 0.72, 118)
    sh.line(root, tip, 11, 80, 255)
    needles(sh, root + (tip - root) * 0.3, tip, 44, 6, 0.6, 130)
    for c, e, ln in twigs:                            # снег лежит вдоль побегов рваными полосами
        ax = (e - c) / ln
        k = rd.uniform(10, 40)
        while k < ln:
            run = rd.uniform(20, 110)
            if rd.random() < snow_k * 1.7:
                w = rd.uniform(6, 17)
                for m in np.arange(k, min(k + run, ln), 5.0):
                    w = np.clip(w + rd.normal(0, 2.2), 3, 21)
                    sh.blob(c + ax * m + rd.normal(0, 3.0, 2), w * (1 - 0.4 * m / ln), rd.uniform(200, 250))
            k += run + rd.uniform(6, 40)
    return sh.out()


def leaves():
    sh = Sheet()
    root = np.array([S / 2, S - 4.0])
    pts = []
    for i in range(13):
        a = rd.uniform(-1.0, 1.0)
        e = root + np.array([np.sin(a), -np.cos(a)]) * rd.uniform(450, 930)
        e = np.clip(e, 60, S - 60)
        sh.line(root, e, 6, 80, 255)
        pts += [root + (e - root) * rd.uniform(0.25, 1.0) for _ in range(20)]
    for p in pts:
        c = np.clip(p + rd.normal(0, 38, 2), 45, S - 45)
        a, r, w = rd.uniform(0, 2 * np.pi), rd.uniform(26, 44), rd.uniform(0.45, 0.8)
        ax, nr = np.array([np.cos(a), np.sin(a)]), np.array([-np.sin(a), np.cos(a)])
        poly = [tuple(c + ax * r * x + nr * r * w * y) for x, y in ((-1, 0), (-0.45, 0.75), (0.15, 0.72), (1.15, 0), (0.15, -0.72), (-0.45, -0.75))]
        tone = np.clip(150 + rd.normal(0, 42), 55, 250)
        for k, v in (("tone", tone), ("snow", 0), ("wood", 0), ("a", 255)):
            sh.d[k].polygon(poly, fill=int(v))
        sh.line(c - ax * r, c + ax * r, 2, tone * 0.7)
    return sh.out()


def net():
    x, y = np.meshgrid(np.arange(512) / 512, np.arange(512) / 512)
    d = np.minimum(saw((x + y) * 8), saw((x - y) * 8))
    a = np.clip((0.20 - d) / 0.06, 0, 1)
    hem = np.clip((0.035 - np.minimum(y - 0.004, 0.996 - y)) / 0.01, 0, 1)
    a = np.maximum(a, hem)
    tone = np.clip(150 + 40 * np.cos((x + y) * 512) + rd.normal(0, 14, x.shape) - 40 * hem, 0, 255)
    return np.dstack([tone, 0 * x, 0 * x, a * 255]).astype("uint8")


sheet = np.vstack([np.hstack([branch(False, 0.34), branch(True, 0.05)]), np.hstack([leaves(), net()])])
Image.fromarray(sheet.astype("uint8"), "RGBA").save(os.path.join(OUT, "cards.png"))
print("cards", sheet.shape)
