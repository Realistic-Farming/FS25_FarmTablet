--!load: src/core/Constants.lua, src/utils/Renderer.lua, src/FarmTabletUI.lua, src/FarmTabletManager.lua, src/apps/SoilNutrientApp.lua
-- FT-legume_no_n_advice_test.lua: the Soil app gives no N advice while Soil
-- Fertilizer says the field's nitrogen is exempt (SoilFertilizer#1192).
--
-- THE BUG. _buildTreatments compared the field's N with the crop's N target for
-- every crop and wrote "Apply UREA or UAN32" (red) or "Apply AMS or AN" (yellow),
-- on a standing soybean or pea too, and the N bar showed the reading against that
-- target.
--
-- THE RULE (maintainer decisions on SoilFertilizer#1192, 2026-12-04): Soil publishes the
-- exemption in getFieldInfo as `nitrogenExempt`; the tablet keeps no crop list and
-- no growth-state rule of its own. A Soil that publishes no such field gets the
-- old advice. While exempt: no N plan row, the N bar shows the reading alone on
-- the 0-100 soil scale in a neutral colour. A merged card whose lead farmland is
-- exempt takes its N figures from the first other member that is not exempt.
--
-- THE SOIL STAND-IN has the shape of getFieldInfo in the draft SoilFertilizer#1200
-- at e42fdf1a: `nitrogenExempt` is a boolean beside `nitrogen = { value, status }`;
-- while it is true the N status is "Good" and low N does not set
-- needsFertilization. Soil's development has no `nitrogenExempt` key at all. The
-- constants are the values of that commit's Constants.lua (STATUS_THRESHOLDS,
-- PPM_DISPLAY, CROP_NUTRIENT_TARGETS).
--
-- The drawer is reached the way FarmTabletUI:draw reaches it, through
-- FarmTabletUI._appDrawers[FT.APP.SOIL_FERT]. Every text is recorded as the real
-- renderer queues it (through FT.l10nAuto), and every metric bar with its fill and
-- colour.

local function group(name, fn)
    local ok, err = pcall(fn)
    if not ok then T.ok(name .. " [group crashed]", false, tostring(err)) end
end

local SC = {
    STATUS_THRESHOLDS = { nitrogen = { poor = 30, fair = 50 }, phosphorus = { poor = 25, fair = 40 }, potassium = { poor = 20, fair = 40 } },
    PPM_DISPLAY = { N = 3.0, P = 0.6, K = 4.0 },
    -- one N product and its base rate, so a row carries a total for the area
    FERTILIZER_PROFILES = { UREA = { N = 154.6, P = 0.00, K = 0.00 } },
    SPRAYER_RATE = { BASE_RATES = { UREA = { value = 168.0, unit = "dry" } } },
}
local TARGETS = {
    soybean = { N = { min = 15, opt = 30 }, P = { min = 30, opt = 50 }, K = { min = 35, opt = 55 } },
    wheat   = { N = { min = 35, opt = 55 }, P = { min = 25, opt = 40 }, K = { min = 25, opt = 40 } },
}

local NO_KEY = {}   -- opts.exempt = NO_KEY: a Soil without the field (development)

local function status(v, poor, good) if v < poor then return "Poor" elseif v < good then return "Fair" end return "Good" end

-- getFieldInfo's answer
local function soilInfo(opts)
    local n, p, k = opts.n or 10, opts.p or 50, opts.k or 55
    local ct = opts.targets or TARGETS.soybean
    local exempt = opts.exempt
    if exempt == nil then exempt = false end
    local isExempt = exempt == true
    local info = {
        fieldId = opts.id or 1, fieldArea = opts.area or 10, lastCrop = opts.crop or "SOYBEAN", cropTargets = ct,
        nitrogen = { value = n, status = opts.nStatus or (isExempt and "Good") or status(n, 30, math.min(50, ct.N.opt)) },
        phosphorus = { value = p, status = status(p, 25, math.min(40, ct.P.opt)) },
        potassium = { value = k, status = status(k, 20, math.min(40, ct.K.opt)) },
        pH = 6.8, pHStatus = "FIELD_REPORT", organicMatter = 4.5,
        weedPressure = 0, pestPressure = 0, diseasePressure = 0, shownDiseasePressure = 0,
        growthState = opts.growthState or 4,
        needsFertilization = ((not isExempt) and n < 30) or p < 25 or k < 20,
    }
    if exempt ~= NO_KEY then info.nitrogenExempt = exempt end
    return info
end

local function tablet(rows, infos, noSC)
    local ui = setmetatable({ isOpen = true, texts = {}, bars = {}, _contentBtns = {} }, { __index = FarmTabletUI })
    ui.system = { currentApp = FT.APP.SOIL_FERT }
    ui.system.data = { getPlayerFarmId = function() return 1 end, getOwnedFields = function() return rows end }
    ui.r = setmetatable({
        appText = function(_, _, _, _, text, _, _, literal)
            ui.texts[#ui.texts + 1] = literal == true and tostring(text) or FT.l10nAuto(tostring(text))
        end,
        progressBar = function(_, _, _, _, value, maxVal, color) ui.bars[#ui.bars + 1] = { fill = value / maxVal, color = color } end,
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
    ui.mgr = {
        soilSystem = { isInitialized = true, getFieldInfo = function(_, id) return infos[id] end },
        settings = { enabled = true },
        SoilConstants = (not noSC) and SC or nil,
    }
    return ui
end

local function redraw(ui)
    ui.texts, ui.bars = {}, {}
    g_currentMission.soilFertilityManager = ui.mgr
    local ok, err = pcall(FarmTabletUI._appDrawers[FT.APP.SOIL_FERT], ui)
    g_currentMission.soilFertilityManager = nil
    if not ok then error(err, 0) end
    return ui
end

-- What the (first) card shows. N is the first metric bar.
local function read(ui)
    local out = { plan = {} }
    local inPlan = false
    for i, t in ipairs(ui.texts) do
        if t == "N" and not inPlan and out.nValue == nil then out.nValue = ui.texts[i + 1] end
        if t == "P" and not inPlan and out.pValue == nil then out.pValue = ui.texts[i + 1] end
        if inPlan then out.plan[#out.plan + 1] = t end
        if t == "TREATMENT PLAN" then inPlan = true end
    end
    for i, t in ipairs(out.plan) do
        if t == "N" then out.nRow = out.plan[i + 1] end
        if t == "P" then out.pRow = out.plan[i + 1] end
        if t == "K" then out.kRow = out.plan[i + 1] end
    end
    out.planText = table.concat(out.plan, " / ")
    out.nBar, out.pBar = ui.bars[1], ui.bars[2]
    for _, t in ipairs(ui.texts) do if t == "FERT" then out.fert = true end end
    return out
end

local function draw(opts)
    local ui = tablet({ { id = 1, area = 10 } }, { [1] = soilInfo(opts) }, opts.noSC)
    return read(redraw(ui)), ui
end

local UREA = "Apply UREA or UAN32"
local AMS  = "Apply AMS or AN"
local CLEAR = "All clear - no treatment needed."
local function starts(s, prefix) return type(s) == "string" and s:sub(1, #prefix) == prefix end
-- with Soil constants the rows carry rates; without them they are the plain sentences
local function isRed(r) return starts(r, "UREA") or r == UREA end
local function isYellow(r) return starts(r, "AMS") or r == AMS end

group("R registry", function()
    T.eq("R1 [reached] the Soil drawer is in the registry", type(FarmTabletUI._appDrawers[FT.APP.SOIL_FERT]), "function")
end)

group("O Soil publishes no field (development): the old advice", function()
    local d = draw({ exempt = NO_KEY, n = 10 })
    T.ok("O1 soybean N 10: the red N row", isRed(d.nRow), d.planText)
    T.eq("O2 the N value is reading and target", d.nValue, "30 / 90 ppm")
    T.near("O3 the N bar is the reading against the target", d.nBar.fill, 10 / 30)
    T.ok("O4 the N bar takes Soil's status colour (Poor)", d.nBar.color == FT.C.NEGATIVE)
    T.ok("O5 FERT chip follows needsFertilization", d.fert == true)
    d = draw({ exempt = NO_KEY, n = 25 })
    T.ok("O6 soybean N 25: the yellow N row", isYellow(d.nRow), d.planText)
    T.ok("O7 no field, pea: the N row (no crop list stands in)", draw({ exempt = NO_KEY, crop = "PEA" }).nRow ~= nil)
    T.ok("O8 no field, green bean: the N row", draw({ exempt = NO_KEY, crop = "GREENBEAN" }).nRow ~= nil)
    d = draw({ exempt = NO_KEY, n = 10, noSC = true })
    T.eq("O9 no field, no Soil constants: the plain red sentence", d.nRow, UREA)
end)

group("F the field is false: the old advice", function()
    for _, crop in ipairs({ "SOYBEAN", "PEA", "GREENBEAN", "WHEAT" }) do
        local d = draw({ exempt = false, crop = crop })
        T.ok("F1 " .. crop .. " flag false: the N row", d.nRow ~= nil, d.planText)
        T.eq("F2 " .. crop .. " flag false: reading and target", d.nValue, "30 / 90 ppm")
    end
    -- state 1 (sown, not up) and the cut state: Soil says false, the tablet asks nothing else
    T.ok("F3 sown soybean at state 1, flag false: the N row", draw({ exempt = false, growthState = 1 }).nRow ~= nil)
    T.ok("F4 harvested soybean, flag false: the N row", draw({ exempt = false, growthState = 9 }).nRow ~= nil)
end)

group("S the status word does not decide", function()
    -- Soil's Good starts at min(50, target): wheat at 52 of 55 is "Good" and still gets the yellow row
    local d = draw({ exempt = false, crop = "WHEAT", targets = TARGETS.wheat, n = 52 })
    T.ok("S1 flag false, status Good, N below target: the yellow N row", isYellow(d.nRow), d.planText)
    T.ok("S2 and Soil's status colour", d.nBar.color == FT.C.POSITIVE)
    d = draw({ exempt = NO_KEY, n = 25 })
    T.ok("S3 no field, status Poor: Soil's status colour", d.nBar.color == FT.C.NEGATIVE)
end)

group("T only the boolean true counts", function()
    for i, v in ipairs({ 1, "true", "false", {} }) do
        local d = draw({ exempt = v })
        T.ok("T1." .. i .. " a " .. type(v) .. " value is not true: the N row", d.nRow ~= nil, d.planText)
        T.eq("T2." .. i .. " a " .. type(v) .. " value: reading and target", d.nValue, "30 / 90 ppm")
    end
end)

group("E the field is true: no N advice", function()
    local d = draw({ exempt = true, n = 10 })
    T.eq("E1 [reached] the card drew its treatment plan", d.plan[1] ~= nil, true)
    T.eq("E2 soybean N 10: no N row", d.nRow, nil)
    T.eq("E3 with only N short the plan is the all-clear", d.planText, "- / " .. CLEAR)
    T.eq("E4 the N value is the reading alone, in ppm", d.nValue, "30 ppm")
    T.near("E5 the N bar is the reading on the 0 to 100 soil scale", d.nBar.fill, 0.10)
    T.ok("E6 the N bar is neutral, not Soil's status colour", d.nBar.color == FT.C.TEXT_DIM)
    T.ok("E7 no FERT chip when Soil asks for nothing", d.fert ~= true)
    T.eq("E8 the P value keeps reading and target", d.pValue, "30 / 30 ppm")
    d = draw({ exempt = true, n = 25 })
    T.eq("E9 soybean N 25 (the yellow band): no N row", d.nRow, nil)
    d = draw({ exempt = true, n = 10, p = 5, k = 30 })
    T.eq("E10 low P and K: still no N row", d.nRow, nil)
    T.ok("E11 low P keeps its row", d.pRow ~= nil, d.planText)
    T.ok("E12 K below target keeps its row", d.kRow ~= nil, d.planText)
    T.near("E13 the P bar is still measured against its target", d.pBar.fill, 5 / 50)
    T.ok("E14 FERT chip still follows needsFertilization (low P)", d.fert == true)
    T.eq("E15 pea: no N row", draw({ exempt = true, crop = "PEA" }).nRow, nil)
    T.eq("E16 the flag drives it, not the crop: wheat with the flag true is quiet", draw({ exempt = true, crop = "WHEAT", targets = TARGETS.wheat }).nRow, nil)
    T.eq("E17 no Soil constants visible: still no N row", draw({ exempt = true, noSC = true }).nRow, nil)
    -- another status word (a Soil that keeps the word and only publishes the flag)
    d = draw({ exempt = true, n = 5, nStatus = "Poor" })
    T.ok("E19 flag true with status Poor: the bar is still neutral", d.nBar.color == FT.C.TEXT_DIM)
    T.eq("E20 and still no N row", d.nRow, nil)
    T.near("E18 a reading over the scale fills the bar once", draw({ exempt = true, n = 140 }).nBar.fill, 1.0)
end)

group("N the tablet keeps no crop rule", function()
    local saved, asked = g_fruitTypeManager, 0
    g_fruitTypeManager = setmetatable({}, { __index = function() asked = asked + 1; return function() return nil end end })
    local ok, a = pcall(draw, { exempt = true })
    local ok2, b = pcall(draw, { exempt = false })
    g_fruitTypeManager = saved
    T.ok("N1 both draws run", ok and ok2, tostring(a) .. " " .. tostring(b))
    T.eq("N2 the Soil card asks no fruit type for its N advice", asked, 0)
end)

group("H after harvest the advice comes back on the open tablet", function()
    local infos = { [1] = soilInfo({ exempt = true }) }
    local ui = tablet({ { id = 1, area = 10 } }, infos)
    local savedTime = g_time
    g_time = 100000
    T.eq("H1 standing: no N row", read(redraw(ui)).nRow, nil)
    infos[1] = soilInfo({ exempt = false, growthState = 9 })
    g_time = 103000
    local d = read(redraw(ui))
    T.ok("H2 the next refresh after harvest shows the N row", isRed(d.nRow), d.planText)
    T.eq("H3 and the target again", d.nValue, "30 / 90 ppm")
    g_time = savedTime
end)

group("M a merged block: N is judged where it still counts", function()
    local rows = { { id = 1, area = 20, memberIds = { 1, 2, 3 } } }
    local function block(a, b, c) return read(redraw(tablet(rows, { [1] = a, [2] = b, [3] = c }))) end
    local soy = function(id, n) return soilInfo({ id = id, exempt = true, n = n }) end
    local wheat = function(id, n, area) return soilInfo({ id = id, exempt = false, crop = "WHEAT", targets = TARGETS.wheat, n = n, area = area }) end
    local d = block(soy(1), soy(2), soy(3))
    T.eq("M1 all members exempt: no N row", d.nRow, nil)
    T.eq("M2 and the lead's reading alone", d.nValue, "30 ppm")
    -- lead soybean above its own target of 30, wheat member short of 55
    d = block(soy(1, 40), soy(2), wheat(3, 10))
    T.ok("M3 a wheat member short of N keeps an N row under a soybean lead", isRed(d.nRow), d.planText)
    T.eq("M4 with that member's reading and target", d.nValue, "30 / 165 ppm")
    T.near("M5 and the bar against that target", d.nBar.fill, 10 / 55)
    T.ok("M6 in that member's status colour", d.nBar.color == FT.C.NEGATIVE)
    -- lead soybean short of its own target, wheat member with enough
    d = block(soy(1, 10), wheat(2, 60), soy(3))
    T.eq("M7 no N is sold for the soybean lead when the wheat member has enough", d.nRow, nil)
    T.eq("M8 the card shows the member where N counts", d.nValue, "180 / 165 ppm")
    d = block(soy(1), wheat(2, 52), wheat(3, 10))
    T.ok("M9 the first member that is not exempt stands for N (yellow at 52 of 55)", isYellow(d.nRow), d.planText)
    d = block(soy(1), nil, soy(3))
    T.eq("M10 a member Soil gives no answer for adds no N row", d.nRow, nil)
    d = block(soy(1), nil, wheat(3, 10))
    T.ok("M11 and the next member is still read", isRed(d.nRow), d.planText)
    d = block(soy(1), soilInfo({ id = 2, exempt = NO_KEY, crop = "WHEAT", targets = TARGETS.wheat, n = 10 }), soy(3))
    T.ok("M12 a member answer without the field counts as not exempt", isRed(d.nRow), d.planText)
    d = block(wheat(1, 10), soy(2), soy(3))
    T.ok("M13 lead not exempt: the lead's N row", isRed(d.nRow), d.planText)
    T.eq("M14 and the lead's figures", d.nValue, "30 / 165 ppm")
    -- the rate total follows the area of the member it is judged from
    local small, large = block(soy(1), wheat(2, 10, 2), soy(3)), block(soy(1), wheat(2, 10, 20), soy(3))
    T.ok("M15 the N row's total is worked from that member's area", small.planText ~= large.planText, small.planText)
end)

group("Q a Soil read that raises", function()
    local rows = { { id = 1, area = 20, memberIds = { 1, 2, 3 } } }
    local ui = tablet(rows, {})
    ui.mgr.soilSystem.getFieldInfo = function(_, id)
        if id == 2 then error("boom") end
        if id == 3 then return soilInfo({ id = 3, exempt = false, crop = "WHEAT", targets = TARGETS.wheat }) end
        return soilInfo({ exempt = true })
    end
    local ok, d = pcall(function() return read(redraw(ui)) end)
    T.ok("Q1 a member read that raises does not break the drawer", ok, tostring(d))
    T.ok("Q2 and the next member is still read", ok and d.nRow ~= nil)
end)

group("K the new value text is a translation key", function()
    local savedHas, savedGet = g_i18n.hasText, g_i18n.getText
    g_i18n.hasText = function(_, key) return key == "ft_soil_ppm" end
    g_i18n.getText = function(_, key) if key == "ft_soil_ppm" then return "%d мг/кг" end return key end
    local ok, d = pcall(draw, { exempt = true })
    g_i18n.hasText, g_i18n.getText = savedHas, savedGet
    T.ok("K1 the draw runs", ok, tostring(d))
    T.eq("K2 the exempt N value comes from ft_soil_ppm", ok and d.nValue, "30 мг/кг")
end)
