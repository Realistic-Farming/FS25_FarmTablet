#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""the legacy forecast tables use the game's season numbers (#236): does the bar catch the wrong fixes?

10 mutants, each a plausible wrong version, and each must send FT-236-forecast_season_keys_test.lua RED:

  M1  rain table: spring keyed 0 again         spring reads the default row
  M2  rain table: winter keyed 3 again         winter reads the default row
  M3  rain table: the old 0 to 3 keys          every season reads the next row
  M4  temperature table: summer keyed 1 again  summer reads the spring mid temperature
  M5  temperature table: the old 0 to 3 keys   every season reads the next row
  M6  fallback for no season is 0 again        no season reads the default row, not spring
  M7  summer rain value changed                summer day-5 rain chance
  M8  default mid temperature changed          an unknown season's temperature
  M9  default rain chance changed              an unknown season's rain chance
  M10  autumn mid temperature changed          autumn day-5 temperature

M1 to M5 put the keys back on the old numbers in one row or in a whole table; M6 to M9
change a value or the fallback. The bar drives the real FT_DataProvider:getWeather.

Selection: run-tests.mjs (the whole suite). A stale .bak next to a source means an earlier run was
killed mid-mutant; the script refuses to start until it is restored by hand.

Every edit asserts it LANDED by exact occurrence count. Restore is proved by sha256.
A mutation that fails to apply aborts rather than reporting a survivor. A bar that
crashes (a Lua error) counts as red, and its line is printed.

Run from tools/test:  python3 mutate_ft236_forecast_season_keys.py   (--list prints the ids; --only M1,M3 runs some)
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
BAR = 'FT-236-forecast_season_keys_test.lua'
SELECT = []
BAR_RE = re.compile(re.escape(BAR) + r"([^\n(]*)\((\d+) passed, (\d+) failed")
FILES = {
    "DP": os.path.join(ROOT, *['src', 'utils', 'DataProvider.lua']),
}

# (id, what it does, file key, [(needle, replacement, exact count), ...])
MUTATIONS = [
    ('M1', 'rain table: spring keyed 0 again', 'DP',
     [('                [Season.SPRING] = 0.30, [Season.SUMMER] = 0.12,\n                [Season.AUTUMN] = 0.28, [Season.WINTER] = 0.35,\n', '                [0] = 0.30, [Season.SUMMER] = 0.12,\n                [Season.AUTUMN] = 0.28, [Season.WINTER] = 0.35,\n', 1)]),
    ('M2', 'rain table: winter keyed 3 again', 'DP',
     [('                [Season.SPRING] = 0.30, [Season.SUMMER] = 0.12,\n                [Season.AUTUMN] = 0.28, [Season.WINTER] = 0.35,\n', '                [Season.SPRING] = 0.30, [Season.SUMMER] = 0.12,\n                [Season.AUTUMN] = 0.28, [3] = 0.35,\n', 1)]),
    ('M3', 'rain table: the old 0 to 3 keys', 'DP',
     [('                [Season.SPRING] = 0.30, [Season.SUMMER] = 0.12,\n                [Season.AUTUMN] = 0.28, [Season.WINTER] = 0.35,\n', '                [0] = 0.30, [1] = 0.12,\n                [2] = 0.28, [3] = 0.35,\n', 1)]),
    ('M4', 'temperature table: summer keyed 1 again', 'DP',
     [('                [Season.SPRING] = 12, [Season.SUMMER] = 24,\n                [Season.AUTUMN] = 14, [Season.WINTER] = 2,\n', '                [Season.SPRING] = 12, [1] = 24,\n                [Season.AUTUMN] = 14, [Season.WINTER] = 2,\n', 1)]),
    ('M5', 'temperature table: the old 0 to 3 keys', 'DP',
     [('                [Season.SPRING] = 12, [Season.SUMMER] = 24,\n                [Season.AUTUMN] = 14, [Season.WINTER] = 2,\n', '                [0] = 12, [1] = 24,\n                [2] = 14, [3] = 2,\n', 1)]),
    ('M6', 'fallback for no season is 0 again', 'DP',
     [('or Season.SPRING\n', 'or 0\n', 1)]),
    ('M7', 'summer rain value changed', 'DP',
     [('                [Season.SPRING] = 0.30, [Season.SUMMER] = 0.12,\n                [Season.AUTUMN] = 0.28, [Season.WINTER] = 0.35,\n', '                [Season.SPRING] = 0.30, [Season.SUMMER] = 0.13,\n                [Season.AUTUMN] = 0.28, [Season.WINTER] = 0.35,\n', 1)]),
    ('M8', 'default mid temperature changed', 'DP',
     [('SEASONAL_MID_TEMP[season] or 15', 'SEASONAL_MID_TEMP[season] or 20', 1)]),
    ('M9', 'default rain chance changed', 'DP',
     [('SEASONAL_RAIN[season] or 0.25', 'SEASONAL_RAIN[season] or 0.26', 1)]),
    ('M10', 'autumn mid temperature changed', 'DP',
     [('                [Season.SPRING] = 12, [Season.SUMMER] = 24,\n                [Season.AUTUMN] = 14, [Season.WINTER] = 2,\n', '                [Season.SPRING] = 12, [Season.SUMMER] = 24,\n                [Season.AUTUMN] = 20, [Season.WINTER] = 2,\n', 1)]),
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
