"""Build LocalNVR app icon tiles from icon/source.png (pure Python, no PIL)."""
import math, os, struct, sys, zlib

HERE = os.path.dirname(os.path.abspath(__file__))

def read_png(path):
    data = open(path, 'rb').read()
    pos, idat, w = 8, b'', 0
    while pos < len(data):
        ln, typ = struct.unpack('>I4s', data[pos:pos + 8]); body = data[pos + 8:pos + 8 + ln]; pos += 12 + ln
        if typ == b'IHDR':
            w, h, depth, ctype, _, _, inter = struct.unpack('>IIBBBBB', body)
            assert depth == 8 and inter == 0, 'need 8-bit non-interlaced'
        elif typ == b'PLTE':
            pal = [body[i:i + 3] for i in range(0, len(body), 3)]
        elif typ == b'tRNS':
            trns = body
        elif typ == b'IDAT':
            idat += body
    ch = {6: 4, 2: 3, 0: 1, 4: 2, 3: 1}[ctype]
    raw = zlib.decompress(idat); stride = w * ch; rows = []; prev = bytearray(stride); i = 0
    for _ in range(h):
        f = raw[i]; line = bytearray(raw[i + 1:i + 1 + stride]); i += 1 + stride
        for x in range(stride):
            a = line[x - ch] if x >= ch else 0; b = prev[x]; c = prev[x - ch] if x >= ch else 0
            if f == 1: line[x] = (line[x] + a) & 255
            elif f == 2: line[x] = (line[x] + b) & 255
            elif f == 3: line[x] = (line[x] + (a + b) // 2) & 255
            elif f == 4:
                p = a + b - c; pa, pb, pc = abs(p - a), abs(p - b), abs(p - c)
                line[x] = (line[x] + (a if pa <= pb and pa <= pc else b if pb <= pc else c)) & 255
        rows.append(line); prev = line
    # coverage = opacity * darkness  (works for black-on-transparent or black-on-white)
    cov = []
    for line in rows:
        r = []
        for x in range(w):
            px = line[x * ch:(x + 1) * ch]
            if ctype == 3:
                idx = px[0]; rgb = pal[idx]; al = trns[idx] if 'trns' in dir() and idx < len(trns) else 255
                lum = sum(rgb) / 765
            elif ch >= 3:
                lum = (px[0] + px[1] + px[2]) / 765; al = px[3] if ch == 4 else 255
            else:
                lum = px[0] / 255; al = px[1] if ch == 2 else 255
            r.append(al / 255 * (1 - lum))
        cov.append(r)
    return w, h, cov

def write_png(path, w, h, rgba):
    raw = b''.join(b'\x00' + bytes(rgba[y * w * 4:(y + 1) * w * 4]) for y in range(h))
    def chunk(t, d): return struct.pack('>I', len(d)) + t + d + struct.pack('>I', zlib.crc32(t + d) & 0xffffffff)
    open(path, 'wb').write(b'\x89PNG\r\n\x1a\n' + chunk(b'IHDR', struct.pack('>IIBBBBB', w, h, 8, 6, 0, 0, 0))
                           + chunk(b'IDAT', zlib.compress(raw, 9)) + chunk(b'IEND', b''))

def cubic(t):
    t = abs(t)
    if t < 1: return 1.5 * t**3 - 2.5 * t**2 + 1
    if t < 2: return -0.5 * t**3 + 2.5 * t**2 - 4 * t + 2
    return 0.0

def sample(cov, w, h, fx, fy):
    ix, iy = math.floor(fx), math.floor(fy); s = 0.0
    for j in range(-1, 3):
        yy = min(max(iy + j, 0), h - 1); wy = cubic(fy - (iy + j))
        if not wy: continue
        row = cov[yy]
        for i in range(-1, 3):
            s += row[min(max(ix + i, 0), w - 1)] * wy * cubic(fx - (ix + i))
    return s

def blur(cov, w, h, sigma):
    k = [math.exp(-(i * i) / (2 * sigma * sigma)) for i in range(-3, 4)]; t = sum(k); k = [v / t for v in k]
    tmp = [[sum(cov[y][min(max(x + i, 0), w - 1)] * k[i + 3] for i in range(-3, 4)) for x in range(w)] for y in range(h)]
    return [[sum(tmp[min(max(y + i, 0), h - 1)][x] * k[i + 3] for i in range(-3, 4)) for x in range(w)] for y in range(h)]

def clamp(v): return 0 if v < 0 else 1 if v > 1 else v

def rr_cov(x, y, x0, y0, x1, y1, r):
    """antialiased coverage of a rounded rect (continuous-ish corners)."""
    cx = min(max(x, x0 + r), x1 - r); cy = min(max(y, y0 + r), y1 - r)
    d = math.hypot(x - cx, y - cy) - r
    if x0 + r <= x <= x1 - r or y0 + r <= y <= y1 - r:
        d = max(x0 - x, x - x1, y0 - y, y - y1)
    return clamp(0.5 - d)

def build(size, w, h, cov, bbox):
    S = size / 1024.0
    # macOS Big Sur+ grid: 824px tile centred in 1024 canvas, corner radius ~185
    t0, t1, rad = 100 * S, 924 * S, 185 * S
    bx0, by0, bx1, by1 = bbox
    gw, gh = bx1 - bx0, by1 - by0
    box = 560 * S                     # glyph fits within this square
    sc = box / max(gw, gh)
    ox = size / 2 - (bx0 + gw / 2) * sc
    oy = size / 2 - (by0 + gh / 2) * sc + 8 * S
    sharp = max(1.0, sc * 1.6)        # turn soft upscaled edges back into ~1px AA edges
    out = bytearray(size * size * 4)
    for y in range(size):
        py = y + 0.5
        for x in range(size):
            px = x + 0.5
            tile = rr_cov(px, py, t0, t0, t1, t1, rad)
            # soft drop shadow under the tile
            sh = rr_cov(px, py - 10 * S, t0 + 4 * S, t0 + 4 * S, t1 - 4 * S, t1 - 4 * S, rad) * 0.28
            if tile <= 0 and sh <= 0:
                continue
            # background: light gradient (white top -> cool grey bottom)
            g = (py - t0) / (t1 - t0)
            br, bg, bb = 250 - 32 * g, 251 - 29 * g, 253 - 24 * g
            # glyph
            c = 0.0
            if tile > 0:
                v = sample(cov, w, h, (px - ox) / sc - 0.5, (py - oy) / sc - 0.5)
                c = clamp((v - 0.5) * sharp + 0.5)
            fr, fg, fb = 22, 24, 28
            r = br + (fr - br) * c; gg = bg + (fg - bg) * c; b = bb + (fb - bb) * c
            # composite tile over shadow
            a = tile + sh * (1 - tile)
            if a <= 0:
                continue
            i = (y * size + x) * 4
            out[i] = int(r * tile / a + 0.5); out[i + 1] = int(gg * tile / a + 0.5); out[i + 2] = int(b * tile / a + 0.5)
            out[i + 3] = int(a * 255 + 0.5)
    return out

def main():
    w, h, cov = read_png(os.path.join(HERE, 'source.png'))
    cov = blur(cov, w, h, 0.85)   # smooth the 96px staircase before upscaling
    xs = [x for y in range(h) for x in range(w) if cov[y][x] > 0.5]
    ys = [y for y in range(h) for x in range(w) if cov[y][x] > 0.5]
    bbox = (min(xs), min(ys), max(xs) + 1, max(ys) + 1)
    iconset = os.path.join(HERE, 'LocalNVR.iconset'); os.makedirs(iconset, exist_ok=True)
    big = build(1024, w, h, cov, bbox)
    write_png(os.path.join(HERE, 'icon-1024.png'), 1024, 1024, big)
    for s in (16, 32, 64, 128, 256, 512):
        img = build(s, w, h, cov, bbox)
        write_png(os.path.join(HERE, 'icon-%d.png' % s), s, s, img)
    names = {16: ['icon_16x16'], 32: ['icon_16x16@2x', 'icon_32x32'], 64: ['icon_32x32@2x'],
             128: ['icon_128x128'], 256: ['icon_128x128@2x', 'icon_256x256'],
             512: ['icon_256x256@2x', 'icon_512x512'], 1024: ['icon_512x512@2x']}
    import shutil
    for s, ns in names.items():
        for n in ns:
            shutil.copy(os.path.join(HERE, 'icon-%d.png' % s), os.path.join(iconset, n + '.png'))
    print('ok', bbox)

main()
