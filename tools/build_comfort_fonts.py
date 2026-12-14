"""
Compile open-source Arabic TTF/variable fonts (e.g. Tajawal Medium+Bold or
Cairo Medium+Bold) into GTA VI Scaleform GFx `DefineFont3` LAF1 packs with
distinct Medium body weight and Bold header/HUD weight.

Usage:
    python tools/build_comfort_fonts.py \
        --base-laf1 fonts/ar_font_ibm_plex.bin \
        --regular Tajawal-Medium.ttf \
        --bold Tajawal-Bold.ttf \
        --out fonts/ar_font_tajawal_comfort.bin \
        --scale 0.95

Requirements:
    pip install fonttools
"""

import argparse
import struct
import unicodedata

from fontTools.pens.cu2quPen import Cu2QuPen
from fontTools.pens.recordingPen import DecomposingRecordingPen, RecordingPen
from fontTools.pens.reverseContourPen import ReverseContourPen
from fontTools.pens.transformPen import TransformPen
from fontTools.ttLib import TTFont
from fontTools.varLib.instancer import instantiateVariableFont

BOLD_FONT_IDS = {6, 8, 9, 11, 13, 14, 16, 17}
PRES_TAG_MAP = {
    "<isolated>": "isol",
    "<initial>": "init",
    "<medial>": "medi",
    "<final>": "fina",
}


class BitWriter:
    def __init__(self):
        self.buf = bytearray()
        self.cur = 0
        self.nbits = 0

    def u(self, val, n):
        for i in range(n - 1, -1, -1):
            self.cur = (self.cur << 1) | ((val >> i) & 1)
            self.nbits += 1
            if self.nbits == 8:
                self.buf.append(self.cur)
                self.cur = 0
                self.nbits = 0

    def s(self, val, n):
        if val < 0:
            val = (1 << n) + val
        self.u(val, n)

    def align(self):
        if self.nbits:
            self.cur <<= 8 - self.nbits
            self.buf.append(self.cur)
            self.cur = 0
            self.nbits = 0

    def bytes(self):
        self.align()
        return bytes(self.buf)


def signed_bits(vals):
    m = 0
    for v in vals:
        b = 1 if v == 0 else (v.bit_length() + 1 if v > 0 else (-v - 1).bit_length() + 1)
        if b > m:
            m = b
    return m


def encode_rect(xmin, xmax, ymin, ymax):
    nb = signed_bits([xmin, xmax, ymin, ymax])
    bw = BitWriter()
    bw.u(nb, 5)
    bw.s(xmin, nb)
    bw.s(xmax, nb)
    bw.s(ymin, nb)
    bw.s(ymax, nb)
    return bw.bytes()


def build_gsub_maps(ttfont):
    feat_single = {"isol": {}, "init": {}, "medi": {}, "fina": {}}
    ligas = {}
    if "GSUB" not in ttfont:
        return feat_single, ligas
    gsub = ttfont["GSUB"].table
    if not gsub.FeatureList or not gsub.LookupList:
        return feat_single, ligas
    lookups = gsub.LookupList.Lookup
    for fr in gsub.FeatureList.FeatureRecord:
        tag = fr.FeatureTag
        for li in fr.Feature.LookupListIndex:
            lk = lookups[li]
            for st in lk.SubTable:
                if lk.LookupType == 1 and tag in feat_single:
                    for k, v in st.mapping.items():
                        feat_single[tag].setdefault(k, v)
                elif lk.LookupType == 4 and tag in ("rlig", "liga", "calt"):
                    for first_g, lig_list in st.ligatures.items():
                        for lig in lig_list:
                            ligas.setdefault((first_g,) + tuple(lig.Component), lig.LigGlyph)
                elif lk.LookupType == 7:
                    ext = st.ExtSubTable
                    if st.ExtensionLookupType == 1 and tag in feat_single:
                        for k, v in ext.mapping.items():
                            feat_single[tag].setdefault(k, v)
                    elif st.ExtensionLookupType == 4 and tag in ("rlig", "liga", "calt"):
                        for first_g, lig_list in ext.ligatures.items():
                            for lig in lig_list:
                                ligas.setdefault((first_g,) + tuple(lig.Component), lig.LigGlyph)
    return feat_single, ligas


def resolve_glyph_name(cp, cmap, feat_single, ligas):
    if cp in cmap:
        return cmap[cp]
    decomp = unicodedata.decomposition(chr(cp))
    if not decomp:
        return None
    parts = decomp.split()
    tag = PRES_TAG_MAP.get(parts[0])
    if not tag:
        return None
    base_cps = [int(x, 16) for x in parts[1:]]
    if len(base_cps) == 1:
        bg = cmap.get(base_cps[0])
        return feat_single[tag].get(bg, bg) if bg else None
    if len(base_cps) == 2:
        g1, g2 = cmap.get(base_cps[0]), cmap.get(base_cps[1])
        if not g1 or not g2:
            return None
        g1s = feat_single["init" if tag == "isol" else "medi"].get(g1, g1)
        g2s = feat_single["fina"].get(g2, g2)
        for cand in ((g1s, g2s), (g1, g2s), (g1, g2)):
            if cand in ligas:
                return ligas[cand]
        if (g1, g2) in ligas:
            return feat_single[tag].get(ligas[(g1, g2)], ligas[(g1, g2)])
    return None


def glyph_to_swf_shape(ttfont, glyph_name, scale):
    gset = ttfont.getGlyphSet()
    if glyph_name not in gset:
        return b"\x20\x00", (0, 0, 0, 0)
    decomp = DecomposingRecordingPen(gset)
    gset[glyph_name].draw(decomp)
    rec = RecordingPen()
    rev = ReverseContourPen(rec)
    qpen = Cu2QuPen(rev, max_err=1.0, reverse_direction=False)
    tpen = TransformPen(qpen, (scale, 0, 0, -scale, 0, 0))
    decomp.replay(tpen)

    bw = BitWriter()
    bw.u(2, 4)
    bw.u(0, 4)

    cx = cy = sx = sy = 0
    minx = miny = 10**9
    maxx = maxy = -(10**9)
    first_contour = True
    in_contour = False

    def touch(x, y):
        nonlocal minx, miny, maxx, maxy
        minx, maxx = min(minx, x), max(maxx, x)
        miny, maxy = min(miny, y), max(maxy, y)

    def emit_line(nx, ny):
        nonlocal cx, cy
        dx, dy = nx - cx, ny - cy
        if dx == 0 and dy == 0:
            return
        bw.u(1, 1)
        bw.u(1, 1)
        nb = max(2, signed_bits([dx, dy]))
        bw.u(nb - 2, 4)
        if dx != 0 and dy != 0:
            bw.u(1, 1)
            bw.s(dx, nb)
            bw.s(dy, nb)
        else:
            bw.u(0, 1)
            if dx == 0:
                bw.u(1, 1)
                bw.s(dy, nb)
            else:
                bw.u(0, 1)
                bw.s(dx, nb)
        cx, cy = nx, ny
        touch(cx, cy)

    def emit_qcurve(cpx, cpy, ax, ay):
        nonlocal cx, cy
        cdx, cdy = cpx - cx, cpy - cy
        adx, ady = ax - cpx, ay - cpy
        if cdx == 0 and cdy == 0 and adx == 0 and ady == 0:
            return
        bw.u(1, 1)
        bw.u(0, 1)
        nb = max(2, signed_bits([cdx, cdy, adx, ady]))
        bw.u(nb - 2, 4)
        bw.s(cdx, nb)
        bw.s(cdy, nb)
        bw.s(adx, nb)
        bw.s(ady, nb)
        cx, cy = ax, ay
        touch(cpx, cpy)
        touch(ax, ay)

    for op, args in rec.value:
        if op == "moveTo":
            nx, ny = round(args[0][0]), round(args[0][1])
            bw.u(0, 1)
            bw.u(0b01101 if first_contour else 0b00001, 5)
            mb = signed_bits([nx, ny])
            bw.u(mb, 5)
            bw.s(nx, mb)
            bw.s(ny, mb)
            if first_contour:
                bw.u(1, 2)
                first_contour = False
            cx = sx = nx
            cy = sy = ny
            in_contour = True
            touch(cx, cy)
        elif op == "lineTo":
            emit_line(round(args[0][0]), round(args[0][1]))
        elif op == "qCurveTo":
            pts = [(round(p[0]), round(p[1])) for p in args]
            if pts[-1] is None:
                continue
            for i in range(len(pts) - 1):
                cpx, cpy = pts[i]
                if i == len(pts) - 2:
                    ax, ay = pts[i + 1]
                else:
                    nx, ny = pts[i + 1]
                    ax, ay = (cpx + nx) // 2, (cpy + ny) // 2
                emit_qcurve(cpx, cpy, ax, ay)
        elif op == "closePath":
            if in_contour and (cx != sx or cy != sy):
                emit_line(sx, sy)
            in_contour = False

    bw.u(0, 6)
    return (bw.bytes(), (0, 0, 0, 0) if minx > maxx else (minx, maxx, miny, maxy))


def load_static_ttf(ttf_path, wght):
    tt = TTFont(ttf_path)
    if "fvar" in tt:
        axes = {a.axisTag: a for a in tt["fvar"].axes}
        loc = {}
        if "wght" in axes and wght is not None:
            loc["wght"] = wght
        if "slnt" in axes:
            loc["slnt"] = 0
        if "wdth" in axes:
            loc["wdth"] = 100
        if loc:
            tt = instantiateVariableFont(tt, loc, inplace=True)
    return tt


def rebuild_define_font3(body, reg_font, bold_font, scale_mult):
    fid, flags, lang, nlen = struct.unpack_from("<HBBB", body, 0)
    fname = body[5 : 5 + nlen]
    ng = struct.unpack_from("<H", body, 5 + nlen)[0]
    wide_off = bool(flags & 0x08)
    has_layout = bool(flags & 0x80)
    osz = 4 if wide_off else 2
    ost = 5 + nlen + 2
    offs = [struct.unpack_from("<I" if wide_off else "<H", body, ost + j * osz)[0] for j in range(ng + 1)]
    ct_pos = ost + offs[ng]
    codes = [struct.unpack_from("<H", body, ct_pos + j * 2)[0] for j in range(ng)]

    ar_indices = [j for j, c in enumerate(codes) if c >= 0x0600]
    if not ar_indices:
        return body

    shapes = [body[ost + offs[j] : ost + offs[j + 1]] for j in range(ng)]
    lpos = ct_pos + ng * 2
    asc, desc, lead = struct.unpack_from("<hhh", body, lpos)
    advs = [struct.unpack_from("<h", body, lpos + 6 + j * 2)[0] for j in range(ng)]

    bpos = lpos + 6 + ng * 2
    bounds = []
    for _ in range(ng):
        nb = body[bpos] >> 3
        rbytes = (5 + 4 * nb + 7) // 8
        bounds.append(body[bpos : bpos + rbytes])
        bpos += rbytes
    tail = body[bpos:]

    tt, cmap, feat_single, ligas, upm, hmtx = bold_font if fid in BOLD_FONT_IDS else reg_font
    scale = (20480.0 / upm) * scale_mult

    for j in ar_indices:
        gname = resolve_glyph_name(codes[j], cmap, feat_single, ligas)
        if not gname:
            continue
        sh_bytes, (xmin, xmax, ymin, ymax) = glyph_to_swf_shape(tt, gname, scale)
        adv_ttf, _ = hmtx[gname]
        shapes[j] = sh_bytes
        advs[j] = max(0, min(32767, round(adv_ttf * scale)))
        bounds[j] = encode_rect(xmin, xmax, ymin, ymax)

    total_shape_bytes = sum(len(s) for s in shapes)
    use_wide = wide_off or ((ng + 1) * 2 + total_shape_bytes > 65000)
    new_flags = (flags | 0x08) if use_wide else (flags & ~0x08)
    new_osz = 4 if use_wide else 2

    out = bytearray()
    out += struct.pack("<HBBB", fid, new_flags, lang, nlen)
    out += fname
    out += struct.pack("<H", ng)
    cur_off = (ng + 1) * new_osz
    for s in shapes:
        out += struct.pack("<I" if use_wide else "<H", cur_off)
        cur_off += len(s)
    out += struct.pack("<I" if use_wide else "<H", cur_off)
    for s in shapes:
        out += s
    for c in codes:
        out += struct.pack("<H", c)
    if has_layout:
        out += struct.pack("<hhh", asc, desc, lead)
        for a in advs:
            out += struct.pack("<h", a)
        for rb in bounds:
            out += rb
        out += tail
    return bytes(out)


def main():
    ap = argparse.ArgumentParser(description="Build a Medium+Bold Arabic LAF1 Scaleform GFx font pack from TTFs.")
    ap.add_argument("--base-laf1", required=True, help="Existing LAF1 font pack template (e.g. ar_font_ibm_plex.bin)")
    ap.add_argument("--regular", required=True, help="Regular/Medium TTF (or variable TTF) for body/phone/subtitles")
    ap.add_argument("--bold", required=True, help="Bold TTF (or same variable TTF) for headers/HUD prompts")
    ap.add_argument("--wght-reg", type=int, default=500, help="Variable font wght axis for regular (default: 500)")
    ap.add_argument("--wght-bold", type=int, default=700, help="Variable font wght axis for bold (default: 700)")
    ap.add_argument("--scale", type=float, default=0.95, help="Optical scale multiplier (default: 0.95)")
    ap.add_argument("--out", required=True, help="Output LAF1 .bin path")
    args = ap.parse_args()

    with open(args.base_laf1, "rb") as f:
        base_data = f.read()
    magic, ver, nchunks, gfx_len = struct.unpack_from("<4sIII", base_data, 0)
    if magic != b"LAF1" or ver != 1:
        raise SystemExit("Base file is not a valid LAF1 v1 pack")
    header_and_table = base_data[: 16 + nchunks * 16]
    gfx = base_data[16 + nchunks * 16 :]

    def prep(path, w):
        tt = load_static_ttf(path, w)
        return (tt, tt.getBestCmap(), *build_gsub_maps(tt), tt["head"].unitsPerEm, tt["hmtx"].metrics)

    reg_font = prep(args.regular, args.wght_reg)
    bold_font = prep(args.bold, args.wght_bold)

    nbits = gfx[8] >> 3
    hdr_end = 8 + (5 + 4 * nbits + 7) // 8 + 4
    pos = hdr_end
    rebuilt_tags = bytearray()
    while pos + 2 <= len(gfx):
        hdr = struct.unpack_from("<H", gfx, pos)[0]
        ttype, tlen = hdr >> 6, hdr & 0x3F
        pos += 2
        if tlen == 0x3F:
            tlen = struct.unpack_from("<I", gfx, pos)[0]
            pos += 4
        body = gfx[pos : pos + tlen]
        pos += tlen
        if ttype == 75:
            body = rebuild_define_font3(body, reg_font, bold_font, args.scale)
        if len(body) >= 0x3F:
            rebuilt_tags += struct.pack("<HI", (ttype << 6) | 0x3F, len(body))
        else:
            rebuilt_tags += struct.pack("<H", (ttype << 6) | len(body))
        rebuilt_tags += body
        if ttype == 0:
            break

    new_gfx = bytearray(gfx[:hdr_end]) + rebuilt_tags
    if len(new_gfx) > gfx_len:
        raise SystemExit(f"GFX size {len(new_gfx)} exceeds {gfx_len} bytes")
    used = len(new_gfx)
    new_gfx += b"\x00" * (gfx_len - used)

    with open(args.out, "wb") as f:
        f.write(header_and_table)
        f.write(new_gfx)
    print(f"BUILT {args.out}: used={used}/{gfx_len} bytes (free={gfx_len - used} B)")


if __name__ == "__main__":
    main()
