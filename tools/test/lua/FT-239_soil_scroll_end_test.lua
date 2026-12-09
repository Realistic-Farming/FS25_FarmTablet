--!load: src/core/Constants.lua, src/utils/Renderer.lua, src/FarmTabletUI.lua, src/FarmTabletManager.lua, src/apps/SoilNutrientApp.lua
-- FT-239_soil_scroll_end_test.lua: the wheel reaches the last line of an app page
-- (Realistic-Farming/FS25_FarmTablet#239).
--
-- THE BUG. With one field card in the Soil app the wheel stopped before the last lines of the
-- treatment plan. FarmTabletUI:setContentHeight took the scroll maximum as the content height
-- less the whole inner box (contentInner's height). An app draws its header first (title and
-- divider, FarmTabletUI:drawAppHeader) and starts its body below it, so the part of the box a
-- body can fill is shorter than the box by the height of the header. The maximum was short by
-- that height, less whatever bottom pad the page adds: the last lines stayed below the visible
-- floor at the end of the wheel.
--
-- THE RULE. At the end of the wheel the last drawn line of the page is drawn (its baseline is at
-- or above the floor of the body), and the page does not run on far past its end.
--
-- THE ENTRY-POINT BAR. The page is drawn by the real Soil drawer, reached the way
-- FarmTabletUI:_drawContent reaches it (FarmTabletUI._appDrawers[FT.APP.SOIL_FERT]), over the real
-- FarmTabletUI methods (drawAppHeader, drawSection, contentInner, setContentHeight, drawScrollBar)
-- and the real FT_Renderer. The wheel is the real FarmTabletUI:_onMouse and the frame the real
-- FarmTabletUI:update (as in FT-212). What is drawn is read from the renderer's real
-- FT_Renderer:flushContent, called the way FarmTabletUI:draw calls it (clip floor from
-- contentInner), with renderText as the recorder: so the test sees what the screen would draw,
-- not a copy of its rule. Only engine calls are stubbed: renderText, the overlay manager, the
-- screen size, the Soil system's answers, and the subsystems update reaches on the way.
-- The tablet is drawn at the real 900 by 600 layout on a 1920 by 1080 screen.

local function group(name, fn)
    local ok, err = pcall(fn)
    if not ok then T.ok(name .. " [group crashed]", false, tostring(err)) end
end

Input = Input or {}
Input.MOUSE_BUTTON_WHEEL_UP, Input.MOUSE_BUTTON_WHEEL_DOWN = 4, 5
Input.isMouseButtonPressed = function() return false end
FarmTabletModal = nil
getNormalizedScreenValues = function(w, h) return w / 1920, h / 1080 end
g_plainColorSliceId = "plain"
g_overlayManager = { createOverlay = function()
    return { setColor = function() end, setIsVisible = function() end, render = function() end, delete = function() end }
end }
local RENDERED = {}
renderText = function(_, y, _, text) RENDERED[#RENDERED + 1] = { y = y, text = text } end
setTextAlignment = function() end
setTextColor = function() end

local SC = {
    STATUS_THRESHOLDS = { nitrogen = { poor = 30, fair = 50 }, phosphorus = { poor = 25, fair = 40 }, potassium = { poor = 20, fair = 40 } },
    PPM_DISPLAY = { N = 3.0, P = 0.6, K = 4.0 },
    FERTILIZER_PROFILES = { UREA = { N = 154.6, P = 0, K = 0 }, UAN32 = { N = 100, P = 0, K = 0 } },
    SPRAYER_RATE = { BASE_RATES = { UREA = { value = 168.0, unit = "dry" }, UAN32 = { value = 100, unit = "liquid" } } },
}
-- A wheat field short of N and over target on P: the plan is N, a UREA line, a UAN32 line, P and
-- "Above target - skip P product this pass." (the plan of the report).
local function soilInfo(id)
    return {
        fieldId = id, fieldArea = 10, lastCrop = "WHEAT",
        cropTargets = { N = { min = 35, opt = 55 }, P = { min = 25, opt = 40 }, K = { min = 25, opt = 40 } },
        nitrogen = { value = 10, status = "Poor" }, phosphorus = { value = 60, status = "Good" },
        potassium = { value = 55, status = "Good" },
        pH = 6.8, pHStatus = "FIELD_REPORT", organicMatter = 4.5,
        weedPressure = 0, pestPressure = 0, diseasePressure = 0, shownDiseasePressure = 0,
        growthState = 4, needsFertilization = true,
    }
end
local LAST_PLAN_LINE = "Above target - skip P product this pass."

local GENERIC = "FT239_GENERIC_APP"
local GENERIC_ROWS, GENERIC_HEADER = 0, true
-- An app page of the common shape: header, then rows of FT.py(22), and its own height measured
-- from the start of the body (the shape of ~30 of the apps).
FarmTabletUI:registerDrawer(GENERIC, function(self)
    local x, _, w, _ = self:contentInner()
    local startY = GENERIC_HEADER and self:drawAppHeader("Test app", "") or select(2, self:contentInner()) + select(4, self:contentInner())
    local scrollY = self:getContentScrollY()
    local y = startY + scrollY
    for i = 1, GENERIC_ROWS do
        y = self:drawRow(y, "Row " .. i, "value")
    end
    self:setContentHeight(startY - y + scrollY)
    self:drawScrollBar()
end)

--- An open tablet on `app`, laid out by the real FarmTabletUI:_computeLayout, then the content box
--- as FarmTabletUI:_rebuildScreen sets it (below the status bar and the app bar), drawn once.
local function tablet(app, rows, fontScale)
    local ui = setmetatable({ isOpen = true, uiState = "app", settings = { contentFontScale = fontScale }, system = { currentApp = app }, _contentBtns = {},
                              _contentScrollY = 0, _contentScrollTarget = 0, _contentScrollMax = 0, _contentScrollStep = 0,
                              _clockTimer = 0, _contentTimer = 0 }, { __index = FarmTabletUI })
    ui.r = FT_Renderer.new()
    ui.system.data = { getPlayerFarmId = function() return 1 end, getOwnedFields = function() return rows or {} end }
    function ui:drawHelpPage() return false end
    function ui:drawInfoIcon() end
    function ui:_updateSignalSystem() return false end
    function ui:_updateTabletRepairSystem() return false end
    function ui:_updateTabletRepairUsage() return false end
    function ui:_evalPhysicalCharge() end
    function ui:_updateEditMode() end
    function ui:_updateBatterySystem() return false end
    function ui:_refreshStatusBar() end
    function ui:_rebuildScreen() end
    function ui:playUISound() end
    ui:_computeLayout()
    local L = FT.LAYOUT
    L.contentX, L.contentY, L.contentW = L.screenX, L.canvasY, L.screenW
    L.contentH = (L.statusY - FT.py(36)) - L.canvasY
    ui:_drawContent()
    return ui
end

local function soilTablet(n, fontScale)
    local rows, infos = {}, {}
    for i = 1, n do rows[i] = { id = i, area = 10 }; infos[i] = soilInfo(i) end
    g_currentMission.soilFertilityManager = { SoilConstants = SC, settings = {}, soilSystem = {
        isInitialized = true, getFieldInfo = function(_, id) return infos[id] end, getFieldUrgency = function() return 40 end } }
    local ui = tablet(FT.APP.SOIL_FERT, rows, fontScale)
    return ui
end

--- Turn the wheel down until the scroll value stops changing, one notch per frame (the real
--- _onMouse and update), the way the report did.
local function wheelToEnd(ui)
    local last, n = -1, 0
    while ui._contentScrollY ~= last and n < 400 do
        last = ui._contentScrollY
        ui:_onMouse(0.5, 0.5, true, false, Input.MOUSE_BUTTON_WHEEL_DOWN)
        ui:update(16)
        n = n + 1
    end
    return n
end

--- What the screen draws now: the real flushContent, as FarmTabletUI:draw calls it.
local function screen(ui)
    RENDERED = {}
    local L = FT.LAYOUT
    local _, floor = ui:contentInner()
    ui.r:flushContent(floor, L.contentH - (floor - L.contentY))
    local drawn = {}
    for _, t in ipairs(RENDERED) do drawn[t.text] = t.y end
    return drawn, floor
end

--- The lowest body text of the page and where it sits at the current scroll.
local function lowestBodyText(ui)
    local low
    for _, t in ipairs(ui.r._buttons) do
        if t._isText and (low == nil or t.y < low.y) then low = t end
    end
    return low
end

group("S one Soil card", function()
    local ui = soilTablet(1)
    local drawn0 = screen(ui)
    T.ok("S1 [reached] the card drew its treatment plan", lowestBodyText(ui) ~= nil and lowestBodyText(ui).text == LAST_PLAN_LINE,
        tostring(lowestBodyText(ui) and lowestBodyText(ui).text))
    T.ok("S2 [reached] the page scrolls", ui._contentScrollMax > 0, tostring(ui._contentScrollMax))
    T.eq("S3 at the top the last plan line is below the floor (it has to be scrolled to)", drawn0[LAST_PLAN_LINE], nil)
    local notches = wheelToEnd(ui)
    T.ok("S4 the wheel reaches the end of the travel", math.abs(ui._contentScrollY - ui._contentScrollMax) < 1e-9, ui._contentScrollY .. " of " .. ui._contentScrollMax)
    local drawn, floor = screen(ui)
    T.ok("S5 NAMED: at the end of the wheel the last plan line is drawn", drawn[LAST_PLAN_LINE] ~= nil,
        "scroll " .. ui._contentScrollY .. " max " .. ui._contentScrollMax .. " floor " .. floor .. " last line at " .. tostring(lowestBodyText(ui).y))
    local uan
    for _, t in ipairs(ui.r._buttons) do if t._isText and t.text:match("^UAN32") then uan = t end end
    local uanDrawn = false
    for _, d in ipairs(RENDERED) do if uan and d.text == uan.text and math.abs(d.y - uan.y) < 1e-9 then uanDrawn = true end end
    T.ok("S6 the UAN32 line above the last two is drawn too", uanDrawn, tostring(uan and uan.text))
    -- The page does not run on far past its end: the last line is above the floor by no more than
    -- the card's own bottom (31 reference pixels under the last baseline), the gap after it (10) and
    -- the page's bottom pad (28): FT.py(75) leaves a few pixels over and catches a whole header's more.
    local low = lowestBodyText(ui)
    T.ok("S7 the page does not scroll far past its end", low.y - floor < FT.py(75), tostring(low.y - floor))
    T.ok("S8 the last line is at or above the floor", low.y - floor >= 0, tostring(low.y - floor))
end)

group("M several Soil cards", function()
    local ui = soilTablet(3)
    wheelToEnd(ui)
    local _, floor = screen(ui)
    local low = lowestBodyText(ui)
    -- every card has the same plan text, so the last card's last line is the lowest body text
    T.eq("M1 [reached] the lowest line is the last card's last plan line", low.text, LAST_PLAN_LINE)
    T.ok("M2 NAMED: three cards: that last line is drawn at the end of the wheel", low.y >= floor, tostring(low.y - floor))
    T.ok("M3 and the page does not run on far past its end", low.y - floor < FT.py(75), tostring(low.y - floor))
end)

group("G a page of the common shape", function()
    local savedRows = GENERIC_ROWS
    -- rows enough to scroll: the last row is drawn at the end of the wheel
    GENERIC_ROWS = 30
    local ui = tablet(GENERIC)
    wheelToEnd(ui)
    local drawn, floor = screen(ui)
    T.ok("G1 NAMED: 30 rows: the last row is drawn at the end of the wheel", drawn["Row 30"] ~= nil,
        "max " .. ui._contentScrollMax .. " last row at " .. tostring(lowestBodyText(ui).y) .. " floor " .. floor)
    -- the page draws nothing below its last row, so at the end of the wheel the end of the rows
    -- (the last row's baseline less one row) sits exactly on the floor
    T.near("G2 NAMED: at the end of the wheel the end of the rows is on the floor",
        lowestBodyText(ui).y - FT.py(FT.SP.ROW), floor, 1e-9)
    -- a page that fits the inner box but not the body below the header: it must scroll
    local _, _, _, ch = ui:contentInner()
    local startBody = ui:drawAppHeader("x", "")
    local _, fl = ui:contentInner()
    local visible = startBody - fl
    local rowH = FT.py(FT.SP.ROW)
    GENERIC_ROWS = math.floor(((visible + ch) / 2) / rowH)
    local mid = tablet(GENERIC)
    T.ok("G3 [reached] a page taller than the body but shorter than the box scrolls", mid._contentScrollMax > 0, tostring(mid._contentScrollMax))
    wheelToEnd(mid)
    local d2 = screen(mid)
    T.ok("G4 NAMED: and its last row is drawn at the end of the wheel", d2["Row " .. GENERIC_ROWS] ~= nil, "rows " .. GENERIC_ROWS)
    -- a page that fits the body does not scroll
    GENERIC_ROWS = 3
    local short = tablet(GENERIC)
    T.eq("G5 three rows: nothing to scroll", short._contentScrollMax, 0)
    -- the offline banner takes room above the title: the body is shorter again
    GENERIC_ROWS = 30
    local ui2 = tablet(GENERIC)
    ui2._signalOutageActive = true
    ui2._contentScrollY, ui2._contentScrollTarget = 0, 0
    ui2:_drawContent()
    wheelToEnd(ui2)
    local d3 = screen(ui2)
    T.ok("G6 with the offline banner above the title the last row is still drawn at the end", d3["Row 30"] ~= nil, "max " .. ui2._contentScrollMax)
    GENERIC_ROWS = savedRows
end)

group("F a page that draws no app header", function()
    local savedRows, savedHeader = GENERIC_ROWS, GENERIC_HEADER
    GENERIC_ROWS, GENERIC_HEADER = 30, false
    local ui = tablet(GENERIC)
    local _, floor, _, ch = ui:contentInner()
    -- its total is what it says, less the whole box, as before (there is no header to subtract)
    local total = 30 * FT.py(FT.SP.ROW)
    T.near("F1 no header: the maximum is the content height less the whole inner box", ui._contentScrollMax, math.max(0, total - ch), 1e-9)
    -- and a header drawn on the page before does not leak to this one
    GENERIC_HEADER = true
    local withHeader = tablet(GENERIC)
    GENERIC_HEADER = false
    withHeader:_drawContent()
    T.near("F2 the next page without a header does not take the last page's header", withHeader._contentScrollMax, math.max(0, total - ch), 1e-9)
    -- the guard: a start of the body at or below the floor leaves no visible depth, and the
    -- height is never negative
    FT.LAYOUT.bodyStartY = floor - 0.1
    ui:setContentHeight(0.5)
    T.near("F3 a body start below the floor: the whole content height is the maximum", ui._contentScrollMax, 0.5, 1e-9)
    GENERIC_ROWS, GENERIC_HEADER = savedRows, savedHeader
end)

-- The player's text size (contentFontScale) changes how tall the lines the card draws are, so the card
-- must be sized with the same measure. At each size the last plan line is drawn at the end of the wheel,
-- sits inside its card, and the page does not run on far past its end.
for _, fs in ipairs({ 1.0, 1.25, 1.5 }) do
    group("Z text size " .. fs, function()
        local ui = soilTablet(1, fs)
        T.near("Z1 [reached] the layout takes the text size " .. fs, FT.LAYOUT.fontScale, fs, 1e-9)
        wheelToEnd(ui)
        local drawn, floor = screen(ui)
        local low = lowestBodyText(ui)
        T.eq("Z2 the lowest line is the last plan line (" .. fs .. ")", low.text, LAST_PLAN_LINE)
        T.ok("Z3 NAMED: the last plan line is drawn at the end of the wheel (" .. fs .. ")", low.y >= floor, tostring(low.y - floor))
        T.ok("Z4 and the page does not run on far past its end (" .. fs .. ")", low.y - floor < FT.py(75), tostring(low.y - floor))
        -- the card background reaches the last line it holds (measured with the page at the top)
        local top = soilTablet(1, fs)
        local bg, lowTop
        for _, ov in ipairs(top.r._appLayer) do
            if ov.y and ov.h and ov.h > 0.1 and bg == nil then bg = ov end
        end
        lowTop = lowestBodyText(top)
        T.ok("Z5 NAMED: the last plan line sits inside its card (" .. fs .. ")", bg ~= nil and lowTop.y >= bg.y, tostring(bg and (lowTop.y - bg.y)))
        T.ok("Z6 and the card is no more than a line and its own pad taller than that line (" .. fs .. ")", bg ~= nil and lowTop.y - bg.y < FT.py(40), tostring(bg and (lowTop.y - bg.y) / FT.py(1)))
    end)
end
