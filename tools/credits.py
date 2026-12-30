#!/usr/bin/env python3
"""Writes CREDITS.txt, the page that goes into every download: who recorded the sounds (docs/SOUND_CREDITS.md as plain
text; the CC-BY recordings may only be used with it) and the licences of the Godot engine, which have to travel with it.
Usage: tools/credits.py path/to/godot path/to/CREDITS.txt   (tools/godot_export.sh runs it)"""
import os, re, shutil, subprocess, sys, tempfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
LICENCES = {"CC-BY 3.0": "https://creativecommons.org/licenses/by/3.0/", "CC-BY 4.0": "https://creativecommons.org/licenses/by/4.0/",
            "CC0": "https://creativecommons.org/publicdomain/zero/1.0/"}


def plain(text):
    return re.sub(r"\*\*|`", "", text)


def rows(md):
    """The page's tables as (used for, title, author, licence, source); a table without a licence column is all CC0."""
    head = None
    for line in md.splitlines():
        if not line.startswith("|"):
            head = None
            continue
        cells = [plain(c.strip()) for c in line.strip().strip("|").split("|")]
        if head is None:
            head = cells
        elif not set(line) <= set("|- :"):
            row = dict(zip(head, cells))
            title = next(c for h, c in zip(head, cells) if h in ("Pack", "Recording", "Sample set"))
            yield row["Used for"], title, row["Author"], row.get("Licence", "CC0"), row["Source"]


def main(godot, out):
    md = open(os.path.join(ROOT, "docs", "SOUND_CREDITS.md"), encoding="utf-8").read()
    found = list(rows(md))
    by = [r for r in found if r[3].startswith("CC-BY")]
    strange = {r[3] for r in found} - set(LICENCES) - {"Public domain"}
    if strange or len(by) != sum(1 for l in md.splitlines() if l.startswith("|") and "CC-BY" in l) or not by:
        sys.exit("credits: a licence that isn't known here, or a credit got lost: %s" % strange)
    t = ["HIGHLOAM: CREDITS", "=================", "",
         "The sounds are recordings by the people below. Thank you! All of them were cut, trimmed, levelled and, where they go on",
         "and on, looped for the game.", "", "USED UNDER A CREATIVE COMMONS ATTRIBUTION LICENCE", ""]
    for used, title, author, licence, source in by:
        t += ['"%s" by %s' % (title, author), "    %s, %s" % (licence, LICENCES[licence]), "    %s" % source, "    In the game: %s" % used]
    t += ["", "GIVEN TO EVERYBODY (public domain, or CC0: %s)" % LICENCES["CC0"], ""]
    for used, title, author, licence, source in found:
        if not licence.startswith("CC-BY"):
            t += ['"%s" by %s' % (title, author), "    %s" % source]
    t += ["", "THE MUSIC", "",
          "The eleven pieces are original: written with AI for Highloam, note by note. No melody or finished recording of anybody else",
          "was used. They're played on recorded instruments from two of the sets above (Versilian Studios and Meta).", "",
          "THE SHAPE OF THE EMBERDEEP AND THE SKYREACH", "",
          "Their land follows the simplex noise code that Stefan Gustavson gave to the public domain, and a small random-number",
          "generator known as mulberry32, by Tommy Ettinger as far as we know. Thank you both.", "",
          "THE ENGINE", "",
          "Highloam is made with the Godot Engine, https://godotengine.org. Its licence, and those of what it's made with:", ""]
    with tempfile.TemporaryDirectory() as d:
        path = os.path.join(d, "engine.txt")
        subprocess.run([godot, "--headless", "-s", os.path.join(ROOT, "tools", "engine_licences.gd"), "--", path], cwd=d,
                       env={**os.environ, "HOME": d}, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=60)
        engine = open(path, encoding="utf-8").read()
    if "Juan Linietsky" not in engine or "FreeType" not in engine:
        sys.exit("credits: the engine's licences are missing")
    open(out, "w", encoding="utf-8", newline="\r\n").write("\n".join(t) + "\n" + engine)


if __name__ == "__main__":
    main(os.path.abspath(shutil.which(sys.argv[1]) or sys.argv[1]), sys.argv[2])
