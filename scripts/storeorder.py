"""storeorder.py <objdump text> [...]: every loop that ends in bdnz and stores more than once must store at rising offsets.
Prints the offsets per loop and 'order wrong: N'; exit 1 when N > 0 or when a file has no such loop at all."""
import re, sys

bad = 0
for name in sys.argv[1:]:
    rows = []
    for ln in open(name):
        m = re.match(r"\s*([0-9a-f]+):\t[0-9a-f ]+\t(\S+)\s*(.*)", ln)
        if m:
            rows.append((int(m.group(1), 16), m.group(2), m.group(3)))
    where = {a: i for i, (a, _, _) in enumerate(rows)}
    loops = 0
    for i, (a, op, arg) in enumerate(rows):
        if not op.startswith("bdnz"):
            continue
        b = where.get(int(arg.split()[0], 16))
        if b is None or b > i:
            continue
        st = [(o, int(re.search(r"(-?\d+)\(", g).group(1))) for _, o, g in rows[b:i + 1] if o in ("stw", "stwu", "stfd", "stfdu", "sth", "sthu", "stb", "stbu")]
        if len(st) < 2:
            continue
        loops += 1
        off = [o for _, o in st]
        ok = off == sorted(off)
        bad += not ok
        print("%-28s %-5s %-28s %s" % (name.split("/")[-1], st[0][0], " ".join(map(str, off)), "rising" if ok else "WRONG ORDER"))
    if not loops:
        bad += 1
        print("%-28s NO LOOP FOUND" % name.split("/")[-1])
print("order wrong:", bad)
sys.exit(1 if bad else 0)
