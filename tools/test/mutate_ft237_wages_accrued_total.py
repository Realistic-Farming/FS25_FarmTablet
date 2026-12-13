#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""the Wages Accrued row adds the farm's own worker rows (#237): does the bar catch the wrong fixes?

10 mutants, each a plausible wrong version, and each must send FT-237-wages_accrued_total_test.lua RED:

  M1  always farm 1                                  a player of another farm gets farm 1's wages
  M2  reads the row's name, not its amount           the total is 0
  M3  a negative amount counts                       a row of -40 lowers the total
  M4  a row that is not a table is read              a text row raises an error
  M5  no farm known counts as farm 1                 a tablet with no data source shows farm 1
  M10  the lenient farm read (falls back to farm 1)  no player yet shows farm 1's wages
  M6  the total keeps the last row                   two workers do not add
  M7  no check for a farm without a book             a farm with no book raises an error
  M8  no check for a missing monthlyCosts table      a worker system with no book raises an error
  M9  colour: warning even at 0                      nothing owed is drawn in the warning colour

The bar drives the real Worker Costs drawer through the registry. M1 to M10 each break
one clause of the new total. The farmId ~= nil guard is not mutated: reading
monthlyCosts[nil] is harmless.

Selection: run-tests.mjs (the whole suite). A stale .bak next to a source means an earlier run was
killed mid-mutant; the script refuses to start until it is restored by hand.

Every edit asserts it LANDED by exact occurrence count. Restore is proved by sha256.
A mutation that fails to apply aborts rather than reporting a survivor. A bar that
crashes (a Lua error) counts as red, and its line is printed.

Run from tools/test:  python3 mutate_ft237_wages_accrued_total.py   (--list prints the ids; --only M1,M3 runs some)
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
BAR = 'FT-237-wages_accrued_total_test.lua'
SELECT = []
BAR_RE = re.compile(re.escape(BAR) + r"([^\n(]*)\((\d+) passed, (\d+) failed")
FILES = {
    "IA": os.path.join(ROOT, *['src', 'apps', 'IncomeApp.lua']),
}

# (id, what it does, file key, [(needle, replacement, exact count), ...])
MUTATIONS = [
    ('M1', 'always farm 1', 'IA',
     [('        local farmBook = workerSys.monthlyCosts[farmId]\n', '        local farmBook = workerSys.monthlyCosts[1]\n', 1)]),
    ('M2', "reads the row's name, not its amount", 'IA',
     [('                local amt = type(entry) == "table" and tonumber(entry.amount) or nil\n', '                local amt = type(entry) == "table" and tonumber(entry.name) or nil\n', 1)]),
    ('M3', 'a negative amount counts', 'IA',
     [('                if amt ~= nil and amt > 0 then\n', '                if amt ~= nil then\n', 1)]),
    ('M4', 'a row that is not a table is read', 'IA',
     [('                local amt = type(entry) == "table" and tonumber(entry.amount) or nil\n', '                local amt = tonumber(entry.amount)\n', 1)]),
    ('M5', 'no farm known counts as farm 1', 'IA',
     [('    local farmId = data and data:getPlayerFarmIdStrict()\n', '    local farmId = data and data:getPlayerFarmIdStrict() or 1\n', 1)]),
    ('M10', 'the lenient farm read (falls back to farm 1)', 'IA',
     [('    local farmId = data and data:getPlayerFarmIdStrict()\n', '    local farmId = data and data:getPlayerFarmId()\n', 1)]),
    ('M6', 'the total keeps the last row', 'IA',
     [('                    monthTotal = monthTotal + amt\n', '                    monthTotal = amt\n', 1)]),
    ('M7', 'no check for a farm without a book', 'IA',
     [('        if type(farmBook) == "table" then\n', '        if true then\n', 1)]),
    ('M8', 'no check for a missing monthlyCosts table', 'IA',
     [('type(workerSys.monthlyCosts) == "table" and ', '', 1)]),
    ('M9', 'colour: warning even at 0', 'IA',
     [('        monthTotal > 0 and FT.C.WARNING or FT.C.TEXT_DIM, nil, true)\n', '        monthTotal >= 0 and FT.C.WARNING or FT.C.TEXT_DIM, nil, true)\n', 1)]),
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
