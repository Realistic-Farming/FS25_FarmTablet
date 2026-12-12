--!load: src/core/Constants.lua, src/utils/Renderer.lua, src/FarmTabletUI.lua, src/FarmTabletManager.lua, src/apps/SoilNutrientApp.lua
-- FT-238_soil_urgency_scale_test.lua: the Soil app compares Soil's urgency with limits on the
-- same scale (Realistic-Farming/FS25_FarmTablet#238).
--
-- THE BUG. Soil's getFieldUrgency returns a score from 0 to 100 (SoilFertilizer
-- src/SoilFertilitySystem.lua, "Calculate the urgency score (0-100)", ends in
-- math.min(100, (...) / 7 * 100)). The app's _urgencyLabel and _urgencyColor compared it with
-- 0.55 and 0.30, so every field with a score of 0.55 or more, which is nearly every field with
-- any need, drew the URGENT chip and the red tick. A field that is only a little short of N
-- (about 12 out of 100) read URGENT.
--
-- THE RULE (the maintainers' answer on #238): the same shares on the 100 scale. URGENT from 55,
-- WATCH from 30, OK below 30.
--
-- THE ENTRY-POINT BAR. The drawer is reached the way FarmTabletUI:draw reaches it, through
-- FarmTabletUI._appDrawers[FT.APP.SOIL_FERT]. The Soil system is a stand-in with the real
-- getFieldInfo shape; its getFieldUrgency returns the value each case sets. The renderer
-- records every drawn text and every filled rectangle with its colour; the chip and the left
-- tick are read from those records. Nothing of the drawer's own logic is replaced.

local function group(name, fn)
    local ok, err = pcall(fn)
    if not ok then T.ok(name .. " [group crashed]", false, tostring(err)) end
end

local function info(id)
    return {
        fieldId = id, fieldArea = 10, lastCrop = "WHEAT",
        nitrogen = { value = 9, status = "Poor" },
        phosphorus = { value = 50, status = "Good" },
        potassium = { value = 55, status = "Good" },
        pH = 6.8, pHStatus = "FIELD_REPORT", organicMatter = 4.5,
        weedPressure = 0, pestPressure = 0, diseasePressure = 0, shownDiseasePressure = 0,
        growthState = 4, needsFertilization = true,
    }
end

-- Draw the Soil app for the fields in `urg` (a list of { id =, u = } in the order given), and
-- return the texts and the coloured rectangles the drawer queued.
local function draw(urg, noUrgencyFn)
    local ui = setmetatable({ isOpen = true, texts = {}, rects = {}, _contentBtns = {} }, { __index = FarmTabletUI })
    local rows, values = {}, {}
    for _, f in ipairs(urg) do
        rows[#rows + 1] = { id = f.id, area = 10 }
        values[f.id] = f.u
    end
    ui.system = { currentApp = FT.APP.SOIL_FERT }
    ui.system.data = { getPlayerFarmId = function() return 1 end, getOwnedFields = function() return rows end }
    ui.r = setmetatable({
        appText = function(_, _, _, _, text, _, _, literal)
            ui.texts[#ui.texts + 1] = literal == true and tostring(text) or FT.l10nAuto(tostring(text))
        end,
        appRect = function(_, _, _, w, _, color) ui.rects[#ui.rects + 1] = { w = w, color = color } end,
    }, { __index = function() return function() return {} end end })
    function ui:drawHelpPage() return false end
    function ui:drawAppHeader() return 500 end
    function ui:contentInner() return 0, 0, 200, 0 end
    function ui:getContentScrollY() return 0 end
    function ui:drawRule(y) return y - 4 end
    function ui:drawSection(y) return y - 10 end
    function ui:setContentHeight() end
    function ui:drawInfoIcon() end
    function ui:drawScrollBar() end
    local soil = { isInitialized = true, getFieldInfo = function(_, id) return info(id) end }
    if not noUrgencyFn then soil.getFieldUrgency = function(_, id) return values[id] end end
    g_currentMission.soilFertilityManager = { soilSystem = soil }
    local ok, err = pcall(FarmTabletUI._appDrawers[FT.APP.SOIL_FERT], ui)
    g_currentMission.soilFertilityManager = nil
    if not ok then error(err, 0) end
    return ui
end

-- The chip word of the card for one field, and the colour of its left tick (the narrow
-- rectangle, FT.px(3) wide) and of its chip (the rectangle right after the card's two).
local function card(u)
    local ui = draw({ { id = 1, u = u } })
    local chip
    for _, t in ipairs(ui.texts) do
        if t == "URGENT" or t == "WATCH" or t == "OK" then chip = t break end
    end
    local tick
    for _, r in ipairs(ui.rects) do
        if math.abs(r.w - FT.px(3)) < 1e-9 then tick = r.color break end
    end
    return chip, tick
end

local function eq(name, u, chipWant, colWant)
    local chip, tick = card(u)
    T.eq(name .. " chip for urgency " .. tostring(u), chip, chipWant)
    T.ok(name .. " tick colour for urgency " .. tostring(u), tick == colWant)
end

group("R registry", function()
    T.eq("R1 [reached] the Soil drawer is in the registry", type(FarmTabletUI._appDrawers[FT.APP.SOIL_FERT]), "function")
    local chip, tick = card(12)
    T.ok("R2 [reached] the card draws a chip and a tick", chip ~= nil and tick ~= nil, tostring(chip))
end)

group("B the bug: a small need on the 0 to 100 scale", function()
    eq("B1 NAMED: only N short (about 12 of 100) is no URGENT:", 12, "OK", FT.C.POSITIVE)
    eq("B2 a score of 0.6, which is nearly nothing:", 0.6, "OK", FT.C.POSITIVE)
    eq("B3 a score of 1:", 1, "OK", FT.C.POSITIVE)
end)

group("L the limits, on the 0 to 100 scale", function()
    eq("L1 just under WATCH:", 29.9, "OK", FT.C.POSITIVE)
    eq("L2 NAMED: WATCH starts at 30:", 30, "WATCH", FT.C.WARNING)
    eq("L3 WATCH in the middle:", 42, "WATCH", FT.C.WARNING)
    eq("L4 just under URGENT:", 54.9, "WATCH", FT.C.WARNING)
    eq("L5 NAMED: URGENT starts at 55:", 55, "URGENT", FT.C.NEGATIVE)
    eq("L6 a large need:", 80, "URGENT", FT.C.NEGATIVE)
    eq("L7 the top of the scale:", 100, "URGENT", FT.C.NEGATIVE)
end)

group("D Soil gives no usable number", function()
    eq("D1 zero:", 0, "OK", FT.C.POSITIVE)
    eq("D2 nil (Soil answered nothing):", nil, "OK", FT.C.POSITIVE)
    eq("D3 a string that is not a number:", "x", "OK", FT.C.POSITIVE)
    eq("D4 a number sent as text:", "60", "URGENT", FT.C.NEGATIVE)
    local ui = draw({ { id = 1, u = 80 } }, true)
    local chip
    for _, t in ipairs(ui.texts) do
        if t == "URGENT" or t == "WATCH" or t == "OK" then chip = t break end
    end
    T.eq("D5 a Soil with no getFieldUrgency draws OK", chip, "OK")
end)

group("S the order is unchanged", function()
    local ui = draw({ { id = 1, u = 12 }, { id = 2, u = 70 }, { id = 3, u = 40 } })
    local order = {}
    for _, t in ipairs(ui.texts) do
        local n = t:match("^Field #(%d+)")
        if n then order[#order + 1] = n end
    end
    T.eq("S1 the most urgent field is first, as before", table.concat(order, ","), "2,3,1")
    local chips = {}
    for _, t in ipairs(ui.texts) do
        if t == "URGENT" or t == "WATCH" or t == "OK" then chips[#chips + 1] = t end
    end
    T.eq("S2 each card has its own chip, in that order", table.concat(chips, ","), "URGENT,WATCH,OK")
end)
