--!load: src/core/Constants.lua, src/utils/Renderer.lua, src/FarmTabletUI.lua, src/FarmTabletManager.lua, src/apps/WorkshopApp.lua
-- The Workshop app's REPAIR VEHICLE button repairs through the engine.
--
-- Before: the click wrote spec_wearable.totalAmount (the paint wear) and a
-- field the engine does not have, called repairVehicle on the placeable (which
-- has none), and on a client sent VehicleRepairEvent, a class FS25 does not have.
-- The damage the app shows as "Wear" (spec_wearable.damage) never changed and
-- no repair price was charged. Now: the click sends the engine's own
-- WearableRepairEvent (as dataS/scripts/gui/WorkshopScreen.lua does), which the
-- server runs as Wearable:repairVehicle (charge the repair price, damage 0).
--
-- ENTRY POINT: the click goes through the drawer registered by WorkshopApp.lua
-- (FarmTabletUI._appDrawers[FT.APP.WORKSHOP]) and the onClick the drawer hands
-- to drawButton. The tablet UI is a recorder over the real FarmTabletUI.
-- The server side is a stand-in of the engine's WearableRepairEvent.run and
-- Wearable:repairVehicle (read from the decompiled engine), so a row can see
-- the damage and the money change.

local function group(name, fn)
    local ok, err = pcall(fn)
    if not ok then T.ok(name .. " [group crashed]", false, tostring(err)) end
end

-- Engine stand-ins -----------------------------------------------------------
local sent, dialogs
local money

local function vehicle(damage, price)
    local v = { spec_wearable = { damage = damage, totalAmount = 0.5, wearableComponents = {} } }
    function v:getFullName() return "Test Tractor" end
    function v:getRepairPrice() return price end
    function v:getOwnerFarmId() return v.ownerFarm or 1 end
    -- Wearable:repairVehicle (server): charge, then damage 0.
    function v:repairVehicle()
        money = money - self:getRepairPrice()
        self.spec_wearable.damage = 0
    end
    return v
end

WearableRepairEvent = { new = function(veh, atSellingPoint) return { vehicle = veh, atSellingPoint = atSellingPoint } end }
-- The server's run of the event (WearableRepairEvent:run).
local function serverRuns(evt) if evt.vehicle ~= nil and evt.vehicle.repairVehicle ~= nil then evt.vehicle:repairVehicle(evt.atSellingPoint) end end
local queued
local function flush() for _, e in ipairs(queued) do serverRuns(e) end queued = {} end
local function connect(mode)
    sent = {}; queued = {}
    if mode == "none" then g_client = nil; return end
    g_client = { getServerConnection = function() return { sendEvent = function(_, e) sent[#sent + 1] = e; if mode == "host" then serverRuns(e) elseif mode == "late" then queued[#queued + 1] = e end end } end }
end
InfoDialog = { show = function(t) dialogs[#dialogs + 1] = t end }
g_i18n = { getText = function(_, k) return k end }

local function setup(veh, farmId)
    dialogs = {}
    g_currentMission.time = 1000
    g_farmManager = { getFarmById = function(_, id) if id == 1 then return { money = money } elseif id == 2 then return { money = 5 } end end }
    g_currentMission.getIsServer = function() return true end
    g_currentMission.placeableSystem = { placeables = { { spec_workshop = {}, getOwnerFarmId = function() return farmId end } } }
    local data = { invalidated = 0 }
    function data:getPlayerFarmId() return farmId end
    function data:invalidate() self.invalidated = self.invalidated + 1 end
    function data:getNearbyVehicles()
        return { { vehicle = veh, name = "Test Tractor", distance = 5, fuelPct = 80, fuel = 400, fuelCap = 500,
                   wearPct = math.floor((veh.spec_wearable.damage or 0) * 100), opHours = 12 } }
    end
    local ui = setmetatable({ isOpen = true, system = { currentApp = FT.APP.WORKSHOP, data = data, workshopSelectedVehicle = veh },
        _contentBtns = {}, switched = 0 }, { __index = FarmTabletUI })
    ui.r = { appText = function() end, appRect = function() end, button = function() return {} end }
    function ui:drawHelpPage() return false end
    function ui:drawAppHeader() return 500 end
    function ui:contentInner() return 0, 0, 200, 0 end
    function ui:getContentScrollY() return 0 end
    function ui:drawRule(y) return y - 4 end
    function ui:drawSection(y) return y - 10 end
    ui.rowsDrawn = {}
    function ui:drawRow(y, l, val) self.rowsDrawn[#self.rowsDrawn + 1] = tostring(l) .. "=" .. tostring(val) return y - 10 end
    function ui:drawBar(y) return y - 6 end
    function ui:setContentHeight() end
    function ui:drawInfoIcon() end
    function ui:drawScrollBar() end
    function ui:switchApp() self.switched = self.switched + 1 end
    function ui:drawButton(y, label, color, opts) ui.repair = opts and opts.onClick; return y, {} end
    return ui
end
local function click(veh, farmId)
    local ui = setup(veh, farmId or 1)
    FarmTabletUI._appDrawers[FT.APP.WORKSHOP](ui)
    return ui
end

group("R registry", function()
    T.eq("R1 [reached] the Workshop drawer is in the registry WorkshopApp.lua filled at load", type(FarmTabletUI._appDrawers[FT.APP.WORKSHOP]), "function")
end)

group("S single player / host: the repair reaches the engine", function()
    money = 10000; connect("host")
    local v = vehicle(0.8, 1500)
    local ui = click(v)
    T.ok("S1 [reached] the REPAIR VEHICLE button is drawn for a vehicle at 80% damage and a farm workshop", type(ui.repair) == "function")
    ui.repair()
    T.eq("S2 one WearableRepairEvent goes to the server connection", #sent, 1)
    T.ok("S3 the event names the selected vehicle", sent[1] and sent[1].vehicle == v)
    T.eq("S4 the damage the app shows as Wear is now 0", v.spec_wearable.damage, 0)
    T.eq("S5 the engine's repair price was charged once", money, 8500)
    T.eq("S6 the tablet refreshes its data and redraws", ui.system.data.invalidated .. "/" .. ui.switched, "1/1")
    T.eq("S7 the paint wear field the old code zeroed is left alone", v.spec_wearable.totalAmount, 0.5)
end)

group("C pure client: the event is the engine's, the server does the work", function()
    money = 10000; connect("client")
    local v = vehicle(0.5, 400)
    click(v).repair()
    T.eq("C1 one event sent", #sent, 1)
    T.ok("C2 it is a WearableRepairEvent for the vehicle, at a selling point as the workshop screen sends it", sent[1] and sent[1].vehicle == v and sent[1].atSellingPoint == true)
    T.eq("C3 nothing is applied on the client: no money change, damage untouched until the server's broadcast", money .. "/" .. v.spec_wearable.damage, "10000/0.5")
end)

group("M not enough money", function()
    money = 100; connect("host")
    local v = vehicle(0.8, 1500)
    local ui = click(v)
    ui.repair()
    T.eq("M1 no event is sent", #sent, 0)
    T.eq("M2 the engine's not-enough-money message is shown", dialogs[1], "shop_messageNotEnoughMoneyToBuy")
    T.ok("M3 nothing changed", v.spec_wearable.damage == 0.8 and money == 100 and ui.system.data.invalidated == 0)
    money = 1500
    click(v).repair()
    T.eq("M4 exactly the price is enough", #sent, 1)
end)

group("E edges", function()
    money = 10000; connect("none")
    local v = vehicle(0.8, 1500)
    local ui = click(v)
    local ok = pcall(ui.repair)
    T.ok("E1 no client connection: no error, nothing sent, nothing refreshed", ok and #sent == 0 and ui.system.data.invalidated == 0 and v.spec_wearable.damage == 0.8)
    connect("host")
    local noRepair = { spec_wearable = { damage = 0.8 }, getRepairPrice = function() return 1 end, getOwnerFarmId = function() return 1 end }
    function noRepair:getFullName() return "X" end
    local ui2 = click(noRepair)
    local ok2 = pcall(ui2.repair)
    T.ok("E2 a vehicle without the repair function: no error, nothing sent", ok2 and #sent == 0)
    local ev = WearableRepairEvent
    WearableRepairEvent = nil
    local ui3 = click(vehicle(0.8, 10))
    local ok3 = pcall(ui3.repair)
    WearableRepairEvent = ev
    T.ok("E3 the event class missing: no error, nothing sent", ok3 and #sent == 0)
    local v4 = vehicle(0.01, 10)
    local ui4 = click(v4)
    T.ok("E4 at 2% wear or less the button is not drawn (unchanged)", ui4.repair == nil)
    local ui5 = click(vehicle(0.8, 10), 2)
    ui5.system.data.getPlayerFarmId = function() return 1 end
    ui5.repair = nil
    g_currentMission.placeableSystem.placeables[1].getOwnerFarmId = function() return 2 end
    FarmTabletUI._appDrawers[FT.APP.WORKSHOP](ui5)
    T.ok("E5 a workshop of another farm: no button (unchanged)", ui5.repair == nil)
end)

group("P delayed server answer, and the owner farm", function()
    money = 10000; connect("late")
    local v = vehicle(0.8, 1500)
    local ui = click(v)
    local firstRepair = ui.repair
    firstRepair()
    T.eq("P1 a client: one event sent, the repair not yet applied", #sent .. "/" .. v.spec_wearable.damage, "1/0.8")
    -- The page is drawn again before the server answers: no button, a note, so no second charge.
    ui.repair = nil; ui.rowsDrawn = {}
    FarmTabletUI._appDrawers[FT.APP.WORKSHOP](ui)
    T.ok("P2 while the answer is out the button is not drawn", ui.repair == nil)
    firstRepair()
    T.eq("P2b a second click on the old handler while the answer is out sends nothing", #sent, 1)
    flush()
    T.eq("P3 the server's answer charges once", money, 8500)
    g_currentMission.time = 1000 + 5001
    v.spec_wearable.damage = 0.8
    ui.repair = nil
    FarmTabletUI._appDrawers[FT.APP.WORKSHOP](ui)
    T.ok("P4 after 5 s with the damage still there the button is back (the server refused)", type(ui.repair) == "function")
    -- A vehicle of another farm: that farm's money decides.
    g_currentMission.time = 1000
    money = 10000; connect("host")
    local other = vehicle(0.8, 1500); other.ownerFarm = 2
    click(other, 1).repair()
    T.ok("P5 the owner farm cannot pay: nothing sent, message shown, though the player's farm could", #sent == 0 and dialogs[1] == "shop_messageNotEnoughMoneyToBuy")
    local noPrice = vehicle(0.8, 1); noPrice.getRepairPrice = nil
    click(noPrice).repair()
    T.eq("P6 a vehicle with no repair price: nothing sent", #sent, 0)
end)
