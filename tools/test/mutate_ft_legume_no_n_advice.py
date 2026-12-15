#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""The Soil app gives no N advice while Soil says nitrogen is exempt: does the bar catch the wrong fixes?

26 mutants, each a plausible wrong version, and each must send FT-legume_no_n_advice_test.lua RED:

  M1  the card is never exempt                        the N advice stays on an exempt field (E2)
  M2  the plan ignores the card's N source            the N row is drawn on an exempt field (E2)
  M3  nil counts as exempt                            a Soil without the field loses its N advice (O1)
  M4  any truthy value counts                         a non-boolean value silences the advice (T1)
  M5  the flag inverted                               exempt fields ask for N (E2)
  M6  the status word decides, not the flag           a Good field below target loses its row (S1)
  M7  no gate in the plan                             an exempt card draws a red N row from a zero reading (E2)
  M8  a merged card follows the lead only             a wheat member's N row is lost (M3)
  M9  the last member that still counts stands for N  a later member replaces the first (M9)
  M10  a member with no answer stands for N           an unreadable member adds the soybean's row or stops the search (M11)
  M11  the member read is not protected               a raising read breaks the drawer (Q1)
  M12  the N row from the lead's reading              a member's need is judged on the soybean's N (M3)
  M13  the N row against the lead's target            a member's need is judged on the soybean's target (M3)
  M14  the N total for the lead's area                the total ignores the judged member's area (M15)
  M15  the bar value from the lead                    the bar and the row disagree (M4)
  M16  the bar target from the lead                   the member's reading is drawn against the soybean's target (M4)
  M17  the bar colour from the lead                   an exempt lead's Good paints a short member green (M6)
  M18  the value keeps the target                     an exempt card still shows a target (E4)
  M19  the bar length stays against the target        the exempt bar is measured against a target (E5)
  M20  the bar length in ppm on the 0-100 scale       the exempt bar uses the displayed ppm (E5)
  M21  the exempt value in internal units             the exempt value is not in ppm (E4)
  M22  the value without its translation key          the language's unit is lost (K2)
  M23  the exempt colour from Soil's status word      a Poor word paints the exempt bar red (E19)
  M24  the exempt colour from the bar ratio           a short exempt bar turns red (E6)
  M25  every N bar neutral                            the status colour is lost (O4)
  M26  a crop list stands in for a missing field      a Soil without the field loses advice on soybean (O1)

Each mutant is a plausible wrong version of the change in SoilNutrientApp.lua. The
selection is the whole Lua suite (seconds).

Selection: run-tests.mjs (the whole suite). A stale .bak next to a source means an earlier run was
killed mid-mutant; the script refuses to start until it is restored by hand.

Every edit asserts it LANDED by exact occurrence count. Restore is proved by sha256.
A mutation that fails to apply aborts rather than reporting a survivor. A bar that
crashes (a Lua error) counts as red, and its line is printed.

Run from tools/test:  python3 mutate_ft_legume_no_n_advice.py   (--list prints the ids; --only M1,M3 runs some)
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
BAR = 'FT-legume_no_n_advice_test.lua'
SELECT = []
BAR_RE = re.compile(re.escape(BAR) + r"([^\n(]*)\((\d+) passed, (\d+) failed")
FILES = {
    "APP": os.path.join(ROOT, *['src', 'apps', 'SoilNutrientApp.lua']),
}

# (id, what it does, file key, [(needle, replacement, exact count), ...])
MUTATIONS = [
    ('M1', 'the card is never exempt', 'APP',
     [('            card.nInfo = _nitrogenSource(soilSys, card)\n', '            card.nInfo = card.info\n', 1)]),
    ('M2', "the plan ignores the card's N source", 'APP',
     [('_buildTreatments(info, SC, settings, card.nInfo)', '_buildTreatments(info, SC, settings, info)', 1)]),
    ('M3', 'nil counts as exempt', 'APP',
     [('    if lead == nil or lead.nitrogenExempt ~= true then return lead end\n', '    if lead == nil or lead.nitrogenExempt == false then return lead end\n', 1)]),
    ('M4', 'any truthy value counts', 'APP',
     [('    if lead == nil or lead.nitrogenExempt ~= true then return lead end\n', '    if lead == nil or not lead.nitrogenExempt then return lead end\n', 1)]),
    ('M5', 'the flag inverted', 'APP',
     [('    if lead == nil or lead.nitrogenExempt ~= true then return lead end\n', '    if lead == nil or lead.nitrogenExempt == true then return lead end\n', 1)]),
    ('M6', 'the status word decides, not the flag', 'APP',
     [('    if lead == nil or lead.nitrogenExempt ~= true then return lead end\n', '    if lead == nil or lead.nitrogen.status ~= "Good" then return lead end\n', 1)]),
    ('M7', 'no gate in the plan', 'APP',
     [('    if nInfo == nil then\n        -- no N row', '    if false then\n        -- no N row', 1)]),
    ('M8', 'a merged card follows the lead only', 'APP',
     [('            if member ~= nil and member.nitrogenExempt ~= true then return member end\n', '', 1)]),
    ('M9', 'the last member that still counts stands for N', 'APP',
     [('            if member ~= nil and member.nitrogenExempt ~= true then return member end\n', '            if member ~= nil and member.nitrogenExempt ~= true then lead = member end\n', 1), ('    end\n    return nil\nend\n\n--- Build TREATMENT', '    end\n    if lead ~= card.info then return lead end\n    return nil\nend\n\n--- Build TREATMENT', 1)]),
    ('M10', 'a member with no answer stands for N', 'APP',
     [('            if member ~= nil and member.nitrogenExempt ~= true then return member end\n', '            if member == nil or member.nitrogenExempt ~= true then return member or card.info end\n', 1)]),
    ('M11', 'the member read is not protected', 'APP',
     [('            local member = _pcall(function() return soilSys:getFieldInfo(id) end)\n', '            local member = soilSys:getFieldInfo(id)\n', 1)]),
    ('M12', "the N row from the lead's reading", 'APP',
     [('    local nVal = nInfo and nInfo.nitrogen and nInfo.nitrogen.value or 0\n', '    local nVal = info.nitrogen and info.nitrogen.value or 0\n', 1)]),
    ('M13', "the N row against the lead's target", 'APP',
     [('    local nct = nInfo and nInfo.cropTargets\n    local targetN', '    local nct = ct\n    local targetN', 1)]),
    ('M14', "the N total for the lead's area", 'APP',
     [('    local nArea = nInfo and nInfo.fieldArea or 1.0\n', '    local nArea = fieldArea\n', 1)]),
    ('M15', 'the bar value from the lead', 'APP',
     [('            local nShown = nInfo or info\n', '            local nShown = info\n', 1)]),
    ('M16', 'the bar target from the lead', 'APP',
     [('            local nct = nInfo and nInfo.cropTargets\n', '            local nct = ct\n', 1)]),
    ('M17', 'the bar colour from the lead', 'APP',
     [('_statusColor(nInfo.nitrogen and nInfo.nitrogen.status)', '_statusColor(info.nitrogen and info.nitrogen.status)', 1)]),
    ('M18', 'the value keeps the target', 'APP',
     [('            if nInfo == nil then\n                nText', '            if false then\n                nText', 1)]),
    ('M19', 'the bar length stays against the target', 'APP',
     [('                nRatio, nColor = nVal / 100, FT.C.TEXT_DIM\n', '                nRatio, nColor = nVal / math.max(tN, 1), FT.C.TEXT_DIM\n', 1)]),
    ('M20', 'the bar length in ppm on the 0-100 scale', 'APP',
     [('                nRatio, nColor = nVal / 100, FT.C.TEXT_DIM\n', '                nRatio, nColor = ppmVal(nVal, ppm.N) / 100, FT.C.TEXT_DIM\n', 1)]),
    ('M21', 'the exempt value in internal units', 'APP',
     [('FT.l10nFormat("ft_soil_ppm", "%d ppm", ppmVal(nVal, ppm.N))', 'FT.l10nFormat("ft_soil_ppm", "%d ppm", nVal)', 1)]),
    ('M22', 'the value without its translation key', 'APP',
     [('FT.l10nFormat("ft_soil_ppm", "%d ppm", ppmVal(nVal, ppm.N))', 'string.format("%d ppm", ppmVal(nVal, ppm.N))', 1)]),
    ('M23', "the exempt colour from Soil's status word", 'APP',
     [('                nRatio, nColor = nVal / 100, FT.C.TEXT_DIM\n', '                nRatio, nColor = nVal / 100, _statusColor(info.nitrogen and info.nitrogen.status)\n', 1)]),
    ('M24', 'the exempt colour from the bar ratio', 'APP',
     [('                nRatio, nColor = nVal / 100, FT.C.TEXT_DIM\n', '                nRatio, nColor = nVal / 100, _barColor(nVal / 100)\n', 1)]),
    ('M25', 'every N bar neutral', 'APP',
     [('                nRatio, nColor = nVal / math.max(tN, 1), _statusColor(nInfo.nitrogen and nInfo.nitrogen.status)\n', '                nRatio, nColor = nVal / math.max(tN, 1), FT.C.TEXT_DIM\n', 1)]),
    ('M26', 'a crop list stands in for a missing field', 'APP',
     [('    if lead == nil or lead.nitrogenExempt ~= true then return lead end\n', '    if lead ~= nil and lead.nitrogenExempt == nil and (lead.lastCrop == "SOYBEAN" or lead.lastCrop == "PEA") then return nil end\n    if lead == nil or lead.nitrogenExempt ~= true then return lead end\n', 1)]),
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
