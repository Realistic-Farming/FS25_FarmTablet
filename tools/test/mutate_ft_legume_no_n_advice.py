# The Soil app gives no N advice for a standing legume: targeted mutation battery for
# _isStandingLegume in src/apps/SoilNutrientApp.lua, run against
# tools/test/lua/FT-legume_no_n_advice_test.lua through run-tests.mjs (a few seconds).
#
# Each mutant is a plausible wrong version of the change. Each must send the bar RED on a
# named row:
#
#   L1-no-skip           the N row is never skipped                  the bug comes back
#   L2-every-crop        every crop counts as a legume               wheat loses its N advice
#   L3-no-alias          the SF73_CROP_ALIASES lookup dropped        PEA and GREENBEAN get N advice
#   L4-no-lower          the name is not lower-cased                 SOYBEAN is not found
#   L5-no-name-guard     no guard on a nil crop name                 an empty field breaks the drawer
#   L6-nil-sc-legume     no SoilConstants counts as a legume         advice lost with SF hidden
#   L7-nil-sc-crash      no guard on a nil LEGUMES table             the drawer raises with SF hidden
#   L8-nil-alias-crash   no guard on a nil alias table               an older SF breaks the drawer
#   L9-alias-name-lookup the alias name used for the fruit lookup  PEA is looked up as "peas"
#   G1-no-state-gate     no live state counts as a crop              a bare field shows "All clear"
#   G2-zero-is-crop      growthState 0 counts as a crop              no-crop state loses N advice
#   G3-only-cut-wither   only the cut and withered states excluded   a map state after harvested loses N advice
#   G4-ready-excluded    "<" in place of "<="                        a harvest-ready crop gets N advice
#   G5-no-forage-bound   maxForageGrowthState ignored                rolled-cut forage counts as standing
#   G6-fallback-no-cut   no cut check when no ready state is known   cut state counts as standing
#   G7-fallback-no-wither no withered check in the fallback          withered state counts as standing
#   G8-no-pcall          the fruit type lookup not guarded           a raising lookup breaks the drawer
#   G9-no-desc-means-standing no fruit type data counts as standing  harvested field loses N advice
#   G10-min-ready        minHarvestingGrowthState as the limit       the last ready state gets N advice
#
# NOT RUN, and why:
#   - the comment lines.
#
# A file is restored byte-identical after each mutant (sha256-checked). A copy is kept in
# <file>.bak while a mutant runs; a .bak left by a killed run makes the script refuse to start
# until the source is restored by hand. An edit that does not land exactly once aborts that
# mutant as BAD EDIT, never as a survivor. The bar must be green before any run.
#
# Usage: python3 -u tools/test/mutate_ft_legume_no_n_advice.py [id-prefix ...]
import hashlib, os, subprocess, sys

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
APP = "src/apps/SoilNutrientApp.lua"
BAR = "FT-legume_no_n_advice_test.lua"


def one(old, new):
    def f(t):
        assert t.count(old) == 1, (old[:60], t.count(old))
        return t.replace(old, new, 1)
    return f


MUTATIONS = [
    ("L1-no-skip", APP, one("    if _isStandingLegume(info, SC) then\n", "    if false then\n"),
     "the N row is never skipped (L4-L8, O2)"),
    ("L2-every-crop", APP, one("    if not isLegume then return false end\n", ""),
     "every crop counts as a legume (L1, L3, O6)"),
    ("L3-no-alias", APP, one("        isLegume = alias ~= nil and legumes[alias] == true\n", ""),
     "PEA and GREENBEAN are not found (L6, L7)"),
    ("L4-no-lower", APP, one("    local key = string.lower(name)\n", "    local key = name\n"),
     "upper-case FS25 names are not found (L4-L8)"),
    ("L5-no-name-guard", APP, one("    if type(name) ~= \"string\" or name == \"\" then return false end\n", ""),
     "an empty field (no crop name) breaks the drawer (O3)"),
    ("L6-nil-sc-legume", APP, one("    if type(legumes) ~= \"table\" then return false end\n",
                                  "    if type(legumes) ~= \"table\" then return true end\n"),
     "with SF hidden, the N advice is lost (O5)"),
    ("L7-nil-sc-crash", APP, one("    if type(legumes) ~= \"table\" then return false end\n", ""),
     "with SF hidden, the drawer raises (O4)"),
    ("L8-nil-alias-crash", APP, one("        local alias = type(aliases) == \"table\" and aliases[key] or nil\n",
                                    "        local alias = aliases[key]\n"),
     "an older SF with no alias table breaks the drawer (S3)"),
    ("L9-alias-name-lookup", APP, one("        isLegume = alias ~= nil and legumes[alias] == true\n",
                                      "        isLegume = alias ~= nil and legumes[alias] == true\n"
                                      "        if isLegume then name = alias end\n"),
     "the fruit type is looked up as \"peas\", which is not a fruit (L6, L7)"),
    ("G10-min-ready", APP, one("    local last = math.max(tonumber(desc.maxHarvestingGrowthState) or 0,\n",
                               "    local last = math.max(tonumber(desc.minHarvestingGrowthState) or 0,\n"),
     "the first ready state is the limit, so a crop at its last ready state gets N advice (B7)"),
    ("G1-no-state-gate", APP, one("    if gs == nil or gs < 1 then return false end\n",
                                  "    if gs == nil or gs < 1 then gs = 1 end\n"),
     "a bare field after a legume harvest shows the all-clear (B1, B4)"),
    ("G2-zero-is-crop", APP, one("    if gs == nil or gs < 1 then return false end\n",
                                 "    if gs == nil then return false end\n"),
     "growthState 0 counts as a crop (B9)"),
    ("G3-only-cut-wither", APP, one("    if last > 0 then return gs <= last end\n", ""),
     "a map state after harvested (tireTracks) counts as standing (B6)"),
    ("G4-ready-excluded", APP, one("    if last > 0 then return gs <= last end\n",
                                   "    if last > 0 then return gs < last end\n"),
     "a harvest-ready legume gets N advice (B7)"),
    ("G5-no-forage-bound", APP, one("    local last = math.max(tonumber(desc.maxHarvestingGrowthState) or 0,\n"
                                    "                          tonumber(desc.maxForageGrowthState) or 0)\n",
                                    "    local last = tonumber(desc.maxHarvestingGrowthState) or 0\n"),
     "a forage legume in its rolled cut state counts as standing (F6)"),
    ("G6-fallback-no-cut", APP, one("    if type(desc.cutStates) == \"table\" and desc.cutStates[gs] then return false end\n"
                                    "    if desc.cutState == gs or desc.witheredState == gs then return false end\n",
                                    "    if desc.witheredState == gs then return false end\n"),
     "with no ready state known, the cut state counts as standing (F2, F4)"),
    ("G7-fallback-no-wither", APP, one("    if desc.cutState == gs or desc.witheredState == gs then return false end\n",
                                       "    if desc.cutState == gs then return false end\n"),
     "with no ready state known, the withered state counts as standing (F5)"),
    ("G8-no-pcall", APP, one("        local ok, d = pcall(g_fruitTypeManager.getFruitTypeByName, g_fruitTypeManager, name)\n",
                             "        local ok, d = true, g_fruitTypeManager:getFruitTypeByName(name)\n"),
     "a raising fruit type lookup breaks the drawer (S1, S2)"),
    ("G9-no-desc-means-standing", APP, one("    if type(desc) ~= \"table\" then return false end\n", ""),
     "with no fruit type data, a legume counts as standing (B5, S2, S5)"),
]


def sha(path):
    with open(path, "rb") as f:
        return hashlib.sha256(f.read()).hexdigest()


def run_bar():
    r = subprocess.run(["node", os.path.join(ROOT, "tools", "test", "run-tests.mjs")],
                       capture_output=True, text=True, encoding="utf-8", cwd=os.path.join(ROOT, "tools", "test"))
    return r.returncode, (r.stdout + r.stderr).strip().splitlines()


def main():
    only = sys.argv[1:]
    stale = [rel for rel in {m[1] for m in MUTATIONS} if os.path.exists(os.path.join(ROOT, rel) + ".bak")]
    if stale:
        print("REFUSING: a .bak exists for %s. An earlier run was stopped during a mutant." % ", ".join(stale))
        print("Restore the source from the .bak (or from git), delete the .bak, then run again.")
        sys.exit(3)
    rc, out = run_bar()
    if rc != 0:
        print("BASELINE IS NOT GREEN; fix that before trusting any mutation result.")
        for l in out[-8:]:
            print("   " + l)
        sys.exit(2)
    print("baseline green:", out[-1][:110])
    killed = survived = bad = 0
    for mid, rel, fn, why in MUTATIONS:
        if only and not any(mid.startswith(o) for o in only):
            continue
        path = os.path.join(ROOT, rel)
        before = sha(path)
        raw = open(path, "rb").read()
        crlf = b"\r\n" in raw
        t = raw.decode("utf-8").replace("\r\n", "\n")
        try:
            t2 = fn(t)
        except AssertionError as e:
            print("  BAD EDIT %s (%s)" % (mid, e))
            bad += 1
            continue
        if t2 == t:
            print("  BAD EDIT %s (the edit changed nothing)" % mid)
            bad += 1
            continue
        open(path + ".bak", "wb").write(raw)
        open(path, "wb").write((t2.replace("\n", "\r\n") if crlf else t2).encode("utf-8"))
        try:
            rc, out = run_bar()
        finally:
            open(path, "wb").write(raw)
            assert sha(path) == before, "restore failed for " + rel
            os.remove(path + ".bak")
        named = [l.strip() for l in out if l.strip().startswith("FAIL ") and "assertions" not in l]
        if rc != 0 and named:
            killed += 1
            print("  KILLED   %s  (%s)" % (mid, why))
            for l in named[:3]:
                print("        " + l[:200])
        elif rc != 0:
            bad += 1
            print("  CRASHED  %s: the bar failed without naming a case (not a kill)" % mid)
            for l in out[-4:]:
                print("        " + l)
        else:
            survived += 1
            print("  SURVIVED %s  (%s)" % (mid, why))
    print("mutations: %d killed, %d survived, %d bad edit or crash" % (killed, survived, bad))
    sys.exit(0 if survived == 0 and bad == 0 else 1)


if __name__ == "__main__":
    main()
