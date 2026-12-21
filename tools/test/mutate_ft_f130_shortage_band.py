#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""The cockpit's shortage warning: does the bar catch the wrong versions?

Each mutant is a plausible wrong version of _outlookPresentation (src/apps/FinancialCockpitApp.lua) and must
send FT-F130-shortage_band_test.lua RED. Every edit asserts it landed by exact occurrence count. Restore is
proved by sha256. A mutant that does not apply aborts. A stale .bak means an earlier run died mid-mutant:
restore it by hand first.

Run from tools/test:  python3 mutate_ft_f130_shortage_band.py   (--list prints ids; --only M1,M3 runs some)
"""
import hashlib, os, re, shutil, subprocess, sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
BAR = "FT-F130-shortage_band_test.lua"
BAR_RE = re.compile(re.escape(BAR) + r"([^\n(]*)\((\d+) passed, (\d+) failed")
SRC = os.path.join(ROOT, "src", "apps", "FinancialCockpitApp.lua")

SHORT = 'return FT.l10nFormat("ft_fc_outlook_shortfall", "Shortage %s", shown), "red", sleep'
MINIM = 'return FT.l10nFormat("ft_fc_outlook_minimum", "Lowest cash %s", shown), "red", sleep'

M = [
 ("M1", "a shortage under a PARTIAL outlook is dampened to partial again (shortfall branch)",
  [(SHORT, SHORT.replace('"red", sleep', 'partial and "partial" or "red", sleep'))]),
 ("M2", "a negative minimum under a PARTIAL outlook is dampened to partial again (minimum branch)",
  [(MINIM, MINIM.replace('"red", sleep', 'partial and "partial" or "red", sleep'))]),
 ("M3", "the shortage bands amber, not red (shortfall branch)",
  [(SHORT, SHORT.replace('"red", sleep', '"amber", sleep'))]),
 ("M4", "the lowest cash bands amber, not red (minimum branch)",
  [(MINIM, MINIM.replace('"red", sleep', '"amber", sleep'))]),
 ("M5", "a nonnegative PARTIAL estimate bands red",
  [('    if partial then\n        return partialText, "partial", sleep\n    end\n    if o.minimum == nil then',
    '    if partial then\n        return partialText, "red", sleep\n    end\n    if o.minimum == nil then')]),
 ("M6", "the shortfall branch is gone (the minimum branch names it instead)",
  [('if o.shortfall ~= nil and o.shortfall > 0 then\n        local shown = _moneyKnown(snap.data, o.shortfall)',
    'if false then\n        local shown = _moneyKnown(snap.data, o.shortfall)')]),
 ("M7", "the negative-minimum branch is gone",
  [('if o.minimum ~= nil and o.minimum < 0 then\n        local shown = _moneyKnown(snap.data, o.minimum)',
    'if false then\n        local shown = _moneyKnown(snap.data, o.minimum)')]),
 ("M8", "an OK outlook with no shortage bands red",
  [('return _T("ft_fc_outlook_no_shortage", "No shortage predicted this period"), "neutral", sleep',
    'return _T("ft_fc_outlook_no_shortage", "No shortage predicted this period"), "red", sleep')]),
 ("M9", "an unavailable outlook bands red",
  [('    if o.status ~= "OK" and o.status ~= "PARTIAL" then\n        return unavailable, "neutral", unavailable',
    '    if o.status ~= "OK" and o.status ~= "PARTIAL" then\n        return unavailable, "red", unavailable')]),
 ("M10", "a shortage is read only when the outlook is OK",
  [('if o.shortfall ~= nil and o.shortfall > 0 then\n        local shown = _moneyKnown(snap.data, o.shortfall)',
    'if o.shortfall ~= nil and o.shortfall > 0 and not partial then\n        local shown = _moneyKnown(snap.data, o.shortfall)')]),
]

def sha(p):
    return hashlib.sha256(open(p, "rb").read()).hexdigest()

def run():
    r = subprocess.run(["node", "run-tests.mjs"], cwd=HERE, capture_output=True, text=True)
    out = r.stdout + r.stderr
    m = BAR_RE.search(out)
    return (int(m.group(3)) if m else None), out

def main():
    only = []
    if "--list" in sys.argv:
        for i, d, _ in M: print(i, d)
        return 0
    if "--only" in sys.argv:
        only = sys.argv[sys.argv.index("--only") + 1].split(",")
    if os.path.exists(SRC + ".bak"):
        print("stale .bak, restore by hand"); return 2
    base = sha(SRC)
    failed0, _ = run()
    if failed0 != 0:
        print("the bar is not green before mutating:", failed0); return 2
    killed = survived = 0
    for mid, desc, edits in M:
        if only and mid not in only: continue
        src = open(SRC, encoding="utf-8", newline="").read()
        nl = "\r\n" if "\r\n" in src else "\n"
        for needle, rep in edits:
            needle = needle.replace("\n", nl)
            rep = rep.replace("\n", nl)
            if src.count(needle) != 1:
                print(mid, "ANCHOR APPLIES", src.count(needle), "TIMES, abort"); return 2
            src = src.replace(needle, rep)
        shutil.copy2(SRC, SRC + ".bak")
        try:
            open(SRC, "w", encoding="utf-8", newline="").write(src)
            failed, out = run()
        finally:
            shutil.move(SRC + ".bak", SRC)
        if sha(SRC) != base:
            print("RESTORE FAILED"); return 2
        red = failed is None or failed > 0
        print(("KILLED  " if red else "SURVIVED"), mid, desc, "(failed rows: %s)" % failed)
        killed += red; survived += (not red)
    print("%d killed, %d survived, of %d" % (killed, survived, killed + survived))
    return 0 if survived == 0 else 1

sys.exit(main())
