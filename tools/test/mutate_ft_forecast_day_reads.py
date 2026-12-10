#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""The tablet's forecast reads the Weather Guard day reads: does the bar catch the wrong versions?

Each mutant is a plausible wrong version and must send FT-forecast-day_reads_test.lua RED. Every edit
asserts it landed by exact occurrence count. Restore is proved by sha256. A mutant that does not apply
aborts. A stale .bak means an earlier run died mid-mutant: restore it by hand first.

Run from tools/test:  python3 mutate_ft_forecast_day_reads.py   (--list prints ids; --only M1,M3 runs some)
"""
import hashlib, os, re, shutil, subprocess, sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
BAR = "FT-forecast-day_reads_test.lua"
BAR_RE = re.compile(re.escape(BAR) + r"([^\n(]*)\((\d+) passed, (\d+) failed")
DP = os.path.join(ROOT, "src", "utils", "DataProvider.lua")

M = [
 ("M1", "day reads never used (always the one-moment getter)",
  [('local hasDayReads = type(wg.getForecastDayRain) == "function"', 'local hasDayReads = false')]),
 ("M2", "day temperature never used",
  [('local hasDayTemp  = type(wg.getForecastDayTemperature) == "function"', 'local hasDayTemp  = false')]),
 ("M3", "the day's low shown instead of the high",
  [('if dayTemp ~= nil and type(dayTemp.high) == "number" then\n                    fTemp = dayTemp.high',
    'if dayTemp ~= nil and type(dayTemp.low) == "number" then\n                    fTemp = dayTemp.low')]),
 ("M4", "no fall back to the one-moment temperature when the high is missing",
  [('                    local okT, t = pcall(function() return wg:getForecastTemperature(day) end)\n                    if okT then fTemp = t end\n', '')]),
 ("M5", "a nil day read keeps going with a fake 0",
  [('if okR and type(r) == "table" and type(r.rainScale) == "number" then\n                        dayRain = r\n                        rain = r.rainScale\n                    end',
    'dayRain = okR and r or nil\n                    rain = (okR and type(r) == "table" and tonumber(r.rainScale)) or 0')]),
 ("M6", "rain hours not published",
  [('rainHours     = dayRain and type(dayRain.rainHours) == "number" and dayRain.rainHours or nil', 'rainHours     = nil')]),
 ("M7", "covered hours not published",
  [('coveredHours  = dayRain and type(dayRain.coveredHours) == "number" and dayRain.coveredHours or nil', 'coveredHours  = nil')]),
 ("M8", "low not published",
  [('tempLow       = dayTemp and type(dayTemp.low) == "number" and dayTemp.low or nil', 'tempLow       = nil')]),
 ("M9", "storm threshold moved to 0.9",
  [('if     rainN > 0.70 then condKeyF, conditionF = "storm", "Stormy"', 'if     rainN > 0.90 then condKeyF, conditionF = "storm", "Stormy"')]),
 ("M10", "rain threshold moved to 0.1 (the Weather Guard hour threshold)",
  [('elseif rainN > 0.05 then condKeyF, conditionF = "rain",  "Rainy"', 'elseif rainN > 0.10 then condKeyF, conditionF = "rain",  "Rainy"')]),
 ("M11", "intensity not capped at 100",
  [('math.floor(math.max(0, math.min(1, rainN)) * 100)', 'math.floor(math.max(0, rainN) * 100)')]),
 ("M12", "a day read that throws is treated as no rain, not the horizon edge",
  [('if okR and type(r) == "table" and type(r.rainScale) == "number" then', 'if not okR then r = { rainScale = 0 } okR = true end\n                    if okR and type(r) == "table" and type(r.rainScale) == "number" then')]),
 ("M13", "an old Weather Guard (no day reads) does not read the one-moment rain",
  [('local okR, r = pcall(function() return wg:getForecastRain(day) end)\n                    if okR then rain = r end', 'rain = nil')]),
 ("M14", "temperature truncated, not rounded",
  [('math.floor(fTemp + 0.5)', 'math.floor(fTemp)')]),
 ("M15", "peak replaced by the one-moment rain even when the day read exists",
  [('rain = r.rainScale\n', 'rain = wg:getForecastRain(day) or r.rainScale\n')]),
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
    if os.path.exists(DP + ".bak"):
        print("stale .bak, restore by hand"); return 2
    base = sha(DP)
    failed0, _ = run()
    if failed0 != 0:
        print("the bar is not green before mutating:", failed0); return 2
    killed = survived = 0
    for mid, desc, edits in M:
        if only and mid not in only: continue
        src = open(DP, encoding="utf-8").read()
        for needle, rep in edits:
            if src.count(needle) != 1:
                print(mid, "ANCHOR APPLIES", src.count(needle), "TIMES, abort"); return 2
            src = src.replace(needle, rep)
        shutil.copy2(DP, DP + ".bak")
        try:
            open(DP, "w", encoding="utf-8", newline="").write(src)
            failed, out = run()
        finally:
            shutil.move(DP + ".bak", DP)
        if sha(DP) != base:
            print("RESTORE FAILED"); return 2
        red = failed is None or failed > 0
        print(("KILLED  " if red else "SURVIVED"), mid, desc, "(failed rows: %s)" % failed)
        killed += red; survived += (not red)
    print("%d killed, %d survived, of %d" % (killed, survived, killed + survived))
    return 0 if survived == 0 else 1

sys.exit(main())
