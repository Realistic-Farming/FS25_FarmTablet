--!load: src/core/Constants.lua, src/utils/Renderer.lua, src/FarmTabletUI.lua, src/FarmTabletManager.lua, src/apps/PersonnelApp.lua
-- FT-personnel_roster_hire_right_test.lua: the Personnel app offers its roster controls only to a player who
-- holds the farm's hire right.
--
-- THE BUG. Worker Costs checks the farm's hire right on the server for hire, fire, assign, unassign and the
-- recruit pool refresh (FS25_WorkerCosts, FarmTablet's Personnel app is its client). The app drew PIN, UNPIN,
-- FIRE, HIRE and REROLL for every member of the farm, so a member without the right pressed a button that the
-- server then refused, with the app answering "Hired ..." or "Pinned ..." as if it had worked.
--
-- THE RULE. The app asks Worker Costs' own question (mgr:localPlayerMayHire()). A player without the right
-- sees none of those five controls and a click that still arrives does nothing; the rest of the page (the tabs,
-- the sort and filter, the roster and the recruits themselves) is drawn as before. A Worker Costs without the
-- call, or a call that raises, shows the controls: the server decides.
--
-- THE ENTRY-POINT BAR. The page is drawn by the real Personnel drawer, reached the way
-- FarmTabletUI:_drawContent reaches it (FarmTabletUI._appDrawers[FT.APP.PERSONNEL]), over the real
-- FarmTabletUI methods and the real FT_Renderer, and a press is the real FarmTabletUI:_onMouse on the centre
-- of the real button. Only engine calls and the other mod are stubbed: renderText, the overlay manager, the
-- screen size and the Worker Costs manager (its roster snapshot, its command calls, which are recorded, and its
-- localPlayerMayHire).
--
-- Groups:
--   R  the ROSTER tab (Pin, Unpin, Fire)      H  the HIRE tab (Hire, Reroll)
--   S  a stale page: the right is taken away after the page is drawn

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

-- ── the other mod ───────────────────────────────────────────────────────────
local CALLS = {}
local ANSWER = { mode = "yes" }   -- yes | no | missing | raises | nil

local function snapshot()
    return {
        authoritative = true, count = 2, working = 0, levels = { novice = 2, experienced = 0, master = 0 },
        finance = { isHourly = true },
        workers = {
            { uuid = 7, name = "Anna", level = 1, levelName = "Novice", working = false, pinned = false, severance = 100,
              fatigue = 0.2, totalHours = 3, totalJobs = 1, effRate = 25 },
            { uuid = 8, name = "Bram", level = 1, levelName = "Novice", working = false, pinned = true, severance = 100,
              fatigue = 0.1, totalHours = 5, totalJobs = 2, effRate = 25 },
        },
        recruits = {
            { slot = 1, name = "Cara", level = 1, levelName = "Novice", hireCost = 50 },
            { slot = 2, name = "Dirk", level = 1, levelName = "Novice", hireCost = 60 },
        },
    }
end

local function stubManager()
    local m = {
        getRosterSnapshot = function() return snapshot() end,
        hireWorker = function(_, slot) CALLS[#CALLS + 1] = "hire:" .. tostring(slot) end,
        fireWorker = function(_, uuid) CALLS[#CALLS + 1] = "fire:" .. tostring(uuid) end,
        assignWorker = function(_, uuid, uid) CALLS[#CALLS + 1] = "assign:" .. tostring(uuid) .. ":" .. tostring(uid) end,
        unassignWorker = function(_, uuid) CALLS[#CALLS + 1] = "unassign:" .. tostring(uuid) end,
        refreshRecruits = function() CALLS[#CALLS + 1] = "refresh" end,
    }
    m.localPlayerMayHire = function()
        if ANSWER.mode == "yes" then return true end
        if ANSWER.mode == "no" then return false end
        if ANSWER.mode == "raises" then error("boom") end
        return nil
    end
    return m
end

-- ── a tablet open on the Personnel app ──────────────────────────────────────
local LABELS = {}
--- An open tablet on the Personnel app, laid out by the real FarmTabletUI:_computeLayout, then the content box
--- as FarmTabletUI:_rebuildScreen sets it, drawn once.
local function tablet(view, noWorkerCosts)
    LABELS = {}
    g_currentMission.workerCostsManager = (not noWorkerCosts) and stubManager() or nil
    if ANSWER.mode == "missing" and g_currentMission.workerCostsManager ~= nil then
        g_currentMission.workerCostsManager.localPlayerMayHire = nil
    end
    g_currentMission.controlledVehicle = { getUniqueId = function() return "veh-1" end, getFullName = function() return "Tractor" end }
    local ui = setmetatable({ isOpen = true, uiState = "app", settings = {}, system = { currentApp = FT.APP.PERSONNEL }, _contentBtns = {},
                              _contentScrollY = 0, _contentScrollTarget = 0, _contentScrollMax = 0, _contentScrollStep = 0,
                              _clockTimer = 0, _contentTimer = 0, _psView = view }, { __index = FarmTabletUI })
    ui.r = FT_Renderer.new()
    local realButton = FT_Renderer.button
    ui.r.button = function(r, x, y, w, h, label, color, meta, literal)
        local b = realButton(r, x, y, w, h, label, color, meta, literal)
        LABELS[#LABELS + 1] = { label = tostring(label), btn = b }
        return b
    end
    ui.system.data = { getPlayerFarmId = function() return 1 end }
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

--- The buttons of the page as drawn now (a click redraws, and the redraw replaces the old ones), top of the
--- screen first, as {label, btn}.
local function buttons(ui)
    local live, out = {}, {}
    for _, b in ipairs(ui._contentBtns) do live[b] = true end
    for _, e in ipairs(LABELS) do if live[e.btn] then out[#out + 1] = e end end
    table.sort(out, function(a, b) return a.btn.y > b.btn.y end)
    return out
end
local function labelsOf(ui)
    local seen, out = {}, {}
    for _, e in ipairs(buttons(ui)) do
        seen[e.label] = (seen[e.label] or 0) + 1
    end
    for label, n in pairs(seen) do out[#out + 1] = label .. (n > 1 and ("x" .. n) or "") end
    table.sort(out)
    return table.concat(out, ",")
end
local function has(ui, label)
    for _, e in ipairs(buttons(ui)) do if e.label == label then return true end end
    return false
end
--- Press the n-th button (from the top of the screen) with this label, with the real mouse path.
local function press(ui, label, n)
    local k = 0
    for _, e in ipairs(buttons(ui)) do
        if e.label == label then
            k = k + 1
            if k == (n or 1) then
                local b = e.btn
                ui:_onMouse(b.x + b.w / 2, b.y + b.h / 2, true, false, 1)
                return true
            end
        end
    end
    return false
end
--- What the screen draws now: the real flushContent, as FarmTabletUI:draw calls it.
local function screen(ui)
    RENDERED = {}
    local L = FT.LAYOUT
    local _, floor = ui:contentInner()
    ui.r:flushContent(floor, L.contentH - (floor - L.contentY))
    local drawn = {}
    for _, t in ipairs(RENDERED) do drawn[t.text] = t.y end
    return drawn
end
local function calls() local c = table.concat(CALLS, ","); return c end
local function reset(mode) CALLS = {}; ANSWER.mode = mode or "yes" end

-- ═══════════════════════════════════════════════════════════════════════════
-- R. THE ROSTER TAB
-- ═══════════════════════════════════════════════════════════════════════════
group("R", function()
    reset("yes")
    local ui = tablet("roster")
    T.ok("R0 [world] the page is the roster: two workers, one pinned, and the tab bar", has(ui, "ROSTER") and has(ui, "HIRE") and has(ui, "PAYROLL"),
        labelsOf(ui))
    T.ok("R1 a player with the right is offered PIN, UNPIN and FIRE (control, the same as before)",
        has(ui, "PIN") and has(ui, "UNPIN") and has(ui, "FIRE"), labelsOf(ui))

    reset("no")
    ui = tablet("roster")
    T.ok("R2 a player without the right is offered no PIN, UNPIN or FIRE",
        not has(ui, "PIN") and not has(ui, "UNPIN") and not has(ui, "FIRE"), labelsOf(ui))
    T.ok("R3 and the rest of the page is still drawn: the tabs", has(ui, "ROSTER") and has(ui, "HIRE") and has(ui, "PAYROLL"), labelsOf(ui))
    local drawn = screen(ui)
    T.ok("R3 and the roster itself: both workers are listed", drawn["Anna"] ~= nil and drawn["Bram"] ~= nil, "Anna=" .. tostring(drawn["Anna"]))

    reset("yes")
    ui = tablet("roster")
    press(ui, "PIN")
    T.eq("R4 PIN with the right assigns the worker to the vehicle the player is in", calls(), "assign:7:veh-1")
    reset("yes")
    ui = tablet("roster")
    press(ui, "UNPIN")
    T.eq("R5 UNPIN with the right unassigns", calls(), "unassign:8")
    reset("yes")
    ui = tablet("roster")
    press(ui, "FIRE", 1)
    T.eq("R6 the first FIRE press only asks to confirm", calls() .. "/" .. tostring(has(ui, "SURE?")), "/true")
    press(ui, "SURE?")
    T.eq("R6 and the second fires the worker", calls(), "fire:7")

    reset("missing")
    ui = tablet("roster")
    T.ok("R7 a Worker Costs without the call shows the controls (the server decides)",
        has(ui, "PIN") and has(ui, "UNPIN") and has(ui, "FIRE"), labelsOf(ui))
    reset("raises")
    ui = tablet("roster")
    T.ok("R8 a call that raises shows the controls", has(ui, "PIN") and has(ui, "UNPIN") and has(ui, "FIRE"), labelsOf(ui))
    reset("nil")
    ui = tablet("roster")
    T.ok("R9 an answer of nil shows the controls", has(ui, "PIN") and has(ui, "UNPIN") and has(ui, "FIRE"), labelsOf(ui))

    -- no Worker Costs at all
    reset("yes")
    ui = tablet("roster", true)
    drawn = screen(ui)
    T.ok("R10 with no Worker Costs the page says so and offers none of the controls (unchanged)",
        drawn["Worker Costs is not installed."] ~= nil and not has(ui, "PIN") and not has(ui, "FIRE"), labelsOf(ui))
end)

-- ═══════════════════════════════════════════════════════════════════════════
-- H. THE HIRE TAB
-- ═══════════════════════════════════════════════════════════════════════════
group("H", function()
    reset("yes")
    local ui = tablet("hire")
    T.ok("H1 a player with the right is offered REROLL and a HIRE for each recruit (control, the same as before)",
        has(ui, "REROLL") and labelsOf(ui):find("HIREx3", 1, true) ~= nil, labelsOf(ui))

    reset("no")
    ui = tablet("hire")
    T.ok("H2 a player without the right is offered no REROLL and no recruit HIRE (only the tab is left)",
        not has(ui, "REROLL") and labelsOf(ui):find("HIRE,", 1, true) ~= nil and labelsOf(ui):find("HIREx", 1, true) == nil, labelsOf(ui))
    local drawn = screen(ui)
    T.ok("H3 and the recruits are still listed", drawn["Cara"] ~= nil and drawn["Dirk"] ~= nil, "Cara=" .. tostring(drawn["Cara"]))

    reset("yes")
    ui = tablet("hire")
    press(ui, "HIRE", 3)    -- the tab is the top HIRE, then the two recruits
    T.eq("H4 HIRE on the second recruit hires slot 2", calls(), "hire:2")
    press(ui, "REROLL")
    T.eq("H4 and REROLL refreshes the pool", calls(), "hire:2,refresh")

    reset("missing")
    ui = tablet("hire")
    T.ok("H5 a Worker Costs without the call shows REROLL and HIRE", has(ui, "REROLL") and labelsOf(ui):find("HIREx3", 1, true) ~= nil, labelsOf(ui))
    reset("raises")
    ui = tablet("hire")
    T.ok("H6 a call that raises shows REROLL and HIRE", has(ui, "REROLL") and labelsOf(ui):find("HIREx3", 1, true) ~= nil, labelsOf(ui))
end)

-- ═══════════════════════════════════════════════════════════════════════════
-- S. A STALE PAGE
-- ═══════════════════════════════════════════════════════════════════════════
-- The page is drawn with the right, the right is then taken away, and a button of that page is pressed. The
-- first press redraws the page without the buttons, so every control gets a page of its own.
local function stalePress(view, label, n, arm)
    reset("yes")
    local ui = tablet(view)
    if arm then arm(ui) end
    ANSWER.mode = "no"
    press(ui, label, n)
    return ui
end

group("S", function()
    local ui = stalePress("roster", "PIN")
    T.eq("S1 a PIN pressed after the right was taken away does nothing", calls(), "")
    ui = stalePress("roster", "UNPIN")
    T.eq("S2 an UNPIN pressed after the right was taken away does nothing", calls(), "")
    ui = stalePress("roster", "FIRE", 1)
    T.eq("S3 a FIRE pressed after the right was taken away does not even ask to confirm", tostring(ui._psConfirmFire) .. "/" .. calls(), "nil/")
    ui = stalePress("roster", "SURE?", 1, function(u) press(u, "FIRE", 1) end)
    T.eq("S4 the confirming press after the right was taken away fires nobody", calls(), "")
    ui = stalePress("hire", "REROLL")
    T.eq("S5 a REROLL pressed after the right was taken away does nothing", calls(), "")
    ui = stalePress("hire", "HIRE", 2)
    T.eq("S6 a HIRE on the first recruit pressed after the right was taken away does nothing", calls(), "")
    ui = stalePress("hire", "HIRE", 3)
    T.eq("S7 a HIRE on the second recruit pressed after the right was taken away does nothing", calls(), "")

    -- controls: the same presses with the right still held work
    reset("yes")
    ui = tablet("roster")
    press(ui, "FIRE", 1)
    press(ui, "SURE?")
    T.eq("S8 [control] the same FIRE and confirm with the right still held fire the worker", calls(), "fire:7")
    reset("yes")
    ui = tablet("hire")
    press(ui, "HIRE", 3)
    T.eq("S9 [control] the same HIRE with the right still held hires slot 2", calls(), "hire:2")
end)

T.summary()
