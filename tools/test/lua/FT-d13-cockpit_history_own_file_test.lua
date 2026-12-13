--!load: src/core/Constants.lua, src/utils/Renderer.lua, src/FarmTabletUI.lua, src/apps/FinancialCockpitApp.lua
-- FT-d13-cockpit_history_own_file_test.lua: the Financial Cockpit keeps its monthly history across a
-- save and a reload when StateLedger is absent.
--
-- THE BUG. The history was saved only through a StateLedger module. Without StateLedger the cockpit
-- still bound, still recorded every closed month (Time Guard's month accrual), and showed the rows;
-- but nothing wrote them, so each reload started with an empty history. bind() also set its bound flag
-- whether or not the ledger took the module.
--
-- THE BAR goes through the real entry points: FinancialCockpit.bind (what the tablet calls), the month
-- accrual Time Guard settles (onSettle, which samples every farm), the career save
-- (FSCareerMissionInfo.saveToXMLFile, which the cockpit hooks), and a second bind on a new session.
-- The XML file is a recorder behind the engine's object API (XMLFile.create / load).

local saved = { XMLFile = XMLFile, fileExists = fileExists, getfenv = getfenv, FSCareerMissionInfo = FSCareerMissionInfo,
  g_farmManager = g_farmManager, g_currentMission = g_currentMission }
local DIR = "/save"
local disk, accrual, ledgerModule
local session = 0

XMLFile = {}
local XML = {}
XML.__index = XML
local open = 0   -- XML objects created or loaded and not yet deleted
local function newXml(path, props) open = open + 1 return setmetatable({ path = path, props = props or {} }, XML) end
function XMLFile.create(_n, path) return newXml(path) end
function XMLFile.load(_n, path) if disk[path] == nil then return nil end
  local p = {} for k, v in pairs(disk[path]) do p[k] = v end return newXml(path, p) end
function XML:setString(k, v) self.props[k] = tostring(v) end
function XML:setInt(k, v) self.props[k] = tostring(v) end
function XML:getString(k, d) local v = self.props[k] if v == nil then return d end return v end
function XML:hasProperty(key)
  for k in pairs(self.props) do
    if k == key or k:sub(1, #key + 1) == key .. "." or k:sub(1, #key + 1) == key .. "#" then return true end
  end
  return false
end
function XML:save() local p = {} for k, v in pairs(self.props) do p[k] = v end disk[self.path] = p end
function XML:delete() open = open - 1 end
fileExists = function(path) return disk[path] ~= nil end

local farm = { farmId = 1 }
g_farmManager = { getFarms = function() return { farm } end, getFarmById = function(_, id) if id == 1 then return farm end end }
local balance, loan = 250000.5, 40000
FSCareerMissionInfo = { saveToXMLFile = function() end }
local warned = 0

-- The sampler reads balance and loan through the tablet's data provider (g_FarmTablet in the mod's scope).
local provider = { system = { data = { getBalance = function() return balance end, getLoan = function() return loan end } } }
getfenv = getfenv or function() return _G end   -- the bench has no getfenv; the mod reads g_FarmTablet through it
local env = getfenv(0)
env.g_FarmTablet = provider

--- A new game session: the history in memory is gone, the cockpit is not bound, the mission is new.
local function newSession(opts)
  opts = opts or {}
  accrual, ledgerModule = nil, nil
  FinancialCockpit._bound = false
  FinancialCockpit._ownFile = false
  FinancialCockpit.getHistory().monthly = {}
  FinancialCockpit.getHistory().yearly = {}
  g_currentMission = {
    time = 0,
    missionInfo = opts.noDir and {} or { savegameDirectory = DIR },
    getIsServer = function() return opts.client ~= true end,
    timeGuard = (not opts.noClock) and { registerAccrual = function(_, id, def) accrual = def return true end } or nil,
    stateLedger = opts.ledger and { registerModule = function(_, id, m) ledgerModule = m return opts.refuse ~= true end } or nil,
  }
end
local function closeMonth(year, period) accrual.onSettle({ year = year, period = period }) end
local function rows() return FinancialCockpit.getHistory().monthly end
local FILE = DIR .. "/" .. tostring(FinancialCockpit.OWN_FILE)

-- ── A. record, save, reload (no StateLedger) ─────────────────────────────────
disk = {}
newSession()
T.ok("A1 bind succeeds with Time Guard and no StateLedger", FinancialCockpit.bind() == true)
T.ok("A2 an accrual is registered", accrual ~= nil)
closeMonth(2, 4)
closeMonth(2, 5)
T.eq("A3 two months are recorded", #rows(), 2)
FSCareerMissionInfo.saveToXMLFile()
T.ok("A4 the career save writes the history file", disk[FILE] ~= nil)

newSession()
T.eq("A5 a new session starts empty", #rows(), 0)
FinancialCockpit.bind()
T.eq("A6 after the reload the two months are back", #rows(), 2)
local r = rows()[1]
T.eq("A7 the month", r and r.monthIndex, 3)
T.eq("A8 the farm", r and r.farmId, 1)
T.eq("A9 the balance is exact", r and r.closingBalance, 250000.5)
T.eq("A10 the loan", r and r.loan, 40000)
T.eq("A11 the debt basis", r and r.debtBasis, "NATIVE_ONLY")
T.eq("A12 the second month", rows()[2] and rows()[2].monthIndex, 4)

-- a third month on the reloaded history, saved and reloaded again
balance = 260000
closeMonth(2, 6)
FSCareerMissionInfo.saveToXMLFile()
newSession()
FinancialCockpit.bind()
T.eq("A13 three months after a second reload", #rows(), 3)
T.eq("A14 the newest balance", rows()[3] and rows()[3].closingBalance, 260000)
balance = 250000.5

-- the snapshot flag the page reads: history is kept, so it is not "No StateLedger"
T.ok("A15 the page does not say there is no place for history", FinancialCockpit._ownFile == true)

-- ── B. years rolled up from old months, and per-source flows, survive ────────
newSession()
FinancialCockpit.bind()
local hist = FinancialCockpit.getHistory()
hist.monthly = {}
hist.yearly = { { year = 1, farmId = 1, debtBasis = "COMPLETE", yearEndBalance = 1234567.25, yearEndLoan = 10, yearEndDebt = 12,
                  perSourceFlowSums = { wages = -500.5, sales = 9000 } } }
hist.monthly[1] = { year = 2, monthIndex = 1, farmId = 1, closingBalance = 5, loan = 0, nativeLoan = 0, emergencyDebt = 0,
                    totalDebt = 0, debtBasis = "COMPLETE", flowBasis = "UNAVAILABLE", perSourceFlowTotals = { fuel = -20.25 } }
FSCareerMissionInfo.saveToXMLFile()
newSession()
FinancialCockpit.bind()
local y = FinancialCockpit.getHistory().yearly[1]
T.eq("B1 the yearly row is back", y and y.yearEndBalance, 1234567.25)
T.eq("B2 its flow sums", y and y.perSourceFlowSums.wages, -500.5)
T.eq("B3 and the second one", y and y.perSourceFlowSums.sales, 9000)
local m = rows()[1]
T.eq("B4 a monthly flow total", m and m.perSourceFlowTotals.fuel, -20.25)
T.eq("B5 a text field", m and m.flowBasis, "UNAVAILABLE")

-- ── C. when StateLedger carries the history, the own file is not used ────────
disk = {}
newSession({ ledger = true })
FinancialCockpit.bind()
T.ok("C1 the ledger module is registered", ledgerModule ~= nil)
T.eq("C2 the cockpit is not in own-file mode", FinancialCockpit._ownFile, false)
closeMonth(2, 4)
FSCareerMissionInfo.saveToXMLFile()
T.eq("C3 the career save writes no own file", disk[FILE], nil)
local saved = ledgerModule.serialize()
T.eq("C4 the ledger block carries the month", #saved.monthly, 1)

-- ── D. no file, no clock, a client, no savegame folder ───────────────────────
disk = {}
newSession()
T.ok("D1 a first load with no file binds", FinancialCockpit.bind() == true)
T.eq("D2 and starts empty", #rows(), 0)

disk = {}
newSession({ noClock = true })
T.ok("D3 without Time Guard nothing binds", FinancialCockpit.bind() == false)
FSCareerMissionInfo.saveToXMLFile()
T.eq("D4 and nothing is written", disk[FILE], nil)

disk = {}
newSession({ client = true })
FinancialCockpit.bind()
FinancialCockpit._ownFile = true
FSCareerMissionInfo.saveToXMLFile()
T.eq("D5 a client never writes the file", disk[FILE], nil)

disk = {}
newSession({ noDir = true })
T.ok("D6 without a savegame folder the bind is retried, not marked done", FinancialCockpit.bind() == false and FinancialCockpit._bound == false)
g_currentMission.missionInfo = { savegameDirectory = DIR }
T.ok("D7 and it binds once the folder is known", FinancialCockpit.bind() == true)

-- a corrupt file (a row with no year) is skipped, the rest loads
disk = { [FILE] = { ["financialHistory.monthly.row(0)#monthIndex"] = "3",
                    ["financialHistory.monthly.row(1)#year"] = "2", ["financialHistory.monthly.row(1)#monthIndex"] = "4",
                    ["financialHistory.monthly.row(1)#farmId"] = "1" } }
newSession()
FinancialCockpit.bind()
T.eq("D8 a row with no year is dropped, a good row stays", #rows(), 1)
-- a number field that is not a number is nil, not a crash
disk = { [FILE] = { ["financialHistory.monthly.row(0)#year"] = "2", ["financialHistory.monthly.row(0)#monthIndex"] = "4",
                    ["financialHistory.monthly.row(0)#closingBalance"] = "abc" } }
newSession()
T.ok("D9 a text number does not crash the bind", pcall(FinancialCockpit.bind))
T.eq("D10 and the balance is nil", rows()[1] and rows()[1].closingBalance, nil)

-- a client never reads the host's file
disk = { [FILE] = { ["financialHistory.monthly.row(0)#year"] = "2", ["financialHistory.monthly.row(0)#monthIndex"] = "4", ["financialHistory.monthly.row(0)#farmId"] = "1" } }
newSession({ client = true })
FinancialCockpit.bind()
T.eq("D11 a client does not read the file", #rows(), 0)

-- ── E. StateLedger added to a save that kept its history in the own file ─────
disk = { [FILE] = { ["financialHistory.monthly.row(0)#year"] = "2", ["financialHistory.monthly.row(0)#monthIndex"] = "4",
                    ["financialHistory.monthly.row(0)#farmId"] = "1", ["financialHistory.monthly.row(0)#closingBalance"] = "777" } }
newSession({ ledger = true })
FinancialCockpit.bind()
ledgerModule.deserialize(nil)   -- the ledger has no block for us
T.eq("E1 an empty ledger block takes the own file's history once", #rows(), 1)
T.eq("E2 with its balance", rows()[1] and rows()[1].closingBalance, 777)
T.eq("E3 and the ledger still carries it from now on", #ledgerModule.serialize().monthly, 1)
newSession({ ledger = true })
FinancialCockpit.bind()
ledgerModule.deserialize({ version = 1, monthly = { { year = 3, monthIndex = 1, farmId = 1, debtBasis = "COMPLETE" } }, yearly = {} })
T.eq("E4 a ledger block with rows wins over the file", rows()[1] and rows()[1].year, 3)

-- a ledger that refuses the module (registerModule returns false): the own file keeps the history
disk = {}
newSession({ ledger = true, refuse = true })
FinancialCockpit.bind()
T.eq("E5 a refused module puts the cockpit in own-file mode", FinancialCockpit._ownFile, true)
accrual.onSettle({ year = 2, period = 4 })
FSCareerMissionInfo.saveToXMLFile()
T.ok("E6 and the career save writes the file", disk[FILE] ~= nil)

-- the page flag stays off while the savegame folder is unknown
disk = {}
newSession({ noDir = true })
FinancialCockpit.bind()
T.eq("E7 an unbound cockpit does not claim its history is kept", FinancialCockpit._ownFile, false)

T.eq("Z1 every XML object that was opened was deleted", open, 0)
env.g_FarmTablet = nil
XMLFile, fileExists, getfenv, FSCareerMissionInfo = saved.XMLFile, saved.fileExists, saved.getfenv, saved.FSCareerMissionInfo
g_farmManager, g_currentMission = saved.g_farmManager, saved.g_currentMission
