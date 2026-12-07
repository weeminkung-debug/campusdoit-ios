#!/usr/bin/env python3
# 5번방 #138 ②: 스모크 화면 그림에서 상태 표시줄 자리 색을 읽어 기록(외부 모듈 없이 PNG 풀기)
# 쓰기: python3 tools/strip_color.py <이름> <그림.png> [그림2.png …]  → ::notice 줄 + 마지막 줄 STRIP_OK/STRIP_FAIL
import sys, zlib, struct
def load(path):
    b = open(path, 'rb').read(); assert b[:8] == b'\x89PNG\r\n\x1a\n', 'png'
    i = 8; idat = b''; w = h = bd = ct = 0
    while i < len(b):
        n, t = struct.unpack('>I4s', b[i:i+8]); d = b[i+8:i+8+n]; i += 12 + n
        if t == b'IHDR': w, h, bd, ct, _, _, il = struct.unpack('>IIBBBBB', d); assert bd == 8 and il == 0 and ct in (2, 6), (bd, ct, il)
        elif t == b'IDAT': idat += d
    bpp = 4 if ct == 6 else 3; raw = zlib.decompress(idat); st = w * bpp; rows = []; prev = bytearray(st); p = 0
    for _ in range(h):
        f = raw[p]; line = bytearray(raw[p+1:p+1+st]); p += 1 + st
        if f == 1:
            for x in range(bpp, st): line[x] = (line[x] + line[x-bpp]) & 255
        elif f == 2:
            for x in range(st): line[x] = (line[x] + prev[x]) & 255
        elif f == 3:
            for x in range(st): line[x] = (line[x] + (((line[x-bpp] if x >= bpp else 0) + prev[x]) >> 1)) & 255
        elif f == 4:
            for x in range(st):
                a = line[x-bpp] if x >= bpp else 0; bb = prev[x]; c = prev[x-bpp] if x >= bpp else 0
                pa = abs(bb - c); pb = abs(a - c); pc = abs(a + bb - 2*c)
                line[x] = (line[x] + (a if pa <= pb and pa <= pc else (bb if pb <= pc else c))) & 255
        rows.append(line); prev = line
    return w, h, bpp, rows
def px(im, x, y):
    w, h, bpp, rows = im; o = x * bpp; r = rows[y]; return (r[o], r[o+1], r[o+2])
hx = lambda c: '#%02X%02X%02X' % c
name = sys.argv[1]; ok_all = True
for path in sys.argv[2:]:
    try:
        im = load(path); w, h = im[0], im[1]
        xs = [int(w*0.30), int(w*0.38)]
        top = [px(im, x, y) for x in xs for y in (max(2, h//400), max(4, h//250))]          # 상태 표시줄 자리(글자·카메라 구멍을 피한 두 곳)
        col = max(set(top), key=top.count)
        prof = ' '.join('%d:%s' % (y, hx(px(im, xs[0], y))) for y in sorted({int(h*f) for f in (0.004, 0.012, 0.02, 0.03, 0.045, 0.06, 0.08, 0.10, 0.13)}))
        white = all(v >= 250 for v in col)
        ok = not white
        ok_all = ok_all and ok
        print('::notice title=statusbar-%s::%s %dx%d 맨 위 %s %s | 세로 줄 %s' % (name, path.split('/')[-1], w, h, hx(col), 'OK' if ok else '흰색', prof))
    except Exception as e:
        ok_all = False; print('::notice title=statusbar-%s::%s 못 읽음 %r' % (name, path, e))
print('STRIP_OK' if ok_all else 'STRIP_FAIL')
