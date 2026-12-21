#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""The force repair fee: does the bar catch the wrong versions of the fix?

Each mutant is a plausible wrong version of src/events/FarmTabletForceRepairEvent.lua and must send
FT-247-force_repair_sender_farm_test.lua RED. Every edit asserts it landed by exact occurrence count. Restore is
proved by sha256. A mutant that does not apply aborts. A stale .bak means an earlier run died mid-mutant:
restore it by hand first. The Farm Tablet suite runs once per mutant (run-tests.mjs); the mutated file is read
by this bar only.

Run from tools/test:  python3 mutate_ft247_force_repair_sender_farm.py   (--list prints ids; --only M1,M3 runs some)
"""
import hashlib, os, re, shutil, subprocess, sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
BAR = "FT-247-force_repair_sender_farm_test.lua"
BAR_RE = re.compile(re.escape(BAR) + r"([^\n(]*)\((\d+) passed, (\d+) failed")
SRC = os.path.join(ROOT, "src", "events", "FarmTabletForceRepairEvent.lua")

SENDER = "local farmId = FarmTabletForceRepairEvent.senderFarmId(connection)"
MONEY = "g_currentMission:addMoneyChange(-fee, farmId, MoneyType.OTHER, true)"
CONFIRM = "connection:sendEvent(FarmTabletForceRepairEvent.new(farmId))"
GUARD = "if farmId <= 0 or farmId == invalid then"

M = [
 ("M1", "the server charges the farm named in the message",
  [(SENDER, "local farmId = self.farmId")]),
 ("M2", "the money change shown names the message's farm, the balance is the sender's",
  [(MONEY, MONEY.replace("farmId,", "self.farmId,"))]),
 ("M3", "the confirmation is broadcast to every client again",
  [(CONFIRM, "g_server:broadcastEvent(FarmTabletForceRepairEvent.new(farmId))")]),
 ("M4", "a sender with no farm falls back to the farm in the message",
  [("        if farmId == nil then\n            return\n        end\n        local fee",
    "        if farmId == nil then\n            farmId = self.farmId\n        end\n        local fee")]),
 ("M5", "the spectator farm (0) can pay",
  [(GUARD, "if farmId < 0 or farmId == invalid then")]),
 ("M6", "a delivery with no connection is answered with the host's own farm",
  [("if connection == nil or g_currentMission == nil or g_currentMission.getFarmId == nil then",
    "if g_currentMission == nil or g_currentMission.getFarmId == nil then")]),
 ("M7", "the invalid farm can pay",
  [(GUARD, "if farmId <= 0 then")]),
 ("M8", "the fee is credited, not charged",
  [("farm:changeBalance(-fee, MoneyType.OTHER)", "farm:changeBalance(fee, MoneyType.OTHER)")]),
 ("M9", "the money change is not shown",
  [(MONEY, MONEY.replace("true)", "false)"))]),
 ("M10", "the confirmation names the message's farm",
  [(CONFIRM, "connection:sendEvent(FarmTabletForceRepairEvent.new(self.farmId))")]),
 ("M11", "the confirmation is sent even when the charge did not happen",
  [("if ok and connection.sendEvent ~= nil then", "if connection.sendEvent ~= nil then")]),
 ("M12", "an answer that is not a number is not refused (a sender with no player raises)",
  [('if not ok or type(farmId) ~= "number" then', "if not ok then")]),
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
