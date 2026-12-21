#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""The wheel reaches the last line of an app page: does the bar catch the wrong fixes?

10 mutants, each a plausible wrong version, and each must send FT-239_soil_scroll_end_test.lua RED:

  M1  the old rule: the whole inner box                         every page ends a header short
  M2  the body start is the divider (22 px too high)            the last row of a plain page is 22 px short
  M3  the body start is 10 px too low                           the maximum is 10 px too long: the rows end above the floor
  M4  visible depth has 1 px added                              the end of the rows is 1 px off the floor
  M5  drawAppHeader records no start                            the old rule is used
  M6  a new page does not clear the last start                  a page with no header takes the last page's header
  M7  the depth is from the start to zero, not to the floor     the maximum is far too short
  M8  no guard against a start below the floor                  a negative depth lengthens the maximum
  M9  the Soil card is sized with the old 24 px a bar           the card is short of its lines at large text
  M10  the drawn bar advances by 24 px, the card by the helper  card taller than its lines

M1 puts the old rule back; M2 to M4 move the start of the visible body; M5 and M6 drop
the recorded start or its clearing per page; M7 forgets the floor; M8 drops the guard;
M9 and M10 break the Soil card's own height measure. No mutant removes the font term
from the shared bar advance: card and drawn bars use the same helper, so such a change
is consistent and is no test of this bar.

Selection: run-tests.mjs (the whole suite). A stale .bak next to a source means an earlier run was
killed mid-mutant; the script refuses to start until it is restored by hand.

Every edit asserts it LANDED by exact occurrence count. Restore is proved by sha256.
A mutation that fails to apply aborts rather than reporting a survivor. A bar that
crashes (a Lua error) counts as red, and its line is printed.

Run from tools/test:  python3 mutate_ft_239_scroll_end.py   (--list prints the ids; --only M1,M3 runs some)
"""
import hashlib
import io
import os
import re
import shutil
import subprocess
import sys

try:
    sys.stdout.reconfigure(encoding="utf-8", errors="replace")
except Exception:
    pass

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
BAR = 'FT-239_soil_scroll_end_test.lua'
SELECT = []
BAR_RE = re.compile(re.escape(BAR) + r"([^\n(]*)\((\d+) passed, (\d+) failed")
FILES = {
    "UI": os.path.join(ROOT, *['src', 'FarmTabletUI.lua']),
    "SOIL": os.path.join(ROOT, *['src', 'apps', 'SoilNutrientApp.lua']),
}

# (id, what it does, file key, [(needle, replacement, exact count), ...])
MUTATIONS = [
    ('M1', 'the old rule: the whole inner box', 'UI',
     [('    if startY ~= nil then visible = math.max(0, startY - floor) end\n', '    if false then visible = ch end\n', 1)]),
    ('M2', 'the body start is the divider (22 px too high)', 'UI',
     [('    FT.LAYOUT.bodyStartY = divY - FT.py(22)\n    return FT.LAYOUT.bodyStartY\n', '    FT.LAYOUT.bodyStartY = divY\n    return divY - FT.py(22)\n', 1)]),
    ('M3', 'the body start is 10 px too low', 'UI',
     [('    FT.LAYOUT.bodyStartY = divY - FT.py(22)\n    return FT.LAYOUT.bodyStartY\n', '    FT.LAYOUT.bodyStartY = divY - FT.py(32)\n    return divY - FT.py(22)\n', 1)]),
    ('M4', 'visible depth has 1 px added', 'UI',
     [('    if startY ~= nil then visible = math.max(0, startY - floor) end\n', '    if startY ~= nil then visible = math.max(0, startY - floor + FT.py(1)) end\n', 1)]),
    ('M5', 'drawAppHeader records no start', 'UI',
     [('    FT.LAYOUT.bodyStartY = divY - FT.py(22)\n    return FT.LAYOUT.bodyStartY\n', '    return divY - FT.py(22)\n', 1)]),
    ('M6', 'a new page does not clear the last start', 'UI',
     [('FT.LAYOUT.bodyClipTop = nil; FT.LAYOUT.bodyStartY = nil end\n', 'FT.LAYOUT.bodyClipTop = nil end\n', 1)]),
    ('M7', 'the depth is from the start to zero, not to the floor', 'UI',
     [('    if startY ~= nil then visible = math.max(0, startY - floor) end\n', '    if startY ~= nil then visible = math.max(0, startY) end\n', 1)]),
    ('M8', 'no guard against a start below the floor', 'UI',
     [('    if startY ~= nil then visible = math.max(0, startY - floor) end\n', '    if startY ~= nil then visible = startY - floor end\n', 1)]),
    ('M9', 'the Soil card is sized with the old 24 px a bar', 'SOIL',
     [('local metricH = metricRows * _metricBarAdvance()', 'local metricH = metricRows * FT.py(24)', 1)]),
    ('M10', 'the drawn bar advances by 24 px, the card by the helper', 'SOIL',
     [('    return rowTop - _metricBarAdvance()\n', '    return rowTop - FT.py(24)\n', 1)]),
]


def read(path):
    with io.open(path, "r", encoding="utf-8", newline="") as fh:
        return fh.read()


def write(path, s):
    with io.open(path, "w", encoding="utf-8", newline="") as fh:
        fh.write(s)


def digest(path):
    return hashlib.sha256(read(path).encode("utf-8")).hexdigest()[:12]


def run_bar():
    """(passed, failed, crashed, tail). A Lua error on the bar line is a crash."""
    proc = subprocess.run(["node", "run-tests.mjs"] + SELECT, cwd=HERE, capture_output=True, text=True)
    out = re.sub(r"\x1b\[[0-9;]*m", "", (proc.stdout or "") + (proc.stderr or ""))
    m = BAR_RE.search(out)
    if not m:
        return None, None, False, out.strip()[-600:]
    crashed = "error" in m.group(1).lower()
    return int(m.group(2)), int(m.group(3)), crashed, m.group(0)


def apply(src, edits):
    for needle, repl, count in edits:
        n = src.count(needle)
        if n != count:
            crlf = needle.replace("\n", "\r\n")
            if src.count(crlf) != count:
                return None, "needle found %d time(s), expected %d: %r" % (n, count, needle[:60])
            needle, repl = crlf, repl.replace("\n", "\r\n")
        src = src.replace(needle, repl, count)
    return src, ""


def main(argv):
    if "--list" in argv:
        print(" ".join(m[0] for m in MUTATIONS))
        return 0
    only = None
    if "--only" in argv:
        only = set(argv[argv.index("--only") + 1].split(","))
        unknown = only - {m[0] for m in MUTATIONS}
        if unknown:
            print("ABORT: unknown mutant id(s): %s" % ", ".join(sorted(unknown)))
            return 1
    files = sorted(set(FILES.values()))
    stale = [f + ".bak" for f in files if os.path.exists(f + ".bak")]
    if stale:
        print("ABORT: a stale backup exists (an earlier run was killed mid-mutant): %s\n"
              "Restore the source from it (or from git) and delete it first." % ", ".join(stale))
        return 1
    base = {f: digest(f) for f in files}
    p, f, crashed, tail = run_bar()
    if p is None or crashed or f != 0 or p == 0:
        print("ABORT: the bar is not green before mutating.\n" + tail)
        return 1
    print("baseline        : %d passed, %d failed\n" % (p, f))

    killed, survived, unapplied = 0, [], []
    for mid, name, key, edits in MUTATIONS:
        if only is not None and mid not in only:
            continue
        label = "%s %s" % (mid, name)
        path = FILES[key]
        base_src = read(path)
        mutated, why = apply(base_src, edits)
        if mutated is None or mutated == base_src:
            unapplied.append(label)
            print("  %-48s MUTATION DID NOT APPLY (%s)" % (label, why or "no change"))
            continue
        shutil.copyfile(path, path + ".bak")
        try:
            write(path, mutated)
            mp, mf, mcrash, mtail = run_bar()
        finally:
            shutil.copyfile(path + ".bak", path)
            os.remove(path + ".bak")
        if mf is None:
            print("  %-48s DID NOT RUN\n%s" % (label, mtail))
            survived.append(label)
        elif mcrash:
            killed += 1
            print("  %-48s KILLED (the bar crashed: %s)" % (label, mtail))
        elif mf > 0:
            killed += 1
            print("  %-48s KILLED (%d red)" % (label, mf))
        else:
            survived.append(label)
            print("  %-48s SURVIVED" % label)

    if any(digest(f) != base[f] for f in files):
        print("\nRESULT: restore FAILED, a file is not byte-identical.")
        return 1
    p2, f2, c2, _ = run_bar()
    print("\nafter restore   : %d passed, %d failed (sources byte-identical)" % (p2, f2))
    if c2 or f2 != 0 or p2 != p:
        print("RESULT: the bar is not green again after restore.")
        return 1
    if unapplied or survived:
        print("RESULT: %d killed, %d SURVIVED, %d unapplied.%s%s" % (
            killed, len(survived), len(unapplied),
            (" Survived: " + "; ".join(survived) + ".") if survived else "",
            (" Not applied (a red result would be unattributable): " + "; ".join(unapplied) + ".") if unapplied else ""))
        return 1
    print("RESULT: %d killed, 0 survived, 0 unapplied." % killed)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
