#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""The Personnel app's hire right: does the bar catch the wrong versions?

Each mutant is a plausible wrong version of src/apps/PersonnelApp.lua and must send
FT-personnel_roster_hire_right_test.lua RED. Every edit asserts it landed by exact occurrence count. Restore is
proved by sha256 of the file touched. A mutant that does not apply aborts. A stale .bak means an earlier run
died mid-mutant: restore it by hand first.

Only the named bar can see these edits, so each mutant runs that one bar through a filtered copy of
run-tests.mjs (the testFiles line is replaced by the one-bar list; the copy is removed in `finally`), not the
whole suite.

Run from tools/test:  python3 mutate_ft_personnel_hire_right.py   (--list prints ids; --only M1,M3 runs some)
"""
import hashlib, os, re, shutil, subprocess, sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
BAR = "FT-personnel_roster_hire_right_test.lua"
BAR_RE = re.compile(re.escape(BAR) + r"([^\n(]*)\((\d+) passed, (\d+) failed")
APP = os.path.join(ROOT, "src", "apps", "PersonnelApp.lua")
FILES = (APP,)
RUNNER = os.path.join(HERE, "run-tests.mjs")
FILTERED = os.path.join(HERE, "run-tests.personnel-hire-right.mjs")
TEST_FILES_LINE = 'const testFiles = readdirSync(LUA_DIR).filter((f) => f.endsWith("_test.lua")).sort();'

ANSWER = "    return allowed ~= false\nend"
RAISES = "    if not ok then return true end\n    return allowed ~= false"
NO_CALL = 'type(mgr.localPlayerMayHire) ~= "function" then return true end'
PIN_SHOW = "            elseif mayManage then\n                addBtn(self, pinX"
UNPIN_SHOW = "            if mayManage and w.pinned then"
FIRE_SHOW = "            if mayManage then\n                addBtn(self, fireX"
REROLL_SHOW = "        if mayManage then\n            addBtn(self, x + cw - rW"
HIRE_SHOW = "            if mayManage then\n                addBtn(self, x + cw - hireW"
GUARD = "if not mayHire() then return end\n"
UNPIN_CLICK = '"UNPIN", FT.C.BTN_NEUTRAL, function()\n                    ' + GUARD
PIN_CLICK = '"PIN", FT.C.BTN_PRIMARY, function()\n                    ' + GUARD
FIRE_CLICK = 'confirming and "SURE?" or "FIRE", FT.C.BTN_DANGER, function()\n                    ' + GUARD
REROLL_CLICK = '"REROLL", FT.C.BTN_NEUTRAL, function()\n                ' + GUARD
HIRE_CLICK = '"HIRE", FT.C.BTN_PRIMARY, function()\n                    ' + GUARD

def no_guard(anchor):
    return anchor.replace(GUARD, "", 1)

M = [
 ("M1", "every player may hire (the answer is ignored)",
  [(APP, ANSWER, "    return true\nend")]),
 ("M2", "the answer is inverted",
  [(APP, ANSWER, "    return allowed == false\nend")]),
 ("M3", "an answer of nil hides the controls",
  [(APP, ANSWER, "    return allowed == true\nend")]),
 ("M4", "a call that raises hides the controls",
  [(APP, RAISES, "    if not ok then return false end\n    return allowed ~= false")]),
 ("M5", "a Worker Costs without the call hides the controls",
  [(APP, NO_CALL, 'type(mgr.localPlayerMayHire) ~= "function" then return false end')]),
 ("M6", "PIN is shown to a player without the right",
  [(APP, PIN_SHOW, "            else\n                addBtn(self, pinX")]),
 ("M7", "UNPIN is shown to a player without the right",
  [(APP, UNPIN_SHOW, "            if w.pinned then")]),
 ("M8", "FIRE is shown to a player without the right",
  [(APP, FIRE_SHOW, "            if true then\n                addBtn(self, fireX")]),
 ("M9", "REROLL is shown to a player without the right",
  [(APP, REROLL_SHOW, "        if true then\n            addBtn(self, x + cw - rW")]),
 ("M10", "HIRE is shown to a player without the right",
  [(APP, HIRE_SHOW, "            if true then\n                addBtn(self, x + cw - hireW")]),
 ("M11", "a PIN pressed without the right is sent",
  [(APP, PIN_CLICK, no_guard(PIN_CLICK))]),
 ("M12", "an UNPIN pressed without the right is sent",
  [(APP, UNPIN_CLICK, no_guard(UNPIN_CLICK))]),
 ("M13", "a FIRE pressed without the right is sent",
  [(APP, FIRE_CLICK, no_guard(FIRE_CLICK))]),
 ("M14", "a REROLL pressed without the right is sent",
  [(APP, REROLL_CLICK, no_guard(REROLL_CLICK))]),
 ("M15", "a HIRE pressed without the right is sent",
  [(APP, HIRE_CLICK, no_guard(HIRE_CLICK))]),
]

def sha(p):
    return hashlib.sha256(open(p, "rb").read()).hexdigest()

def make_filtered():
    src = open(RUNNER, encoding="utf-8", newline="").read()
    if src.count(TEST_FILES_LINE) != 1:
        print("the runner's testFiles line is not as expected, abort"); sys.exit(2)
    sel = 'const testFiles = ["%s"];' % BAR
    open(FILTERED, "w", encoding="utf-8", newline="").write(src.replace(TEST_FILES_LINE, sel))

def run():
    r = subprocess.run(["node", os.path.basename(FILTERED)], cwd=HERE, capture_output=True, text=True)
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
    for p in FILES:
        if os.path.exists(p + ".bak"):
            print("stale .bak next to", os.path.basename(p), ", restore by hand"); return 2
    base = {p: sha(p) for p in FILES}
    killed = survived = 0
    make_filtered()
    try:
        failed0, _ = run()
        if failed0 != 0:
            print("the bar is not green before mutating:", failed0); return 2
        for mid, desc, edits in M:
            if only and mid not in only: continue
            texts = {}
            for path, needle, rep in edits:
                src = texts.get(path)
                if src is None:
                    src = open(path, encoding="utf-8", newline="").read()
                nl = "\r\n" if "\r\n" in src else "\n"
                needle = needle.replace("\n", nl)
                rep = rep.replace("\n", nl)
                if src.count(needle) != 1:
                    print(mid, "ANCHOR APPLIES", src.count(needle), "TIMES in", os.path.basename(path), ", abort"); return 2
                texts[path] = src.replace(needle, rep)
                if texts[path] == src:
                    print(mid, "EDIT CHANGED NOTHING, abort"); return 2
            for p in texts:
                shutil.copy2(p, p + ".bak")
            try:
                for p, t in texts.items():
                    open(p, "w", encoding="utf-8", newline="").write(t)
                failed, out = run()
            finally:
                for p in texts:
                    shutil.move(p + ".bak", p)
            for p in base:
                if sha(p) != base[p]:
                    print("RESTORE FAILED", os.path.basename(p)); return 2
            red = failed is None or failed > 0
            print(("KILLED  " if red else "SURVIVED"), mid, desc, "(failed rows: %s)" % failed)
            killed += red; survived += (not red)
    finally:
        if os.path.exists(FILTERED):
            os.remove(FILTERED)
    print("%d killed, %d survived, of %d" % (killed, survived, killed + survived))
    return 0 if survived == 0 else 1

sys.exit(main())
