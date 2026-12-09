--!load: src/core/Constants.lua, src/utils/Renderer.lua, src/utils/DataProvider.lua, src/FarmTabletUI.lua, src/FarmTabletManager.lua, src/apps/IncomeApp.lua
-- #237: the Worker Costs app's "Wages Accrued" row added each value of workerSystem.monthlyCosts
-- as a number. In Worker Costs that table is nested: monthlyCosts[farmId][workerKey] =
-- { name = ..., amount = ... }, so each value is a table and the addition raised a Lua error as
-- soon as one wage was accrued. The row must show the wages of the farm of the player who holds
-- the tablet, and only those.
--
-- THE ENTRY-POINT BAR. The drawer is reached the way FarmTabletUI:draw reaches it: through the
-- registry IncomeApp.lua fills at load (FarmTabletUI._appDrawers[FT.APP.WORKER_COSTS]). The
-- tablet is a recorder over the real FarmTabletUI methods; its data source is the real
-- FT_DataProvider, so the farm of the player comes from the real getPlayerFarmId. The world is a
-- stand-in for Worker Costs: a manager whose workerSystem.monthlyCosts has the shape Worker
-- Costs writes (src/WorkerSystem.lua, chargeWage and _accrueRow). Nothing here sums the table for the drawer.

local function group(name, fn)
    local ok, err = pcall(fn)
    if not ok then T.ok(name .. " [group crashed]", false, tostring(err)) end
end

g_i18n = { getText = function(_, key) return key end,
           formatMoney = function(_, amount) return "MONEY:" .. tostring(amount) end }

--- The tablet as the drawer sees it: the real FarmTabletUI behind a recorder.
local function tablet(withData)
    local ui = setmetatable({ isOpen = true, rows = {}, colors = {},
        system = { currentApp = FT.APP.WORKER_COSTS, data = withData ~= false and FT_DataProvider.new() or nil } },
        { __index = FarmTabletUI })
    ui.r = { appText = function() end, appRect = function() end }
    function ui:drawHelpPage() return false end
    function ui:drawAppHeader() return 500 end
    function ui:contentInner() return 0, 0, 200, 0 end
    function ui:getContentScrollY() return 0 end
    function ui:drawRule(y) return y - 4 end
    function ui:drawSection(y) return y - 10 end
    function ui:drawRow(y, label, value, labelC, valueC)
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

--- Draw the Worker Costs page for a player in farmId; book is workerSystem.monthlyCosts.
local function draw(farmId, book, withData)
    g_localPlayer = { getFarmId = function() return farmId end }
    g_currentMission.workerCostsManager = {
        workerSystem = { monthlyCosts = book, getActiveWorkers = function() return {} end },
    }
    local ui = tablet(withData)
    local ok, err = pcall(FarmTabletUI._appDrawers[FT.APP.WORKER_COSTS], ui)
    return ui, ok, err
end

-- The book as Worker Costs writes it: two workers of farm 1, one of farm 2.
local function book()
    return {
        [1] = { w1 = { name = "Ann", amount = 1200 }, w2 = { name = "Bo", amount = 850 } },
        [2] = { w9 = { name = "Cy", amount = 300 } },
    }
end

group("R reached", function()
    T.eq("R1 [reached] the Worker Costs drawer is in the registry IncomeApp.lua filled at load", type(FarmTabletUI._appDrawers[FT.APP.WORKER_COSTS]), "function")
end)

group("A the player's own farm", function()
    local ui, ok, err = draw(1, book())
    T.ok("A1 the page draws with a nested book (no Lua error): " .. tostring(err), ok)
    T.eq("A2 farm 1 shows its two workers' wages, 1200 + 850", ui.rows["Wages Accrued"], "MONEY:2050")
    T.eq("A3 the page still shows the rows around it", ui.rows["Active Workers"], "0")
    T.eq("A4 a wage owed is drawn in the warning colour", ui.colors["Wages Accrued"], FT.C.WARNING)
end)

group("B another farm is not added", function()
    local ui = draw(2, book())
    T.eq("B1 farm 2 shows its own 300, not the 2350 of both farms", ui.rows["Wages Accrued"], "MONEY:300")
    ui = draw(1, book())
    T.ok("B2 farm 1 does not take farm 2's 300", ui.rows["Wages Accrued"] ~= "MONEY:2350")
end)

group("C nothing accrued", function()
    local ui, ok = draw(3, book())
    T.ok("C1 a farm with no book draws", ok)
    T.eq("C2 a farm with no book shows 0", ui.rows["Wages Accrued"], "MONEY:0")
    T.eq("C3 nothing owed is drawn in the dim colour", ui.colors["Wages Accrued"], FT.C.TEXT_DIM)
    ui, ok = draw(1, {})
    T.ok("C4 an empty book draws", ok)
    T.eq("C5 an empty book shows 0", ui.rows["Wages Accrued"], "MONEY:0")
    ui, ok = draw(1, nil)
    T.ok("C6 no book draws", ok)
    T.eq("C7 no book shows 0", ui.rows["Wages Accrued"], "MONEY:0")
    ui, ok = draw(1, { [1] = {} })
    T.eq("C8 a farm with an empty book of workers shows 0", ok and ui.rows["Wages Accrued"], "MONEY:0")
end)

group("D rows that are not wages", function()
    local ui, ok = draw(1, { [1] = {
        a = { name = "Ann", amount = 500 },
        b = { name = "Bo" },
        c = { name = "Cy", amount = -40 },
        d = "text",
        f = 7,
    } })
    T.ok("D1 odd rows do not raise an error", ok)
    T.eq("D2 only a positive amount counts: 500", ui.rows["Wages Accrued"], "MONEY:500")
end)

group("E the farm of the player", function()
    local ui, ok = draw(2, book(), false)
    T.ok("E1 a tablet with no data source draws", ok)
    T.eq("E2 with no farm known nothing is added", ui.rows["Wages Accrued"], "MONEY:0")
    g_localPlayer = { getFarmId = function() return 2 end }
    g_currentMission.workerCostsManager = { workerSystem = { monthlyCosts = book(), getActiveWorkers = function() return {} end } }
    ui = tablet(true)
    FarmTabletUI._appDrawers[FT.APP.WORKER_COSTS](ui)
    T.eq("E3 the farm comes from the player the tablet belongs to", ui.rows["Wages Accrued"], "MONEY:300")
    g_localPlayer = nil
    ui = tablet(true)
    FarmTabletUI._appDrawers[FT.APP.WORKER_COSTS](ui)
    T.eq("E4 no player yet: no farm is guessed, so farm 1's wages are not shown", ui.rows["Wages Accrued"], "MONEY:0")
    g_localPlayer = { getFarmId = function() return 0 end }
    ui = tablet(true)
    FarmTabletUI._appDrawers[FT.APP.WORKER_COSTS](ui)
    T.eq("E5 a player with no farm (farm 0) shows 0", ui.rows["Wages Accrued"], "MONEY:0")
end)
