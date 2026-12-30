"""The blocked words for names and chat (godot/net/names.gd), kept packed so they aren't a page anybody reads by accident.

  python3 tools/names_list.py open list.txt     writes the list out as plain text (don't commit that file)
  python3 tools/names_list.py pack list.txt     packs it again into godot/net/names_list.gd

One entry a line: a kind (A, W, P, N, M or B, explained at the top of names.gd), a space, the word. The list was written
for this game by hand; nothing was copied from another list."""
import base64, pathlib, re, sys

HERE = pathlib.Path(__file__).resolve().parent.parent / "godot/net/names_list.gd"

def main(what, path):
    path = pathlib.Path(path)
    if what == "open":
        packed = "".join(re.findall(r'"([A-Za-z0-9+/=]+)"', HERE.read_text()))
        path.write_text(base64.b64decode(packed).decode() + "\n", encoding="utf-8")
    elif what == "pack":
        lines = [l.strip() for l in path.read_text(encoding="utf-8").splitlines()]
        lines = sorted({l for l in lines if l and not l.startswith("#")})
        bad = [l for l in lines if not re.match(r"^[AWPNMB] [^=,]+$", l)]
        if bad: sys.exit("not an entry: %r" % bad[0])
        packed = base64.b64encode("\n".join(lines).encode()).decode()
        rows = ['\t"%s"' % packed[i:i + 140] for i in range(0, len(packed), 140)]
        HERE.write_text("extends RefCounted\n## The blocked words for names.gd, packed: tools/names_list.py opens and packs them.\n\nconst PACKED := [\n"
                        + ",\n".join(rows) + "]\n")
        print(len(lines), "entries")
    else: sys.exit(__doc__)

if len(sys.argv) != 3: sys.exit(__doc__)
main(*sys.argv[1:])
