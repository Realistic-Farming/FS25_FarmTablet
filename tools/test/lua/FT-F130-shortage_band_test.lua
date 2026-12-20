--!load: src/core/Constants.lua, src/utils/Renderer.lua, src/utils/DataProvider.lua, src/FarmTabletUI.lua, src/apps/FinancialCockpitApp.lua
-- RSF-F130 W:35: in the Financial Cockpit a negative supported minimum is the shortage warning.
--
-- THE BUG. The cockpit read IncomeMod's one-period outlook and banded a predicted shortage "partial"
-- (the muted accent) whenever the outlook status was PARTIAL. IncomeMod sets PARTIAL whenever any input
-- is missing and always records at least one (src/EmergencyLoan.lua, forecastStatus), so in the game a
-- shortage never banded red: the outlook row read "Shortage $X" in the partial colour and the farm
-- health heart did not read Critical while IncomeMod offered an emergency loan. The brief
-- (RSF-F130-emergency-loan-WIZARD-BRIEF, "A negative supported minimum is the shortage warning; a
-- nonnegative partial estimate stays partial") and the Design answer of 2026-10-08 ("the supported
-- shortage warning must follow the existing F130 contract") both say the shortage stays a warning.
--
-- THE ENTRY-POINT BAR. The drawer is reached the way FarmTabletUI:draw reaches it: through the registry
-- FinancialCockpitApp.lua fills at load (FarmTabletUI._appDrawers[FT.APP.FINANCIAL_COCKPIT]). The tablet
-- is a recorder over the real FarmTabletUI methods; its data source is the real FT_DataProvider; the
-- owner is a stand-in for IncomeMod's getEmergencyLoanView with the shape src/EmergencyLoan.lua returns.
-- The bar reads what is drawn: the outlook row and its colour, and the farm health heart.
--
--   A  PARTIAL outlook, shortfall 5000, minimum -5000: red, text names the shortage, heart Critical
--   B  OK outlook, the same numbers: the same (unchanged control)
--   C  PARTIAL outlook with a negative minimum and no shortfall field: red, "Lowest cash"
--   D  PARTIAL outlook, nonnegative minimum: stays partial (the brief's other half), heart not Critical
--   E  OK outlook, nonnegative minimum: no shortage predicted, neutral
--   F  an outlook the owner marks UNAVAILABLE: unavailable, neutral, heart not Critical

local function group(name, fn)
    local ok, err = pcall(fn)
    if not ok then T.ok(name .. " [group crashed]", false, tostring(err)) end
end

local FARM = 1
local clock = 100000

g_localPlayer = { getFarmId = function() return FARM end }
g_farmManager = { getFarmById = function()
    return { getBalance = function() return 20000 end, loan = 0, name = "Test Farm" }
end }
g_currentMission.getIsServer = function() return true end
g_currentMission.timeGuard = nil
g_currentMission.stateLedger = nil
FinancialCockpit._bound = true   -- the history binding is not under test; a second bind is a no-op
getfenv = getfenv or function() return _G end   -- the bench has no getfenv; the cockpit reads companion globals through it

--- The owner's view, as src/EmergencyLoan.lua returns it for a farm with no emergency loan.
local function ownerView(o)
    return {
        version = 1, farmId = FARM, readiness = "READY",
        forecastStatus = o.status, minimumBalance = o.minimum, shortfall = o.shortfall,
        cash = 20000, nativeLoan = 0, outstanding = 0, principal = 0, accruedInterest = 0,
        expectedGrossIncome = 0, expectedNetIncome = 0,
        knownCosts = {}, estimatedCosts = {},
        missingInputs = (o.status == "PARTIAL") and { "SLEEP_SKIPS_REGULAR_PAYMENTS" } or {},
    }
end

--- The tablet as the drawer sees it: the real FarmTabletUI behind a recorder.
local function tablet()
    local ui = setmetatable({ isOpen = true, rows = {}, colors = {}, texts = {}, _contentBtns = {},
        system = { currentApp = FT.APP.FINANCIAL_COCKPIT, data = FT_DataProvider.new() } },
        { __index = FarmTabletUI })
    ui.r = {
        appText = function(_, _x, _y, _size, text, _align, color) ui.texts[tostring(text)] = color end,
        appRect = function() end,
        button = function() return {} end,
    }
    function ui:drawHelpPage() return false end
    function ui:drawAppHeader() return 500 end
    function ui:contentInner() return 0, 0, 200, 0 end
    function ui:getContentScrollY() return 0 end
    function ui:drawRule(y) return y - 4 end
    function ui:drawSection(y) return y - 10 end
    function ui:drawRow(y, label, value, _labelC, valueC)
        self.rows[tostring(label)] = tostring(value)
        self.colors[tostring(label)] = valueC
        return y - 10
    end
    function ui:drawBar(y) return y - 6 end
    function ui:setContentHeight() end
    function ui:drawInfoIcon() end
    function ui:drawScrollBar() end
    return ui
end

--- Draw the cockpit home page for a farm whose IncomeMod outlook is o.
local function draw(o)
    clock = clock + 5000   -- past the cockpit's one second snapshot cache
    g_currentMission.time = clock
    g_currentMission.incomeManager = { getEmergencyLoanView = function() return ownerView(o) end }
    local ui = tablet()
    local ok, err = pcall(FarmTabletUI._appDrawers[FT.APP.FINANCIAL_COCKPIT], ui)
    return ui, ok, err
end

local OUTLOOK = "One-period outlook"

group("R reached", function()
    T.eq("R1 [reached] the cockpit drawer is in the registry FinancialCockpitApp.lua filled at load",
        type(FarmTabletUI._appDrawers[FT.APP.FINANCIAL_COCKPIT]), "function")
end)

group("A a shortage under a PARTIAL outlook", function()
    local ui, ok, err = draw({ status = "PARTIAL", minimum = -5000, shortfall = 5000 })
    T.ok("A1 the page draws: " .. tostring(err), ok)
    T.eq("A2 the outlook row names the shortage and its size", ui.rows[OUTLOOK], "Shortage $5000")
    T.eq("A3 and is drawn red, the warning colour of a shortage", ui.colors[OUTLOOK], FT.C.NEGATIVE)
    T.ok("A4 the farm health heart reads Critical", ui.texts["Critical"] ~= nil)
    T.eq("A5 the heart chip text is drawn red", ui.texts["Critical"], FT.C.NEGATIVE)
end)

group("B a shortage under an OK outlook (control)", function()
    local ui, ok = draw({ status = "OK", minimum = -5000, shortfall = 5000 })
    T.ok("B1 the page draws", ok)
    T.eq("B2 the outlook row names the shortage", ui.rows[OUTLOOK], "Shortage $5000")
    T.eq("B3 red", ui.colors[OUTLOOK], FT.C.NEGATIVE)
    T.ok("B4 the heart reads Critical", ui.texts["Critical"] ~= nil)
end)

group("C a negative minimum with no shortfall field, PARTIAL", function()
    local ui, ok = draw({ status = "PARTIAL", minimum = -300, shortfall = nil })
    T.ok("C1 the page draws", ok)
    T.ok("C2 the row names the lowest cash: " .. tostring(ui.rows[OUTLOOK]),
        tostring(ui.rows[OUTLOOK]):find("Lowest cash", 1, true) ~= nil)
    T.eq("C3 red", ui.colors[OUTLOOK], FT.C.NEGATIVE)
    T.ok("C4 the heart reads Critical", ui.texts["Critical"] ~= nil)
end)

group("D a nonnegative PARTIAL estimate stays partial", function()
    local ui, ok = draw({ status = "PARTIAL", minimum = 2000, shortfall = 0 })
    T.ok("D1 the page draws", ok)
    T.eq("D2 the row reads Partial outlook", ui.rows[OUTLOOK], "Partial outlook")
    T.eq("D3 in the partial teaser colour, not red", ui.colors[OUTLOOK], FT.C.WARNING)
    T.eq("D4 the heart does not read Critical", ui.texts["Critical"], nil)
end)

group("E an OK outlook with no shortage", function()
    local ui, ok = draw({ status = "OK", minimum = 2000, shortfall = 0 })
    T.ok("E1 the page draws", ok)
    T.eq("E2 the row says no shortage is predicted", ui.rows[OUTLOOK], "No shortage predicted this period")
    T.eq("E3 neutral, not red", ui.colors[OUTLOOK], FT.C.MUTED)
    T.eq("E4 the heart does not read Critical", ui.texts["Critical"], nil)
end)

group("F an outlook the owner marks UNAVAILABLE", function()
    local ui, ok = draw({ status = "UNAVAILABLE", minimum = nil, shortfall = nil })
    T.ok("F1 the page draws", ok)
    T.eq("F2 the row reads Outlook unavailable", ui.rows[OUTLOOK], "Outlook unavailable")
    T.eq("F3 neutral", ui.colors[OUTLOOK], FT.C.MUTED)
    T.eq("F4 the heart does not read Critical", ui.texts["Critical"], nil)
end)
