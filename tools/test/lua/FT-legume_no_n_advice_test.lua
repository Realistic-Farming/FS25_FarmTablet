--!load: src/core/Constants.lua, src/utils/Renderer.lua, src/FarmTabletUI.lua, src/FarmTabletManager.lua, src/apps/SoilNutrientApp.lua
-- FT-legume_no_n_advice_test.lua: the Soil app gives no N advice for a legume
-- crop.
--
-- THE BUG. _buildTreatments compared the field's N with the crop's N target and
-- wrote "Apply UREA or UAN32" (red) or "Apply AMS or AN" (yellow) for every crop.
-- Legumes get their nitrogen from the air, so soybean, pea and green bean growers
-- got advice to buy N that they do not need.
--
-- THE FIX. Skip the N advice when a legume stands on the field: Soil Fertilizer's
-- CROP_ROTATION.LEGUMES has the crop, and getFieldInfo gives a live growthState from
-- 1 to the last harvest-ready or forage-ready state (for a fruit type with no ready
-- state: not cut and not withered). Before Soil Fertilizer #1190 the legume list had
-- "peas" but not the FS25 name "pea", so the crop name goes through SF73_CROP_ALIASES
-- too. A bare or harvested field keeps the N advice: on bare ground getFieldInfo gives
-- no growthState, and on stubble it gives the cut state, which is past the last ready
-- state. The next crop can need N.
--
-- The drawer is reached the way FarmTabletUI:draw reaches it: through
-- FarmTabletUI._appDrawers[FT.APP.SOIL_FERT]. The tablet UI is a recorder over the
-- real FarmTabletUI; every text the drawer draws through r:appText is recorded. The
-- Soil Fertilizer side is a stand-in of its getFieldInfo answer and of the two
-- SoilConstants tables the fix reads (copied from
-- FS25_SoilFertilizer/src/config/Constants.lua at b21ff028, before its #1190 added
-- pea to LEGUMES: :421 and :566). The crop targets below are fixture values in the
-- shape of Soil Fertilizer's CROP_NUTRIENT_TARGETS (same commit, :830, :834).

local function group(name, fn)
    local ok, err = pcall(fn)
    if not ok then T.ok(name .. " [group crashed]", false, tostring(err)) end
end

local SC = {
    CROP_ROTATION = { LEGUMES = { soybean = true, peas = true, beans = true, luzerne = true, clover = true,
                                  alfalfa = true, greenbean = true, green_beans = true } },
    SF73_CROP_ALIASES = { pea = "peas", greenbean = "beans", green_beans = "beans" },
}

-- FruitTypeDesc as the LUADOC gives it (script/Fruits/FruitTypeDesc.md:590-614): the
-- isHarvestReady states set min/maxHarvestingGrowthState, cutStates is a set of cut
-- states, witheredState is one state. getFruitTypeByName upper-cases the name and
-- returns nil for a name that is not a fruit type (FruitTypeManager.md:689-695), so the
-- stub knows only the names listed here (base-game fruits, and CLOVER as a map-mod
-- fruit). The legume states are fixture values in the
-- shape of map foliage that has a state after "harvested": 1-5 growing, 6-7 ready
-- (min 6, max 7), 8 dead, 9 harvested (isCut), 10 tireTracks (not a cut state). The
-- base-game soybean has no state 10; some map foliage has one.
local MIN_READY, READY, WITHERED, CUT, TRACKS, STANDING = 6, 7, 8, 9, 10, 3
local function legumeDesc(name)
    return { name = name, minHarvestingGrowthState = MIN_READY, maxHarvestingGrowthState = READY,
             minForageGrowthState = 0, maxForageGrowthState = 0,
             cutStates = { [CUT] = true }, cutState = CUT, witheredState = WITHERED }
end
local FRUITS = {
    SOYBEAN = legumeDesc("SOYBEAN"), PEA = legumeDesc("PEA"), GREENBEAN = legumeDesc("GREENBEAN"),
    WHEAT = legumeDesc("WHEAT"), CANOLA = legumeDesc("CANOLA"), CLOVER = legumeDesc("CLOVER"),
}
local descOverride = nil
local savedFTM = g_fruitTypeManager
g_fruitTypeManager = {
  getFruitTypeByName = function(_self, name)
    if name == nil then return nil end
    local key = string.upper(name)
    if descOverride ~= nil and descOverride.name == key then return descOverride end
    return FRUITS[key]
  end,
}

local function tablet()
    local ui = setmetatable({ isOpen = true, texts = {}, _contentBtns = {} }, { __index = FarmTabletUI })
    ui.system = { currentApp = FT.APP.SOIL_FERT }
    local rec = function(_, x, y, font, text) ui.texts[#ui.texts + 1] = tostring(text) end
    ui.r = setmetatable({ appText = rec }, { __index = function() return function() return {} end end })
    function ui:drawHelpPage() return false end
    function ui:drawAppHeader() return 500 end
    function ui:contentInner() return 0, 0, 200, 0 end
    function ui:getContentScrollY() return 0 end
    function ui:drawRule(y) return y - 4 end
    function ui:drawSection(y) return y - 10 end
    function ui:setContentHeight() end
    function ui:drawInfoIcon() end
    function ui:drawScrollBar() end
    return ui
end

local TARGETS = {
    soybean = { N = { min = 15, opt = 30 }, P = { min = 30, opt = 50 }, K = { min = 35, opt = 55 } },
    wheat   = { N = { min = 35, opt = 55 }, P = { min = 25, opt = 40 }, K = { min = 25, opt = 40 } },
}

-- One owned field whose getFieldInfo answers with the given crop and N.
local function draw(opts)
    local info = {
        fieldArea = 10, lastCrop = opts.crop,
        nitrogen = { value = opts.n or 5 }, phosphorus = { value = opts.p or 50 }, potassium = { value = opts.k or 55 },
        pH = 6.8, pHStatus = "FIELD_REPORT", organicMatter = 4.5,
        cropTargets = opts.targets or TARGETS.soybean,
        weedPressure = 0, pestPressure = 0, shownDiseasePressure = 0,
    }
    if opts.growthState ~= false then info.growthState = opts.growthState or STANDING end
    local mgr = {
        soilSystem = { isInitialized = true, getFieldInfo = function() return info end },
        settings = { enabled = true },
        SoilConstants = (opts.noSC ~= true) and (opts.noAliases and { CROP_ROTATION = SC.CROP_ROTATION } or SC) or nil,
    }
    g_currentMission.soilFertilityManager = mgr
    local ui = tablet()
    ui.system.data = {
        getPlayerFarmId = function() return 1 end,
        getOwnedFields = function() return { { id = 1, area = 10 } } end,
    }
    local ok, err = pcall(FarmTabletUI._appDrawers[FT.APP.SOIL_FERT], ui)
    g_currentMission.soilFertilityManager = nil
    if not ok then error(err, 0) end
    return ui
end

-- Run fn with g_fruitTypeManager set to ftm, and put the old value back also when fn raises.
local function withFTM(ftm, fn)
    local saved = g_fruitTypeManager
    g_fruitTypeManager = ftm
    local ok, err = pcall(fn)
    g_fruitTypeManager = saved
    if not ok then error(err, 0) end
end

local UREA = "Apply UREA or UAN32"
local AMS  = "Apply AMS or AN"
local function has(ui, s)
    for _, t in ipairs(ui.texts) do if t == s then return true end end
    return false
end
local function nAdvice(ui) return has(ui, UREA) or has(ui, AMS) end

group("R registry", function()
    T.eq("L0 [reached] the Soil drawer is in the registry", type(FarmTabletUI._appDrawers[FT.APP.SOIL_FERT]), "function")
end)

group("L legumes", function()
    local ui = draw({ crop = "WHEAT", targets = TARGETS.wheat, n = 5 })
    T.ok("L1 control: wheat with low N gets the red UREA advice", has(ui, UREA))
    T.ok("L2 control: the drawer draws the treatment plan (" .. #ui.texts .. " texts)", has(ui, "TREATMENT PLAN"))
    T.ok("L3 control: wheat with N just below target gets the AMS advice",
         has(draw({ crop = "WHEAT", targets = TARGETS.wheat, n = 50 }), AMS))

    T.ok("L4 soybean with low N gets no N advice", not nAdvice(draw({ crop = "SOYBEAN", n = 5 })))
    T.ok("L5 soybean with N just below target gets no N advice", not nAdvice(draw({ crop = "SOYBEAN", n = 25 })))
    T.ok("L6 pea (the FS25 fruit name PEA) gets no N advice", not nAdvice(draw({ crop = "PEA", n = 5 })))
    T.ok("L7 green bean (GREENBEAN) gets no N advice", not nAdvice(draw({ crop = "GREENBEAN", n = 5 })))
    T.ok("L8 a mixed-case name (Soybean) gets no N advice", not nAdvice(draw({ crop = "Soybean", n = 5 })))
end)

group("O other advice and edges", function()
    local ui = draw({ crop = "SOYBEAN", n = 5, p = 5 })
    T.ok("O1 soybean with low P still gets the P advice", has(ui, "Apply MAP or DAP"))
    T.ok("O2 soybean whose only need is N shows the all-clear",
         has(draw({ crop = "SOYBEAN", n = 5 }), "All clear - no treatment needed."))
    T.ok("O3 an empty field (no crop) keeps the N advice", nAdvice(draw({ crop = nil, targets = TARGETS.wheat, n = 5 })))
    local okNoSC, uiNoSC = pcall(draw, { crop = "SOYBEAN", n = 5, noSC = true })
    T.ok("O4 with no SoilConstants visible the drawer still runs", okNoSC)
    T.ok("O5 with no SoilConstants visible the N advice stays (as before)", okNoSC and nAdvice(uiNoSC))
    T.ok("O6 a crop that is not a legume and not in the list keeps the N advice",
         nAdvice(draw({ crop = "CANOLA", targets = TARGETS.wheat, n = 5 })))
end)

group("B bare and harvested legume fields", function()
    T.ok("B1 a bare field after a soybean harvest (no live crop) keeps the N advice",
         nAdvice(draw({ crop = "SOYBEAN", n = 5, growthState = false })))
    T.ok("B2 soybean stubble (the cut state) keeps the N advice",
         nAdvice(draw({ crop = "SOYBEAN", n = 5, growthState = CUT })))
    T.ok("B3 a withered soybean crop keeps the N advice",
         nAdvice(draw({ crop = "SOYBEAN", n = 5, growthState = WITHERED })))
    T.ok("B4 a bare field after a soybean harvest does not show the all-clear",
         not has(draw({ crop = "SOYBEAN", n = 5, growthState = false }), "All clear - no treatment needed."))
    withFTM(nil, function()
        T.ok("B5 with no fruit type manager the state cannot be read: the N advice stays (as before)",
             nAdvice(draw({ crop = "SOYBEAN", n = 5 })))
    end)
    T.ok("B6 a state after harvested that is not a cut state (map tireTracks) keeps the N advice",
         nAdvice(draw({ crop = "SOYBEAN", n = 5, growthState = TRACKS })))
    T.ok("B7 a harvest-ready soybean (the last ready state) gets no N advice",
         not nAdvice(draw({ crop = "SOYBEAN", n = 5, growthState = READY })))
    T.ok("B10 a harvest-ready soybean (the first ready state) gets no N advice",
         not nAdvice(draw({ crop = "SOYBEAN", n = 5, growthState = MIN_READY })))
    T.ok("B8 a just-sown soybean (state 1, invisible) gets no N advice",
         not nAdvice(draw({ crop = "SOYBEAN", n = 5, growthState = 1 })))
    T.ok("B9 growthState 0 (no crop state) keeps the N advice",
         nAdvice(draw({ crop = "SOYBEAN", n = 5, growthState = 0 })))
end)

group("F forage legumes and fruit types with no ready state", function()
    -- A forage legume of a map mod: ready for forage at 4, cut at 5, rolled cut at 6
    -- (isRolledCut, not isCut), no isHarvestReady.
    descOverride = { name = "CLOVER", minHarvestingGrowthState = 0, maxHarvestingGrowthState = 0,
                     minForageGrowthState = 3, maxForageGrowthState = 4,
                     cutStates = { [5] = true }, cutState = 5, rolledCutState = 6, witheredState = nil }
    T.ok("F1 clover ready for forage gets no N advice", not nAdvice(draw({ crop = "CLOVER", n = 5, growthState = 4 })))
    T.ok("F2 clover after the cut keeps the N advice", nAdvice(draw({ crop = "CLOVER", n = 5, growthState = 5 })))
    T.ok("F6 clover in its rolled cut state keeps the N advice", nAdvice(draw({ crop = "CLOVER", n = 5, growthState = 6 })))
    -- A fruit type with no ready state at all: only the cut and withered states are known.
    descOverride = { name = "SOYBEAN", minHarvestingGrowthState = 0, maxHarvestingGrowthState = 0,
                     minForageGrowthState = 0, maxForageGrowthState = 0,
                     cutStates = { [CUT] = true }, cutState = CUT, witheredState = WITHERED }
    T.ok("F3 with no ready state known, a growing state gets no N advice",
         not nAdvice(draw({ crop = "SOYBEAN", n = 5, growthState = STANDING })))
    T.ok("F4 with no ready state known, the cut state keeps the N advice",
         nAdvice(draw({ crop = "SOYBEAN", n = 5, growthState = CUT })))
    T.ok("F5 with no ready state known, the withered state keeps the N advice",
         nAdvice(draw({ crop = "SOYBEAN", n = 5, growthState = WITHERED })))
    descOverride = nil
end)

group("S lookups that fail", function()
    withFTM({ getFruitTypeByName = function() error("boom") end }, function()
        local ok, ui = pcall(draw, { crop = "SOYBEAN", n = 5 })
        T.ok("S1 a fruit type lookup that raises does not break the drawer", ok)
        T.ok("S2 a fruit type lookup that raises: the N advice stays (as before)", ok and nAdvice(ui))
    end)
    withFTM({ getFruitTypeByName = function() return nil end }, function()
        T.ok("S5 an unknown fruit type: the N advice stays (as before)", nAdvice(draw({ crop = "SOYBEAN", n = 5 })))
    end)
    local okOld, uiOld = pcall(draw, { crop = "PEA", n = 5, noAliases = true })
    T.ok("S3 an older Soil Fertilizer with no alias table does not break the drawer", okOld)
    T.ok("S4 with no alias table, PEA keeps the N advice (as before)", okOld and nAdvice(uiOld))
end)

g_fruitTypeManager = savedFTM
