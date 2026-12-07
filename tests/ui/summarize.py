# Reads one event log from the gesture tests and prints, per touch, what moved:
# the whole page ("main"), the list inside it ("list"), or nothing.
import re, sys
touches = []
for line in open(sys.argv[1]):
    t = float(line[:6]); text = line[8:].strip()
    if text.startswith("touch"):
        touches.append({"t": t, "main": None, "list": []})
    elif touches and text.startswith("drag end"):
        touches[-1]["main"] = re.search(r"y=(-?\d+)", text).group(1)
    elif touches and text.startswith("page: list"):
        touches[-1]["list"].append(int(re.search(r"y=(-?\d+)", text).group(1)))
    elif touches and ("reload" in text or "finger pull" in text):
        touches[-1].setdefault("notes", []).append(text)
for n, x in enumerate(touches, 1):
    moved = (x["list"][-1] - x["list"][0]) if len(x["list"]) > 1 else 0
    what = []
    if x["main"] is not None: what.append("MAIN took it (y=%s)" % x["main"])
    if x["list"]: what.append("list moved to %d" % x["list"][-1])
    print("%2d  %6.2fs  %s %s" % (n, x["t"], "; ".join(what) or "nothing moved", " ".join(x.get("notes", []))))
