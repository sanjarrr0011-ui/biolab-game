"""Создаёт все звуки игры из шума и простых волн. Запуск: python3 tools/make_sounds.py"""
import numpy as np, wave, os
SR = 32000; rng = np.random.default_rng(7); OUT = os.path.join(os.path.dirname(__file__), '..', 'sounds')
T = lambda n: np.arange(int(SR * n)) / SR
def env(n, a=.006, p=3.0): t = T(n); return np.minimum(1, t / a) * np.exp(-p * t / n) * np.minimum(1, (n - t) / .01)
def tone(f0, f1, n, v=1., kind='sine', p=4.):
    t = T(n); ph = 2 * np.pi * np.cumsum(f0 * (f1 / f0) ** (t / n)) / SR
    w = {'sine': np.sin(ph), 'saw': 2 * ((ph / 2 / np.pi) % 1) - 1, 'square': np.sign(np.sin(ph)) * .7, 'tri': 2 * np.abs(2 * ((ph / 2 / np.pi) % 1) - 1) - 1}[kind]
    return w * env(n, p=p) * v
def noise(f0, f1, n, v=1., q=1., p=4.):  # шум, пропущенный через движущийся фильтр
    t = T(n); f = np.minimum(f0 * (f1 / f0) ** (t / n), SR / 6.5); x = rng.uniform(-1, 1, len(t)); lo = bp = 0.; y = np.empty(len(t)); g = 2 * np.sin(np.pi * f / SR); d = min(1 / q, 1.6)
    for i in range(len(t)): lo += g[i] * bp; hi = x[i] - lo - d * bp; bp += g[i] * hi; y[i] = bp
    return y / (np.abs(y).max() + 1e-9) * env(n, p=p) * v
def mix(*parts):
    n = max(int(SR * w) + len(s) for w, s in parts); o = np.zeros(n)
    for w, s in parts: i = int(SR * w); o[i:i + len(s)] += s
    return o
def room(x, n=.7, wet=.25):  # эхо комнаты
    ir = rng.normal(0, 1, int(SR * n)) * np.exp(-6 * T(n) / n); ir /= np.sqrt((ir ** 2).sum()); L = len(x) + len(ir); k = 1 << (L - 1).bit_length(); y = np.fft.irfft(np.fft.rfft(x, k) * np.fft.rfft(ir, k))[:L]; o = y * wet; o[:len(x)] += x; return o
def save(name, x, peak=.85, loop=False):
    if loop:  # склейка конца с началом без щелчка
        k = SR // 2; f = np.linspace(0, 1, k); x = np.concatenate([x[-k:] * np.sqrt(1 - f) + x[:k] * np.sqrt(f), x[k:-k]])
    x = np.tanh(x / (np.abs(x).max() + 1e-9) * 1.15); x = x / np.abs(x).max() * peak
    with wave.open(f'{OUT}/{name}.wav', 'wb') as w: w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR); w.writeframes((x * 32767).astype('<i2').tobytes())
R = rng.random
save('beep', tone(880, 880, .09, .6, 'square'), .35); save('deny', mix((0, tone(170, 130, .14, 1, 'square')), (.12, tone(140, 105, .16, 1, 'square'))), .35); save('click', noise(2600, 2000, .04, 1, 2), .5)
save('pick', mix((0, noise(900, 1600, .1, 1, 1.5)), (.02, tone(500, 640, .08, .3))), .45); save('plant', room(mix((0, noise(500, 200, .3)), (.14, noise(340, 160, .25, .7)))), .6)
save('pour', room(mix(*[(i * .055, tone(380 + R() * 500, 700 + R() * 500, .07, .5)) for i in range(11)], (0, noise(900, 1800, .6, .5, 3)))), .5); save('harvest', room(mix((0, noise(1600, 700, .15, .6)), (.05, tone(523, 523, .3, .5, 'tri')), (.15, tone(784, 784, .4, .5, 'tri')))), .5)
save('cash', room(mix((0, tone(660, 660, .2, .6, 'tri')), (.09, tone(880, 880, .2, .6, 'tri')), (.18, tone(1320, 1320, .5, .6, 'tri')), (0, noise(5000, 7000, .08, .4)))), .5); save('drain', room(mix((0, noise(900, 90, 1.3, 1, 1.5)), *[(.2 + i * .12, tone(220 - i * 14, 90, .12, .4)) for i in range(8)])), .7)
save('repair', room(mix(*[(i * .13, tone(1500 + R() * 500, 900, .09, .5, 'tri')) for i in range(4)], (.5, tone(240, 900, .4, .4, 'saw')))), .5); save('door', room(mix((0, noise(300, 130, .6, 1, 1.2)), (0, tone(90, 60, .5, .4, 'saw')), (.45, tone(75, 38, .35, 1.2)), (.45, noise(700, 200, .15, .7))), .9), .75)
save('locker', room(mix((0, tone(320, 210, .12, .5, 'tri')), (.02, noise(900, 400, .2)), (.22, tone(130, 80, .2, .8)), (.22, noise(1500, 500, .12, .7)))), .7); save('power_off', room(mix((0, tone(200, 22, 1.5, 1, 'saw', 2)), (0, noise(4000, 300, .25, 1.2))), 1.5), .8); save('power_on', room(mix((0, tone(80, 40, .12, 1.3)), (.1, tone(38, 100, 1, .7, 'saw', 1.5))), 1), .7)
save('alarm', mix(*[(i * .3, tone(640, 440, .25, .6, 'square', 1.5)) for i in range(3)]), .32); save('warn', tone(330, 300, .6, 1, 'tri'), .3); save('knock', room(mix((0, tone(150, 52, .22, 1.2)), (0, noise(2600, 900, .1, .6, 2)), (.01, tone(2300, 2250, .25, .12)))), .85)
save('breach', room(mix((0, tone(110, 26, .9, 1.6)), (0, noise(400, 90, .8, 1.2)), *[(R() ** 2 * .7, noise(3000 + R() * 2500, 2500, .08 + R() * .3, .7, 4)) for _ in range(30)], *[(R() * .9, tone(2500 + R() * 4500, 2400 + R() * 4000, .15 + R() * .3, .16)) for _ in range(26)]), 1.4, .35), .95)
save('gas', noise(1800, 700, 1.5, 1, .8, 2.5), .5); save('night', room(mix((0, tone(98, 46, 3.2, 1, 'saw', 2)), (0, tone(104, 49, 3.2, .8, 'saw', 2)), (0, tone(49, 33, 3.2, 1, 'sine', 1.5))), 2, .5), .7); save('squeak', mix((0, tone(1300, 2400, .09, 1, 'tri')), (.09, tone(2000, 1100, .13, .8, 'tri')), (.25, tone(1500, 2600, .08, .6, 'tri'))), .5)
save('skitter', mix(*[(i * .045 + R() * .01, noise(2500 + R() * 1500, 1600, .025, .5 + R() * .5, 2)) for i in range(9)]), .4); save('hiss', room(noise(4200, 1300, 1.1, 1, .9, 2.5)), .75)
t = T(1.25); gr = (1 + .7 * np.sign(np.sin(2 * np.pi * 27 * t))) * .5; save('roar', room(mix((0, (tone(165, 52, 1.25, 1, 'saw', 2) + tone(178, 47, 1.25, .8, 'saw', 2)) * gr), (0, noise(1100, 260, 1.25, 1.3, .9, 2)), (.02, tone(700, 260, .8, .4, 'saw', 3) * gr[:int(SR * .8)])), 1.2, .35), .95)
t = T(.55); sn = lambda: noise(900, 2100, .55, 1, 1.4, .6) * np.sin(np.pi * t / .55); save('sniff', mix((0, sn()), (.75, sn()), (1.5, sn() * 1.2), (2.4, noise(260, 120, .9, .8, 1.2, 1.5))), .75); save('gasp', mix((0, noise(800, 2400, .5, 1, 1.2, .5)), (.5, noise(1600, 500, .7, .8, 1.2, 2))), .7)
save('bang', room(mix((0, tone(85, 34, .4, 1.5)), (0, noise(420, 130, .25, 1.2)), (.02, tone(310, 290, .5, .2, 'tri'))), 1.1, .4), .95); save('hurt', room(mix((0, noise(1600, 200, .35, 1.2)), (0, tone(120, 38, .4, 1, 'saw')), (.05, noise(3500, 1500, .1, .7)))), .9); save('dead', room(mix((0, tone(180, 20, 3, 1, 'saw', 2)), (.3, tone(62, 30, .3, 1.2)), (1.3, tone(62, 28, .3, .9)), (2.6, tone(62, 26, .3, .5))), 2), .8)
save('freeze', room(mix(*[(i * .05, tone(1900 + R() * 2600, 1500 + R() * 1200, .4, .3)) for i in range(12)], (0, noise(5000, 2500, .6, .6))), 1), .6); save('trapset', room(noise(1400, 700, .13, 1, 2)), .6); save('trapped', room(mix((0, noise(2400, 600, .18, 1.2, 2)), (.0, tone(420, 400, .5, .4, 'tri')), (.2, tone(1800, 900, .4, .5, 'tri')), (.6, tone(2100, 1000, .3, .4, 'tri')))), .8)
for i in range(4): save(f'step{i}', mix((0, noise(240 + R() * 90, 100, .13, 1.2, 1)), (.01, noise(1800, 1000, .04, .22))), .5)
save('whisper', room(mix(*[(i * .16 + R() * .05, noise(1500 + R() * 2200, 1300 + R() * 2000, .1 + R() * .16, .6 + R() * .4, 2.5, 1.5)) for i in range(14)]), 1.6, .5), .5); save('note', noise(3000, 4600, .18, 1, .8), .3); save('dawn', room(mix(*[(i * .17, tone(f, f, 1.6, .5, 'tri')) for i, f in enumerate([262, 330, 392, 523])]), 1.8, .4), .45)
save('zero', room(mix((0, tone(55, 51, 4, 1, 'saw', 1.5)), (0, tone(82, 77, 4, .6, 'saw', 1.5)), (.6, tone(311, 293, 3, .15, 'sine', 1.5))), 2, .5), .7); save('fire', room(mix((0, noise(90, 900, 5, 1.4, .6, .8)), (0, tone(60, 24, 4, 1.4, 'sine', 2)), *[(R() * 4.5, noise(2500, 900, .05, .6 + R())) for _ in range(60)]), 1.5), .95); save('end', room(mix(*[(i * .5, tone(f, f * .99, 3, .5, 'tri', 2)) for i, f in enumerate([220, 207, 165, 110])]), 2, .5), .55)
save('beat', mix((0, tone(64, 36, .16, 1.2)), (.17, tone(54, 32, .16, .8))), .9); save('vent_start', tone(40, 150, 1.4, 1, 'saw', 1), .35); save('creak', room(mix((0, tone(140, 96, 1.6, .5, 'saw', 1.5) * (.5 + .5 * np.sin(2 * np.pi * 31 * T(1.6)))), (.4, tone(230, 170, 1.0, .25, 'tri', 2))), 2.2, .8), .4); save('drip', room(tone(900, 1700, .06, 1), 1.4, .7), .3)
def soft(x, a):  # простой глухой фильтр
    y = np.empty_like(x); s = 0.
    for i, v in enumerate(x): s += a * (v - s); y[i] = s
    return y
t = T(8.5); n = rng.uniform(-1, 1, len(t)); save('hum', np.sin(2 * np.pi * 50 * t) + .5 * np.sin(2 * np.pi * 100.2 * t) + .25 * np.sin(2 * np.pi * 150 * t) + soft(n, .03) * 1.5, .4, True)
saw = lambda f: 2 * ((f * t) % 1) - 1; save('dread', soft(saw(41) + saw(43.6) + .7 * saw(61.5) + .5 * saw(65.1), .035) * (1 + .4 * np.sin(2 * np.pi * t / 4.25)) + soft(n, .01) * 3, .7, True); save('mist', n - soft(n, .5), .5, True); save('vent', soft(n, .08) + .12 * np.sin(2 * np.pi * 92 * t), .6, True)
print(len(os.listdir(OUT)), 'звуков')
