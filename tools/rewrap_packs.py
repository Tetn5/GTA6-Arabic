"""
Re-wrap `ar_strings_packed.bin` (LAR1) to fix narrow-container RTL overflow on
in-game phone messages & top-left help tips, propagate inline bold/color tags
(`~b~...~b~`, `~o~/~e~/~r~/~g~/~y~...~s~`) safely across line breaks, re-balance
subtitles, and generate a pure dialogue-only `ar_subtitles_only.bin` pack.

Usage:
    python tools/rewrap_packs.py \
        --input ar_strings_packed.bin \
        --data-tables path/to/extracted/data_american_final \
        --story-tables path/to/extracted/story000_american_final \
        --out-full out/ar_strings_packed.bin \
        --out-subs out/ar_subtitles_only.bin

Requirements:
    pip install arabic-reshaper python-bidi
"""

import argparse
import concurrent.futures
import glob
import json
import os
import re
import struct
import unicodedata

import arabic_reshaper
from bidi.algorithm import get_display

KNOWN_UI_TABLES = {
    "0691181643bace08.zldbmt.json",  # global (UI, phone SMS, help tips, emails, news)
    "5a40a3009664d604.zldbmt.json",  # social / Snapmatic / web
    "48c45351bdecd5b7.zldbmt.json",  # phone social / contacts
    "6f8b837490cf9fb5.zldbmt.json",  # story phone / social
    "78e15e94a3da6455.zldbmt.json",  # vehicle parts/mods
    "464d680849abc702.zldbmt.json",  # colors / clothing finishes
    "b45c3b6ff744ce46.zldbmt.json",  # radio song titles / episodes
    "5d9e90b6d1695111.zldbmt.json",  # clothing / shop categories
    "afc6c2d1dc907fec.zldbmt.json",  # hairstyles / barber
    "5cc2b01908233324.zldbmt.json",  # HUD / camera prompts
    "c11ebd63d0a3bdd6.zldbmt.json",  # weapon names
}

# Matches all RAGE tags including long ~INPUT_...|PromptId=...~ tags (up to 220 chars)
TAG_RE = re.compile(r"~[^~\n]{1,220}~|%\d*\.?\d*[sdifuxX%]|\{[A-Za-z0-9_]+\}")
SL_SPLIT_RE = re.compile(r"(~sl:[^~]+~)")
COLOR_OPEN_SET = {
    "~o~", "~e~", "~r~", "~g~", "~y~", "~w~", "~p~", "~u~", "~c~", "~m~",
    "~t~", "~q~", "~d~", "~v~", "~h~", "~l~", "~f~",
}
ENDINGS = (".", "!", "?", '"', "'", "…")

RESHAPER = arabic_reshaper.ArabicReshaper(
    {
        "delete_harakat": False,
        "support_ligatures": True,
    }
)


def joaat(s: str) -> int:
    h = 0
    for b in s.lower().encode("utf-8"):
        h = (h + b) & 0xFFFFFFFF
        h = (h + (h << 10)) & 0xFFFFFFFF
        h ^= h >> 6
    h = (h + (h << 3)) & 0xFFFFFFFF
    h ^= h >> 11
    h = (h + (h << 15)) & 0xFFFFFFFF
    return h


def parse_label_hash(k: str) -> int:
    if k.startswith("0x") or k.startswith("0X"):
        return int(k, 16)
    return joaat(k)


def has_arabic(s: str) -> bool:
    for ch in s:
        cp = ord(ch)
        if (0x0600 <= cp <= 0x06FF) or (0xFB50 <= cp <= 0xFDFF) or (0xFE70 <= cp <= 0xFEFF):
            return True
    return False


def unshape_pres(s: str) -> str:
    out = []
    for ch in s:
        cp = ord(ch)
        if (0xFB50 <= cp <= 0xFDFF) or (0xFE70 <= cp <= 0xFEFF):
            out.append(unicodedata.normalize("NFKC", ch))
        else:
            out.append(ch)
    return "".join(out)


def is_color_open(tag: str) -> bool:
    return tag in COLOR_OPEN_SET or tag.startswith("~HC_")


def swap_inverted_color_pairs(s: str) -> str:
    """Ensure paired `~<color>~` always precedes `~s~` in left-to-right order."""
    tokens = []
    last = 0
    for m in TAG_RE.finditer(s):
        if m.start() > last:
            tokens.append(("text", s[last : m.start()]))
        tokens.append(("tag", m.group(0)))
        last = m.end()
    if last < len(s):
        tokens.append(("text", s[last:]))

    i = 0
    while i < len(tokens):
        if tokens[i] == ("tag", "~s~"):
            j = i + 1
            while j < len(tokens):
                if tokens[j][0] == "tag":
                    if tokens[j][1] == "~s~":
                        break
                    if is_color_open(tokens[j][1]):
                        tokens[i], tokens[j] = tokens[j], tokens[i]
                        i = j
                        break
                j += 1
        i += 1
    return "".join(val for _, val in tokens)


def visual_to_logical_line(vis_line: str) -> str:
    tags = []

    def repl(m):
        idx = len(tags)
        tags.append(m.group(0))
        return f"QTAG{idx}Q"

    masked = TAG_RE.sub(repl, vis_line)
    log = get_display(masked, base_dir="R")
    log = unshape_pres(log)
    for idx, t in enumerate(tags):
        log = log.replace(f"QTAG{idx}Q", t)
    return swap_inverted_color_pairs(log)


def logical_to_visual_line(log_line: str) -> str:
    tags = []

    def repl(m):
        idx = len(tags)
        tags.append(m.group(0))
        return f"QTAG{idx}Q"

    masked = TAG_RE.sub(repl, log_line)
    shaped = RESHAPER.reshape(masked)
    vis = get_display(shaped, base_dir="R")
    for idx, t in enumerate(tags):
        vis = vis.replace(f"QTAG{idx}Q", t)
    return swap_inverted_color_pairs(vis)


def tag_visual_width(tag: str) -> float:
    if tag.startswith("~INPUT"):
        return 4.0
    if tag.startswith("~BLIP_"):
        return 2.3
    if tag.startswith(("~1~", "~2~", "~a~", "%")):
        return 3.0
    return 0.0


def visual_width(token: str) -> float:
    w = 0.0
    last = 0
    for m in TAG_RE.finditer(token):
        for ch in token[last : m.start()]:
            if ch in "اإأآلًٌٍَُِّْـ.,!|:;'\"":
                w += 0.65
            elif ch in "شسصضطظ":
                w += 1.25
            elif ch.isascii() and ch.isupper():
                w += 1.15
            else:
                w += 1.0
        w += tag_visual_width(m.group(0))
        last = m.end()
    for ch in token[last:]:
        if ch in "اإأآلًٌٍَُِّْـ.,!|:;'\"":
            w += 0.65
        elif ch in "شسصضطظ":
            w += 1.25
        elif ch.isascii() and ch.isupper():
            w += 1.15
        else:
            w += 1.0
    return w


def tokenize_preserving_tags(para: str) -> list[str]:
    tokens = []
    cur = []
    i = 0
    n = len(para)
    while i < n:
        if para[i] == "~":
            end = para.find("~", i + 1)
            if end != -1 and (end - i) <= 220:
                cur.append(para[i : end + 1])
                i = end + 1
                continue
        if para[i] == " ":
            if cur:
                tokens.append("".join(cur))
                cur = []
            i += 1
        else:
            cur.append(para[i])
            i += 1
    if cur:
        tokens.append("".join(cur))
    return tokens


def merge_sticky_tokens(words: list[str]) -> list[str]:
    out = []
    i = 0
    while i < len(words):
        w = words[i]
        bare = TAG_RE.sub("", w)
        if bare in ("لـ", "ل", "و", "ب", "ف", "ك") and i + 1 < len(words):
            out.append(f"{w} {words[i + 1]}")
            i += 2
        else:
            out.append(w)
            i += 1
    return out


def propagate_inline_tags(lines: list[str]) -> list[str]:
    bold = False
    active_color: str | None = None
    out = []
    for line in lines:
        prefix = ""
        if active_color:
            prefix += active_color
        if bold:
            prefix += "~b~"

        for m in TAG_RE.finditer(line):
            t = m.group(0)
            if t == "~b~":
                bold = not bold
            elif t == "~s~":
                active_color = None
            elif is_color_open(t):
                active_color = t

        suffix = ""
        if bold:
            suffix += "~b~"
        if active_color:
            suffix += "~s~"

        out.append(prefix + line + suffix)
    return out


def balanced_wrap(para: str, max_w: float) -> list[str]:
    raw_words = tokenize_preserving_tags(para)
    if not raw_words:
        return [""]
    words = merge_sticky_tokens(raw_words)
    widths = [visual_width(w) for w in words]
    total_w = sum(widths) + 0.7 * max(0, len(words) - 1)
    if total_w <= max_w:
        return [" ".join(words)]

    n = len(words)
    inf = 1e18
    dp = [inf] * (n + 1)
    nxt = [n] * (n + 1)
    dp[n] = 0.0

    for i in range(n - 1, -1, -1):
        line_w = 0.0
        for j in range(i, n):
            line_w += widths[j] + (0.7 if j > i else 0.0)
            if j > i and line_w > max_w:
                break
            if j == n - 1:
                cost = 0.0 if (j > i or line_w >= max_w * 0.4) else 40.0
            else:
                slack = max(0.0, max_w - line_w)
                cost = slack * slack
            cand = cost + dp[j + 1]
            if cand < dp[i]:
                dp[i] = cand
                nxt[i] = j + 1

    lines = []
    i = 0
    while i < n:
        j = nxt[i]
        lines.append(" ".join(words[i:j]))
        i = j
    return propagate_inline_tags(lines)


def rewrap_plain_arabic(ar_vis: str, max_w: float) -> str:
    paras = ar_vis.split("~n~~n~")
    rebuilt = []
    for para in paras:
        if not para.strip():
            rebuilt.append("")
            continue
        log_lines = [visual_to_logical_line(l) for l in para.split("~n~")]
        joined = re.sub(r"  +", " ", " ".join(l.strip() for l in log_lines if l.strip()))
        joined = joined.replace("~b~~b~", "")
        wrapped = balanced_wrap(joined, max_w)
        rebuilt.append("~n~".join(logical_to_visual_line(wl) for wl in wrapped))
    return "~n~~n~".join(rebuilt)


def rewrap_arabic_entry(ar_vis: str, max_w: float, en_orig: str | None) -> str:
    if not has_arabic(ar_vis) or "\n" in ar_vis:
        return ar_vis
    if "~sl:" in ar_vis:
        parts = SL_SPLIT_RE.split(ar_vis)
        return "".join(
            part if (not part or part.startswith("~sl:")) else rewrap_plain_arabic(part, max_w)
            for part in parts
        )
    if en_orig and "~n~" in en_orig and "~n~~n~" not in en_orig:
        out_lines = []
        for vl in ar_vis.split("~n~"):
            if not vl.strip():
                out_lines.append("")
                continue
            log = visual_to_logical_line(vl)
            for wl in balanced_wrap(log, max_w):
                out_lines.append(logical_to_visual_line(wl))
        return "~n~".join(out_lines)
    return rewrap_plain_arabic(ar_vis, max_w)


def _process_batch(batch):
    out = []
    changed = 0
    for h, raw_bytes, max_w, en_orig in batch:
        s = raw_bytes.decode("utf-8", errors="replace")
        if ("~n~" in s or len(s) > int(max_w)) and has_arabic(s):
            new_s = rewrap_arabic_entry(s, max_w=max_w, en_orig=en_orig)
            if new_s != s:
                changed += 1
                raw_bytes = new_s.encode("utf-8")
        out.append((h, raw_bytes))
    return out, changed


def write_lar1(path: str, entries: list[tuple[int, bytes]], shape_rtl: bool = True):
    os.makedirs(os.path.dirname(os.path.abspath(path)), exist_ok=True)
    entries.sort(key=lambda x: x[0])
    index = bytearray()
    blob = bytearray()
    for h, b in entries:
        index += struct.pack("<III", h, len(blob), len(b))
        blob += b
        blob.append(0)
    hdr = struct.pack("<4sIII", b"LAR1", 1, len(entries), 1 if shape_rtl else 0)
    with open(path, "wb") as f:
        f.write(hdr)
        f.write(index)
        f.write(blob)
    print(f"WROTE {path}: {len(entries):,} entries, {os.path.getsize(path):,} bytes")


def main():
    ap = argparse.ArgumentParser(description="Fix phone/help-tip RTL wrapping and build subtitles-only LAR1 pack.")
    ap.add_argument("--input", required=True, help="Input ar_strings_packed.bin (LAR1)")
    ap.add_argument("--data-tables", required=True, help="Directory of JSON tables converted from data.rpf/data/lang/american_final.rpf")
    ap.add_argument("--story-tables", required=True, help="Directory of JSON tables converted from story000.rpf English lang archive")
    ap.add_argument("--out-full", required=True, help="Output path for re-wrapped full ar_strings_packed.bin")
    ap.add_argument("--out-subs", help="Optional output path for pure dialogue ar_subtitles_only.bin")
    ap.add_argument("--ui-width", type=float, default=21.5, help="Visual width limit for phone/help-tip/UI prose (default: 21.5)")
    ap.add_argument("--sub-width", type=float, default=48.0, help="Visual width limit for subtitles (default: 48.0)")
    args = ap.parse_args()

    ui_hashes: dict[int, str] = {}
    dialogue_hashes: dict[int, str] = {}

    for root in (args.data_tables, args.story_tables):
        for jp in glob.glob(os.path.join(root, "**", "*.json"), recursive=True):
            fn = os.path.basename(jp)
            with open(jp, "r", encoding="utf-8") as f:
                obj = json.load(f)
            vals = [v for v in obj.values() if isinstance(v, str) and v.strip()]
            if not vals:
                continue
            n = len(vals)
            sl = sum(1 for v in vals if "~sl:" in v)
            inp = sum(1 for v in vals if "~INPUT_" in v or "~INPUTGROUP_" in v)
            emj = sum(1 for v in vals if "~BLIP_EMOJI_" in v)
            in_foreign_sub = sum(1 for v in vals if "~t~In " in v)
            color_obj = sum(
                1
                for v in vals
                if any(c in v for c in ("~o~", "~e~", "~b~", "~r~", "~y~")) and "~s~" in v
            )
            sent = sum(1 for v in vals if v.rstrip().endswith(ENDINGS) or "~sl:" in v)
            sr = sent / n
            is_ui = (
                (fn in KNOWN_UI_TABLES)
                or (inp > 0)
                or (emj > 0)
                or (color_obj > 2)
                or (sl == 0 and in_foreign_sub == 0 and sr < 0.45)
            )
            target = ui_hashes if is_ui else dialogue_hashes
            for k, v in obj.items():
                if isinstance(v, str):
                    target[parse_label_hash(k)] = v

    for h in set(dialogue_hashes) & set(ui_hashes):
        del dialogue_hashes[h]

    with open(args.input, "rb") as f:
        data = f.read()
    magic, ver, count, _flags = struct.unpack_from("<4sIII", data, 0)
    if magic != b"LAR1" or ver != 1:
        raise SystemExit("Input is not a valid LAR1 v1 file")
    blob_start = 16 + count * 12

    ui_work, dlg_work, other_entries = [], [], []
    for i in range(count):
        h, off, ln = struct.unpack_from("<III", data, 16 + i * 12)
        raw_bytes = data[blob_start + off : blob_start + off + ln]
        if h in ui_hashes:
            en = ui_hashes[h]
            is_wide_obj = ("~s~" in en) and ("~INPUT" not in en) and ("~n~~n~" not in en) and len(en) < 120
            ui_work.append((h, raw_bytes, 40.0 if is_wide_obj else args.ui_width, en))
        elif h in dialogue_hashes:
            dlg_work.append((h, raw_bytes, args.sub_width, dialogue_hashes[h]))
        else:
            other_entries.append((h, raw_bytes))

    workers = max(1, min(os.cpu_count() or 4, 12))

    def run_parallel(work_list):
        chunk_sz = max(500, len(work_list) // (workers * 4) + 1)
        chunks = [work_list[i : i + chunk_sz] for i in range(0, len(work_list), chunk_sz)]
        results, changed = [], 0
        with concurrent.futures.ProcessPoolExecutor(max_workers=workers) as ex:
            for res, chg in ex.map(_process_batch, chunks):
                results.extend(res)
                changed += chg
        return results, changed

    ui_done, ui_changed = run_parallel(ui_work)
    dlg_done, dlg_changed = run_parallel(dlg_work)
    print(f"Re-wrapped UI/Tips/Phone: {ui_changed:,} | Subtitles: {dlg_changed:,}")

    write_lar1(args.out_full, ui_done + dlg_done + other_entries, shape_rtl=True)
    if args.out_subs:
        write_lar1(args.out_subs, dlg_done, shape_rtl=True)


if __name__ == "__main__":
    main()
