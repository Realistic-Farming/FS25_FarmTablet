# Battery for FT-d13-cockpit_history_own_file_test.lua: the Financial Cockpit's own-file history.
# For each mutation: assert the anchor applies exactly once, run the tests, record KILLED/SURVIVED,
# restore byte for byte and prove it with a hash. RUN IT ALONE: it edits the production file in place.
# Usage: python3 tools/test/mutate_ft_cockpit_history_own_file.py
import hashlib, os, subprocess, sys

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
F = "src/apps/FinancialCockpitApp.lua"

M = [
 ("M1-save-client", [("    if not FinancialCockpit._ownFile or not _isServer() then return false end\n    local path = FinancialCockpit._ownFilePath()\n    if path == nil then return false end\n    local xml = XMLFile.create",
    "    if not FinancialCockpit._ownFile then return false end\n    local path = FinancialCockpit._ownFilePath()\n    if path == nil then return false end\n    local xml = XMLFile.create", 1)], "a client writes the file"),
 ("M2-save-ignores-ledger", [("    if not FinancialCockpit._ownFile or not _isServer() then return false end\n    local path = FinancialCockpit._ownFilePath()\n    if path == nil then return false end\n    local xml = XMLFile.create",
    "    if not _isServer() then return false end\n    local path = FinancialCockpit._ownFilePath()\n    if path == nil then return false end\n    local xml = XMLFile.create", 1)], "the file is written while the ledger carries the history"),
 ("M3-no-load-in-bind", [("        FinancialCockpit.loadOwnFile()\n    end\n", "    end\n", 1)], "bind never reads the file"),
 ("M4-always-own-file", [("    if not registered then\n", "    if true then\n", 1)], "own-file mode even when the ledger took the module"),
 ("M5-never-own-file", [("        FinancialCockpit._ownFile = true\n        FinancialCockpit.loadOwnFile()\n", "        FinancialCockpit.loadOwnFile()\n", 1)], "own-file mode is never switched on"),
 ("M6-wrong-file-name", [('return mi.savegameDirectory .. "/" .. FinancialCockpit.OWN_FILE', 'return mi.savegameDirectory .. "/history.xml"', 1)], "the file is written under another name"),
 ("M7-no-hook", [("    FinancialCockpit._hookSave()\n    FinancialCockpit._bound = true", "    FinancialCockpit._bound = true", 1)], "the career save is not hooked"),
 ("M8-integer-money", [('local n = _finiteNumber(row[f])\n        if n ~= nil then xml:setString(key .. "#" .. f, string.format("%.17g", n)) end', 'local n = _finiteNumber(row[f])\n        if n ~= nil then xml:setString(key .. "#" .. f, string.format("%.0f", n)) end', 1)], "money is written without its cents"),
 ("M9-no-yearly-write", [('    for i, row in ipairs(_hist.yearly) do\n        _writeRow', '    for i, row in ipairs({}) do\n        _writeRow', 1)], "yearly rows are not written"),
 ("M10-no-yearly-read", [('    i = 0\n    while xml:hasProperty(string.format("financialHistory.yearly.row(%d)", i)) do', '    i = 0\n    while false and xml:hasProperty(string.format("financialHistory.yearly.row(%d)", i)) do', 1)], "yearly rows are not read"),
 ("M11-no-flow-write", [('            xml:setString(fk .. "#name", k)\n            xml:setString(fk .. "#value", string.format("%.17g", n))\n            i = i + 1\n', '            i = i + 1\n', 1)], "per-source flows are not written"),
 ("M12-text-not-written", [('        if type(row[f]) == "string" then xml:setString(key .. "#" .. f, row[f]) end\n', '', 1)], "debt basis is not written"),
 ("M13-only-first-row", [('    while xml:hasProperty(string.format("financialHistory.monthly.row(%d)", i)) do', '    while i < 1 and xml:hasProperty(string.format("financialHistory.monthly.row(%d)", i)) do', 1)], "only the first month is read"),
 ("M14-no-deserialize", [('    xml:delete()\n    _deserializeHistory(data)\n    return true', '    xml:delete()\n    return true', 1)], "the data read is dropped"),
 ("M15-bound-before-folder", [('        if FinancialCockpit._ownFilePath() == nil and _isServer() then return false end\n', '', 1)], "bound before the savegame folder is known"),
 ("M21-flag-before-folder", [('        if FinancialCockpit._ownFilePath() == nil and _isServer() then return false end\n        FinancialCockpit._ownFile = true\n', '        FinancialCockpit._ownFile = true\n        if FinancialCockpit._ownFilePath() == nil and _isServer() then return false end\n', 1)], "the page claims history is kept before the folder is known"),
 ("M22-refusal-ignored", [("registered = ok and res == true", "registered = ok", 1)], "a refused ledger module is taken as accepted"),
 ("M23-no-ledger-seed", [("                    if #_hist.monthly == 0 and #_hist.yearly == 0 then\n                        FinancialCockpit.loadOwnFile(true)\n                    end\n", "", 1)], "an empty ledger block never takes the own file"),
 ("M24-ledger-seed-always", [("if #_hist.monthly == 0 and #_hist.yearly == 0 then\n                        FinancialCockpit.loadOwnFile(true)", "if true then\n                        FinancialCockpit.loadOwnFile(true)", 1)], "the own file overrides a ledger block"),
 ("M16-no-delete-save", [('    xml:save()\n    xml:delete()\n    return true', '    xml:save()\n    return true', 1)], "the save handle leaks"),
 ("M17-no-delete-load", [('    xml:delete()\n    _deserializeHistory(data)', '    _deserializeHistory(data)', 1)], "the load handle leaks"),
 ("M18-no-xml-save", [('    xml:save()\n    xml:delete()\n    return true', '    xml:delete()\n    return true', 1)], "the file is never saved"),
 ("M19-client-reads", [("    if (not FinancialCockpit._ownFile and not force) or not _isServer() then return false end\n    local path = FinancialCockpit._ownFilePath()\n    if path == nil or not fileExists(path) then return false end",
    "    if not FinancialCockpit._ownFile and not force then return false end\n    local path = FinancialCockpit._ownFilePath()\n    if path == nil or not fileExists(path) then return false end", 1)], "a client reads the file"),
]

def sha(b): return hashlib.sha256(b).hexdigest()
def run():
    r = subprocess.run(["node", "tools/test/run-tests.mjs"], cwd=ROOT, capture_output=True, text=True)
    out = r.stdout + r.stderr
    return r.returncode, [l.strip() for l in out.splitlines() if "FAIL" in l and "assertions" not in l][:3]

path = os.path.join(ROOT, F)
orig = open(path, "rb").read()
rc, _ = run()
assert rc == 0, "baseline is not green"
killed = 0
for mid, edits, why in M:
    text = orig.decode("utf-8")
    for a, b, n in edits:
        assert text.count(a) == n, (mid, "anchor count", text.count(a))
        text = text.replace(a, b)
    assert text != orig.decode("utf-8"), (mid, "no change")
    open(path, "wb").write(text.encode("utf-8"))
    try:
        rc, rows = run()
    finally:
        open(path, "wb").write(orig)
    assert sha(open(path, "rb").read()) == sha(orig), "restore hash"
    killed += rc != 0
    print(("KILLED  " if rc != 0 else "SURVIVED"), mid, "-", why, "|", "; ".join(rows)[:110])
print("%d/%d killed" % (killed, len(M)))
sys.exit(0 if killed == len(M) else 1)
