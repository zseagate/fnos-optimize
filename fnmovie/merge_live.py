#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""从 hypnotix 仓库 playlists/ 合并"电视直播"节目源，归一化 group-title 供 fnMovie 分类。

- 输入：iptvorgcn/iptvorgzh/iptvorghk/iptvorgtw/iptvorgmovies/iptvorgsports.m3u
- 输出：srv/live.m3u8（去掉 tvg-* 元数据，避免 fnMovie 逐台下台标 403 风暴；
        按 URL 去重；group-title 归一化为 fnMovie 已知中文分组）
- 用法: python3 merge_live.py [--src PLAYLOISTS_DIR] [--out OUT_M3U]
  默认 --src ../playlists（hypnotix 检出），--out ../fnmovie/srv/live.m3u8
"""
from __future__ import annotations
import argparse
import re
from pathlib import Path

DEFAULT_SRC = Path(__file__).resolve().parent.parent / "playlists"
DEFAULT_OUT = Path(__file__).resolve().parent.parent / "fnmovie" / "srv" / "live.m3u8"
FILES = [
    "iptvorgcn.m3u", "iptvorgzh.m3u", "iptvorghk.m3u",
    "iptvorgtw.m3u", "iptvorgmovies.m3u", "iptvorgsports.m3u",
]

# iptv-org 分组 -> fnMovie 中文分组（与 /opt/fnmovie-iptv/bin/fnmovie_sync.py 的
# GROUP_GENRE 对应：16 电视电影 / 101 体育 / 32 新闻 / 12 音乐 / 31 儿童 / 6 纪录 / 105 综合）
def norm_group(group: str, name: str = "") -> str:
    toks = [t.strip() for t in group.split(";") if t.strip()]
    for t in toks:
        if t == "Movies":
            return "电影频道"
    for t in toks:
        if t == "Sports":
            return "体育频道"
    for t in toks:
        if t == "News":
            return "新闻频道"
    for t in toks:
        if t == "Music":
            return "音乐频道"
    for t in toks:
        if t in ("Kids", "Animation"):
            return "少儿动漫"
    for t in toks:
        if t in ("Documentary", "Culture"):
            return "纪录人文"
    # 通用分组：按台名补充分类（央视 / 省级卫视）
    if re.search(r"CCTV|央视|中央电视", name, re.I):
        return "央视频道"
    if re.search(r"卫视", name):
        return "卫视频道"
    return "综合频道"


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--src", type=Path, default=DEFAULT_SRC)
    ap.add_argument("--out", type=Path, default=DEFAULT_OUT)
    args = ap.parse_args()
    src: Path = args.src
    out: Path = args.out

    seen = set()
    out_lines = ["#EXTM3U"]
    n = 0
    missing = []
    for f in FILES:
        p = src / f
        if not p.exists():
            missing.append(f)
            continue
        text = p.read_text(encoding="utf-8", errors="ignore")
        group, name = "", ""
        for line in text.splitlines():
            s = line.strip()
            if not s:
                continue
            if s.startswith("#EXTINF"):
                m = re.search(r'group-title="([^"]*)"', s)
                group = m.group(1) if m else ""
                name = s.rsplit(",", 1)[1].strip() if "," in s else ""
                continue
            if s.startswith("#"):
                continue
            if not s.startswith(("http://", "https://")):
                continue
            if s in seen:
                continue
            seen.add(s)
            n += 1
            out_lines.append('#EXTINF:-1 group-title="%s",%s' % (norm_group(group, name), name or "未命名"))
            out_lines.append(s)

    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text("\n".join(out_lines) + "\n", encoding="utf-8")
    print("channels:", n)
    print("output:", out)
    if missing:
        print("MISSING (skipped):", ", ".join(missing))


if __name__ == "__main__":
    main()
