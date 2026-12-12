#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""The Soil app compares Soil's 0 to 100 urgency with limits on that scale: does the bar catch the wrong fixes?

10 mutants, each a plausible wrong version, and each must send FT-238_soil_urgency_scale_test.lua RED:

  M1  URGENT limit back to 0.55                 every small need reads URGENT
  M2  WATCH limit back to 0.30                  OK never shows
  M3  URGENT limit 5.5 (decimal slip)           a score of 12 reads URGENT
  M4  URGENT limit 56                           55 reads WATCH
  M5  WATCH limit 31                            30 reads OK
  M6  chip: URGENT test is > not >=             55 reads WATCH
  M7  chip: WATCH test is > not >=              30 reads OK
  M8  tick: URGENT test is > not >=             55 draws the yellow tick
  M9  tick: WATCH test is > not >=              30 draws the green tick
  M10  tick keeps the old scale, chip is right  the tick and chip disagree

M1 to M5 put a limit back on the wrong scale or move it; M6 to M9 change a comparison;
M10 makes the tick and the chip disagree. No mutant drops the number coercion inside the
two functions: the card already coerces the value (tonumber at the read), so that
coercion is redundant.

Selection: run-tests.mjs --loads src/apps/SoilNutrientApp.lua. A stale .bak next to a source means an earlier run was
killed mid-mutant; the script refuses to start until it is restored by hand.

Every edit asserts it LANDED by exact occurrence count. Restore is proved by sha256.
A mutation that fails to apply aborts rather than reporting a survivor. A bar that
crashes (a Lua error) counts as red, and its line is printed.

Run from tools/test:  python3 mutate_ft_238_soil_urgency_scale.py   (--list prints the ids; --only M1,M3 runs some)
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
BAR = 'FT-238_soil_urgency_scale_test.lua'
SELECT = ['--loads', 'src/apps/SoilNutrientApp.lua']
BAR_RE = re.compile(re.escape(BAR) + r"([^\n(]*)\((\d+) passed, (\d+) failed")
FILES = {
    "APP": os.path.join(ROOT, *['src', 'apps', 'SoilNutrientApp.lua']),
}

# (id, what it does, file key, [(needle, replacement, exact count), ...])
MUTATIONS = [
    ('M1', 'URGENT limit back to 0.55', 'APP',
     [('local URGENCY_URGENT = 55\n', 'local URGENCY_URGENT = 0.55\n', 1)]),
    ('M2', 'WATCH limit back to 0.30', 'APP',
     [('local URGENCY_WATCH  = 30\n', 'local URGENCY_WATCH  = 0.30\n', 1)]),
    ('M3', 'URGENT limit 5.5 (decimal slip)', 'APP',
     [('local URGENCY_URGENT = 55\n', 'local URGENCY_URGENT = 5.5\n', 1)]),
    ('M4', 'URGENT limit 56', 'APP',
     [('local URGENCY_URGENT = 55\n', 'local URGENCY_URGENT = 56\n', 1)]),
    ('M5', 'WATCH limit 31', 'APP',
     [('local URGENCY_WATCH  = 30\n', 'local URGENCY_WATCH  = 31\n', 1)]),
    ('M6', 'chip: URGENT test is > not >=', 'APP',
     [('local function _urgencyLabel(u)\n    u = tonumber(u) or 0\n    if u >= URGENCY_URGENT then return FT.l10n("ft_soilnut_urgent", "URGENT") end\n    if u >= URGENCY_WATCH then return FT.l10n("ft_soilnut_watch", "WATCH") end\n', 'local function _urgencyLabel(u)\n    u = tonumber(u) or 0\n    if u > URGENCY_URGENT then return FT.l10n("ft_soilnut_urgent", "URGENT") end\n    if u >= URGENCY_WATCH then return FT.l10n("ft_soilnut_watch", "WATCH") end\n', 1)]),
    ('M7', 'chip: WATCH test is > not >=', 'APP',
     [('local function _urgencyLabel(u)\n    u = tonumber(u) or 0\n    if u >= URGENCY_URGENT then return FT.l10n("ft_soilnut_urgent", "URGENT") end\n    if u >= URGENCY_WATCH then return FT.l10n("ft_soilnut_watch", "WATCH") end\n', 'local function _urgencyLabel(u)\n    u = tonumber(u) or 0\n    if u >= URGENCY_URGENT then return FT.l10n("ft_soilnut_urgent", "URGENT") end\n    if u > URGENCY_WATCH then return FT.l10n("ft_soilnut_watch", "WATCH") end\n', 1)]),
    ('M8', 'tick: URGENT test is > not >=', 'APP',
     [('local function _urgencyColor(u)\n    u = tonumber(u) or 0\n    if u >= URGENCY_URGENT then return FT.C.NEGATIVE end\n    if u >= URGENCY_WATCH then return FT.C.WARNING end\n', 'local function _urgencyColor(u)\n    u = tonumber(u) or 0\n    if u > URGENCY_URGENT then return FT.C.NEGATIVE end\n    if u >= URGENCY_WATCH then return FT.C.WARNING end\n', 1)]),
    ('M9', 'tick: WATCH test is > not >=', 'APP',
     [('local function _urgencyColor(u)\n    u = tonumber(u) or 0\n    if u >= URGENCY_URGENT then return FT.C.NEGATIVE end\n    if u >= URGENCY_WATCH then return FT.C.WARNING end\n', 'local function _urgencyColor(u)\n    u = tonumber(u) or 0\n    if u >= URGENCY_URGENT then return FT.C.NEGATIVE end\n    if u > URGENCY_WATCH then return FT.C.WARNING end\n', 1)]),
    ('M10', 'tick keeps the old scale, chip is right', 'APP',
     [('local function _urgencyColor(u)\n    u = tonumber(u) or 0\n    if u >= URGENCY_URGENT then return FT.C.NEGATIVE end\n    if u >= URGENCY_WATCH then return FT.C.WARNING end\n', 'local function _urgencyColor(u)\n    u = tonumber(u) or 0\n    if u >= 0.55 then return FT.C.NEGATIVE end\n    if u >= 0.30 then return FT.C.WARNING end\n', 1)]),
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
