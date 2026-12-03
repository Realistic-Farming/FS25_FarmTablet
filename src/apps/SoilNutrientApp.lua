-- =========================================================
-- FarmTablet - Soil Fertilizer field-card redesign (FT #101)
-- =========================================================
-- One scrollable card per owned field: current vs expected bars
-- (N/P/K/pH/OM/Weed/Pest/Disease) + TREATMENT prescriptions.
-- Mirrors SoilTreatmentDialog rate/action rules (local copy —
-- those helpers are file-local in SF and not exportable yet).
-- Every drawn text goes through a key (MAINTENANCE row 105, batch 9).
-- =========================================================

local PRESSURE_ACTION_THRESH = 20
local OM_TARGET = 4.0
local OM_MAX = 10.0

local function _manager()
    return (g_currentMission and g_currentMission.soilFertilityManager)
        or getfenv(0)["g_SoilFertilityManager"]
end

--- SoilConstants is owned by FS25_SoilFertilizer (often not in FT getfenv).
--- Prefer the live manager / soilSystem attachment, then globals.
local function _soilConstants()
    local mgr = _manager()
    if mgr ~= nil then
        if mgr.SoilConstants ~= nil then return mgr.SoilConstants end
        if mgr.soilSystem ~= nil and mgr.soilSystem.SoilConstants ~= nil then
            return mgr.soilSystem.SoilConstants
        end
        if mgr.constants ~= nil then return mgr.constants end
    end
    if SoilConstants ~= nil then return SoilConstants end
    local ok, sc = pcall(function() return getfenv(0)["SoilConstants"] end)
    if ok and sc ~= nil then return sc end
    return nil
end

--- Wider chip than Renderer:badge (fixed 36px clips "URGENT").
local function _chipWidth(label)
    local text = tostring(label or "")
    return math.max(FT.px(36), FT.px(8) + FT.utf8Len(text) * FT.px(5.2))
end

local function _chip(self, x, y, label, color)
    local text = tostring(label or "")
    local w = _chipWidth(text)
    local h = FT.py(14)
    self.r:appRect(x, y - FT.py(1), w, h, color or FT.C.BRAND_DIM)
    self.r:appText(x + w * 0.5, y + h * 0.5 - FT.py(3), FT.FONT.TINY, text,
        RenderText.ALIGN_CENTER, FT.C.TEXT_BRIGHT, true)
    return w
end

--- Split "UREA …  ·  UAN32 …" into one product/rate line each.
local function _splitProducts(text)
    local parts = {}
    text = tostring(text or "")
    local start = 1
    while true do
        local i, j = string.find(text, "  ·  ", start, true)
        if not i then
            local rest = text:sub(start):match("^%s*(.-)%s*$")
            if rest ~= nil and rest ~= "" then
                parts[#parts + 1] = rest
            end
            break
        end
        local chunk = text:sub(start, i - 1):match("^%s*(.-)%s*$")
        if chunk ~= nil and chunk ~= "" then
            parts[#parts + 1] = chunk
        end
        start = j + 1
    end
    if #parts == 0 and text ~= "" then
        parts[1] = text
    end
    return parts
end

--- Lines used by a treatment row: label + one line per product/rate.
local function _treatmentLineCount(treats)
    if treats == nil or #treats == 0 then
        return 2 -- section title + "No actions"
    end
    local n = 1 -- "TREATMENT PLAN"
    for _, row in ipairs(treats) do
        n = n + 1 -- nutrient label
        n = n + math.max(1, #_splitProducts(row.text))
    end
    return n
end

local function _pcall(fn, ...)
    local ok, a, b, c, d = pcall(fn, ...)
    if not ok then return nil end
    return a, b, c, d
end

local function _statusColor(status)
    if status == "Good" then return FT.C.POSITIVE end
    if status == "Fair" then return FT.C.WARNING end
    return FT.C.NEGATIVE
end

local function _barColor(ratio, invert)
    -- invert=true for pressures (high is bad)
    local r = tonumber(ratio) or 0
    if invert then
        if r >= 0.20 then return FT.C.NEGATIVE end
        if r >= 0.10 then return FT.C.WARNING end
        return FT.C.POSITIVE
    end
    if r >= 0.85 then return FT.C.POSITIVE end
    if r >= 0.55 then return FT.C.WARNING end
    return FT.C.NEGATIVE
end

local function _urgencyColor(u)
    u = tonumber(u) or 0
    if u >= 0.55 then return FT.C.NEGATIVE end
    if u >= 0.30 then return FT.C.WARNING end
    return FT.C.POSITIVE
end

local function _urgencyLabel(u)
    u = tonumber(u) or 0
    if u >= 0.55 then return FT.l10n("ft_soilnut_urgent", "URGENT") end
    if u >= 0.30 then return FT.l10n("ft_soilnut_watch", "WATCH") end
    return FT.l10n("ft_soilnut_ok", "OK")
end

--- "PRODUCT 220 kg/ha (1056 kg)" — mirrors SoilTreatmentDialog._rateString
local function _rateString(SC, profileKey, nutrientKey, deficit, rrMult, fieldArea)
    if deficit <= 0 or SC == nil then return nil end
    local profiles = SC.FERTILIZER_PROFILES
    local baseRates = SC.SPRAYER_RATE and SC.SPRAYER_RATE.BASE_RATES
    local profile = profiles and profiles[profileKey]
    local baseRate = baseRates and baseRates[profileKey]
    if not profile or not profile[nutrientKey] or profile[nutrientKey] == 0 then return nil end

    local coeff = profile[nutrientKey]
    local ratePerHa = deficit * 1000 / (coeff * rrMult)
    local total = ratePerHa * fieldArea
    local isDry = baseRate and baseRate.unit == "dry"
    local mgr = _manager()
    local useImp = mgr and mgr.settings and mgr.settings.useImperialUnits

    local displayRate, displayTotal, unit, totalUnit
    if useImp and SC.SPRAYER_RATE then
        if isDry then
            displayRate = math.ceil(ratePerHa * (SC.SPRAYER_RATE.KG_PER_HA_TO_LB_PER_AC or 0.892))
            displayTotal = math.ceil(total * 2.20462)
            unit, totalUnit = "lb/ac", "lb"
        else
            displayRate = math.ceil(ratePerHa * (SC.SPRAYER_RATE.L_PER_HA_TO_GAL_PER_AC or 0.107))
            displayTotal = math.ceil(total * 0.26417)
            unit, totalUnit = "gal/ac", "gal"
        end
    else
        displayRate = math.ceil(ratePerHa)
        displayTotal = math.ceil(total)
        unit, totalUnit = isDry and "kg/ha" or "L/ha", isDry and "kg" or "L"
    end

    return string.format("%s %d %s (%d %s)", profileKey, displayRate, unit, displayTotal, totalUnit)
end

local function _nutrientActionText(SC, currentVal, targetVal, rrMult, fieldArea, products, staticFallback)
    local deficit = math.max(0, targetVal - currentVal)
    local parts = {}
    for _, prod in ipairs(products) do
        local s = _rateString(SC, prod[1], prod[2], deficit, rrMult, fieldArea)
        if s then parts[#parts + 1] = FT.l10nAuto(s) end
    end
    if #parts == 0 then return staticFallback end
    return table.concat(parts, "  ·  ")
end

-- SF-79 pH read. Never substitute 7.0. This app still calls getFieldInfo(fieldId) only.
local function _finitePH(v)
    local n = tonumber(v)
    if n == nil then return nil end
    if n ~= n then return nil end
    if n == math.huge or n == -math.huge then return nil end
    return n
end

local function _roundPH(n)
    return math.floor((n * 10) + 0.5) / 10
end

--- mode, currentPh, lastKnown.
--- currentPh is set only when it may drive the bar and lime/gypsum advice.
--- lastKnown is a named previous figure. It never drives advice or the bar fill.
local function _classifyPH(info)
    if type(info) ~= "table" then
        return "unavailable", nil, nil
    end
    local ph = _finitePH(info.pH)
    local lastKnown = _finitePH(info.pHLastKnown)
    if lastKnown ~= nil then
        lastKnown = _roundPH(lastKnown)
    end
    local status = info.pHStatus
    if status == nil then
        if ph ~= nil then
            return "legacy", ph, nil
        end
        return "unavailable", nil, lastKnown
    end
    if status == "FIELD_REPORT" and ph ~= nil then
        return "field", ph, nil
    end
    if status == "LOCAL" and ph ~= nil then
        return "local", ph, nil
    end
    if status == "APPROXIMATE" and ph ~= nil then
        return "approx", ph, nil
    end
    if status == "STALE" then
        return "stale", nil, lastKnown
    end
    return "unavailable", nil, lastKnown
end

local function _phAdvice(mode, ph)
    if ph == nil then return nil, nil end
    if mode ~= "legacy" and mode ~= "field" and mode ~= "local" and mode ~= "approx" then
        return nil, nil
    end
    local rounded = _roundPH(ph)
    local kind = nil
    if rounded < 6.5 then
        kind = "lime"
    elseif rounded > 7.5 then
        kind = "gypsum"
    else
        return nil, nil
    end
    if mode == "legacy" then
        -- BOB-JOB-161: these two returned RAW English with no key and no FT.AUTO_L10N entry, so the
        -- legacy path (pHStatus nil, which an older Soil Fertilizer build produces) drew English in
        -- every locale. The exact strings are already the values of ft_soilnut_tr_lime and
        -- ft_soilnut_tr_gypsum, present in all shipped locales, so they are drawn through those
        -- existing keys. No new key, no runtime table, and the fallback text is unchanged.
        if kind == "lime" then
            return FT.l10n("ft_soilnut_tr_lime", "Apply LIME or LIQUID LIME to raise pH."), FT.C.NEGATIVE
        end
        return FT.l10n("ft_soilnut_tr_gypsum", "Apply GYPSUM to lower pH / improve structure."), FT.C.WARNING
    end
    if mode == "field" then
        if kind == "lime" then
            return FT.l10n("ft_soil_ph_lime_field",
                "Field summary, not every patch. Apply LIME or LIQUID LIME to raise pH."), FT.C.NEGATIVE
        end
        return FT.l10n("ft_soil_ph_gypsum_field",
            "Field summary, not every patch. Apply GYPSUM to lower pH / improve structure."), FT.C.WARNING
    end
    if mode == "local" then
        if kind == "lime" then
            return FT.l10n("ft_soil_ph_lime_local",
                "Local sample. Apply LIME or LIQUID LIME to raise pH."), FT.C.NEGATIVE
        end
        return FT.l10n("ft_soil_ph_gypsum_local",
            "Local sample. Apply GYPSUM to lower pH / improve structure."), FT.C.WARNING
    end
    if kind == "lime" then
        return FT.l10n("ft_soil_ph_lime_approx",
            "Approximate, not an exact local sample. Apply LIME or LIQUID LIME to raise pH."), FT.C.NEGATIVE
    end
    return FT.l10n("ft_soil_ph_gypsum_approx",
        "Approximate, not an exact local sample. Apply GYPSUM to lower pH / improve structure."), FT.C.WARNING
end

local function _phBar(mode, ph, lastKnown, phOpt)
    if ph ~= nil and (mode == "legacy" or mode == "field" or mode == "local" or mode == "approx") then
        local ratio = 1.0 - math.min(1.0, math.abs(ph - phOpt) / 2.0)
        local col = (ph >= 6.0 and ph <= 7.5) and FT.C.POSITIVE
            or ((ph >= 5.5 and ph <= 8.0) and FT.C.WARNING or FT.C.NEGATIVE)
        local text
        if mode == "legacy" then
            text = string.format("%.1f / %.1f", ph, phOpt)
        elseif mode == "field" then
            text = FT.l10nFormat("ft_soil_ph_field_value", "%.1f / %.1f field summary", ph, phOpt)
        elseif mode == "local" then
            text = FT.l10nFormat("ft_soil_ph_local_value", "%.1f / %.1f local sample", ph, phOpt)
        else
            text = FT.l10nFormat("ft_soil_ph_approx_value", "%.1f / %.1f approximate", ph, phOpt)
        end
        return text, ratio, col
    end
    local text
    if mode == "stale" then
        if lastKnown ~= nil then
            text = FT.l10nFormat("ft_soil_ph_stale_last", "Stale. Last known %.1f", lastKnown)
        else
            text = FT.l10n("ft_soil_ph_stale", "Stale")
        end
    else
        if lastKnown ~= nil then
            text = FT.l10nFormat("ft_soil_ph_unavailable_last", "Unavailable. Last known %.1f", lastKnown)
        else
            text = FT.l10n("ft_soil_ph_unavailable", "Unavailable")
        end
    end
    return text, 0, FT.C.MUTED
end

--- True when a legume crop stands on the field. Legumes get their
--- nitrogen from the air, so a standing legume needs no N advice.
---  - The crop is a legume in Soil Fertilizer's CROP_ROTATION.LEGUMES. The name also
---    goes through SF73_CROP_ALIASES (pea -> peas), for a Soil Fertilizer older than
---    its #1190, whose list has "peas" but not the FS25 fruit name "pea".
---  - The crop stands: getFieldInfo gives a live growthState, and it is a growing or
---    ready state, not a dead, cut or later state. With no live fruit, getFieldInfo
---    falls back to the just-sown crop, else the last harvested crop, and gives no
---    growthState. The next crop on a harvested field can need N.
--- The crop name is info.lastCrop: getFieldInfo puts the live fruit name there, and the
--- growthState belongs to that fruit.
--- With no SoilConstants, no growthState or no fruit type data this is false: the N
--- advice stays as before.
local function _isStandingLegume(info, SC)
    local legumes = SC and SC.CROP_ROTATION and SC.CROP_ROTATION.LEGUMES
    if type(legumes) ~= "table" then return false end
    local name = info.lastCrop
    if type(name) ~= "string" or name == "" then return false end
    local key = string.lower(name)
    local isLegume = legumes[key] == true
    if not isLegume then
        local aliases = SC.SF73_CROP_ALIASES
        local alias = type(aliases) == "table" and aliases[key] or nil
        isLegume = alias ~= nil and legumes[alias] == true
    end
    if not isLegume then return false end
    local gs = tonumber(info.growthState)
    if gs == nil or gs < 1 then return false end
    local desc = nil
    if g_fruitTypeManager ~= nil and type(g_fruitTypeManager.getFruitTypeByName) == "function" then
        local ok, d = pcall(g_fruitTypeManager.getFruitTypeByName, g_fruitTypeManager, name)
        if ok then desc = d end
    end
    if type(desc) ~= "table" then return false end
    -- The game's growth map counts states 1 to maxHarvestingGrowthState as a crop on the
    -- field (growing or ready). The dead and cut states come after them. Some map foliage
    -- also has a state after "harvested" that is not a cut state, for example a
    -- "tireTracks" state that a wheel leaves on the stubble. An upper limit excludes it;
    -- a list of cut states does not. A forage crop can be ready for forage only.
    local last = math.max(tonumber(desc.maxHarvestingGrowthState) or 0,
                          tonumber(desc.maxForageGrowthState) or 0)
    if last > 0 then return gs <= last end
    if type(desc.cutStates) == "table" and desc.cutStates[gs] then return false end
    if desc.cutState == gs or desc.witheredState == gs then return false end
    return true
end

--- Build TREATMENT rows modelled on Soil Fertilizer's Soil Treatment dialog
--- (SoilTreatmentDialog.buildPrescription). The thresholds and rows differ in places;
--- for example, a standing legume gets no N row here.
--- Disease uses discovery-gated shownDiseasePressure (nil = Unscouted).
--- When SoilConstants is invisible from FT, still emit action text (no rates).
local function _buildTreatments(info, SC, settings)
    local rows = {}
    if info == nil then
        return { { label = "-", text = FT.l10n("ft_soilnut_tr_no_data", "No soil data"), color = FT.C.MUTED } }
    end

    local thresh = (SC and SC.STATUS_THRESHOLDS) or {}
    local nT = thresh.nitrogen or { poor = 30, fair = 50 }
    local pT = thresh.phosphorus or { poor = 25, fair = 40 }
    local kT = thresh.potassium or { poor = 20, fair = 40 }
    local fieldArea = info.fieldArea or 1.0
    local rrIdx = (settings and settings.replenishmentRate) or 3
    local rrMult = 1.0
    if SC and SC.DIFFICULTY and SC.DIFFICULTY.REPLENISHMENT_MULTIPLIERS then
        rrMult = SC.DIFFICULTY.REPLENISHMENT_MULTIPLIERS[rrIdx] or 1.0
    end
    local ct = info.cropTargets
    local targetN = (ct and ct.N and ct.N.opt) or (nT.fair or 50)
    local targetP = (ct and ct.P and ct.P.opt) or (pT.fair or 40)
    local targetK = (ct and ct.K and ct.K.opt) or (kT.fair or 40)

    local function add(label, text, color)
        rows[#rows + 1] = { label = label, text = text, color = color }
    end

    local phMode, phVal = _classifyPH(info)
    local phText, phColor = _phAdvice(phMode, phVal)
    if phText ~= nil then
        add(FT.l10nAuto("pH"), phText, phColor)
    elseif phMode == "stale" or phMode == "unavailable" then
        add(FT.l10nAuto("pH"), FT.l10n("ft_soil_ph_advice_unavailable", "pH advice unavailable"), FT.C.MUTED)
    end

    local om = info.organicMatter or 3.5
    if om < 3.0 then
        add(FT.l10n("ft_soilnut_om", "OM"), FT.l10n("ft_soilnut_tr_om_low", "Plow in MANURE, COMPOST, or chop straw."), FT.C.NEGATIVE)
    elseif om < 4.0 then
        add(FT.l10n("ft_soilnut_om", "OM"), FT.l10n("ft_soilnut_tr_om_monitor", "Monitor. Maintain organic inputs."), FT.C.WARNING)
    end

    -- Match the bars above: treat against crop target (fallback = fair threshold).
    -- A standing legume gets no N advice (it fixes its own nitrogen).
    local nVal = info.nitrogen and info.nitrogen.value or 0
    local nNeed = targetN or (nT.fair or 50)
    if _isStandingLegume(info, SC) then
        -- no N row
    elseif nVal < nNeed * 0.60 then
        add(FT.l10nAuto("N"), _nutrientActionText(SC, nVal, nNeed, rrMult, fieldArea,
            { { "UREA", "N" }, { "UAN32", "N" } }, FT.l10n("ft_soilnut_tr_urea", "Apply UREA or UAN32")), FT.C.NEGATIVE)
    elseif nVal < nNeed then
        add(FT.l10nAuto("N"), _nutrientActionText(SC, nVal, nNeed, rrMult, fieldArea,
            { { "AMS", "N" }, { "AN", "N" } }, FT.l10n("ft_soilnut_tr_ams", "Apply AMS or AN")), FT.C.WARNING)
    end

    local pVal = info.phosphorus and info.phosphorus.value or 0
    local pNeed = targetP or (pT.fair or 40)
    if pVal < pNeed * 0.60 then
        add(FT.l10nAuto("P"), _nutrientActionText(SC, pVal, pNeed, rrMult, fieldArea,
            { { "MAP", "P" }, { "DAP", "P" } }, FT.l10n("ft_soilnut_tr_map", "Apply MAP or DAP")), FT.C.NEGATIVE)
    elseif pVal < pNeed then
        add(FT.l10nAuto("P"), _nutrientActionText(SC, pVal, pNeed, rrMult, fieldArea,
            { { "LIQUID_MAP", "P" }, { "LIQUID_DAP", "P" } }, FT.l10n("ft_soilnut_tr_liquid_map", "Top-up with Liquid MAP / DAP")), FT.C.WARNING)
    elseif pVal > pNeed * 1.15 then
        add(FT.l10nAuto("P"), FT.l10n("ft_soilnut_tr_p_above", "Above target - skip P product this pass."), FT.C.WARNING)
    end

    local kVal = info.potassium and info.potassium.value or 0
    local kNeed = targetK or (kT.fair or 40)
    if kVal < kNeed * 0.60 then
        add(FT.l10nAuto("K"), _nutrientActionText(SC, kVal, kNeed, rrMult, fieldArea,
            { { "POTASH", "K" }, { "LIQUID_POTASH", "K" } }, FT.l10n("ft_soilnut_tr_potash", "Apply POTASH")), FT.C.NEGATIVE)
    elseif kVal < kNeed then
        add(FT.l10nAuto("K"), _nutrientActionText(SC, kVal, kNeed, rrMult, fieldArea,
            { { "POTASH", "K" }, { "LIQUID_POTASH", "K" } }, FT.l10n("ft_soilnut_tr_potash_topup", "Top-up with POTASH")), FT.C.WARNING)
    end

    if (info.weedPressure or 0) >= PRESSURE_ACTION_THRESH then
        add(FT.l10n("ft_soilnut_weed", "Weed"), FT.l10n("ft_soilnut_tr_herbicide", "Apply HERBICIDE or use WEEDER/HOE."), FT.C.NEGATIVE)
    end
    if (info.pestPressure or 0) >= PRESSURE_ACTION_THRESH then
        add(FT.l10n("ft_soilnut_pest", "Pest"), FT.l10n("ft_soilnut_tr_insecticide", "Apply INSECTICIDE immediately."), FT.C.NEGATIVE)
    end

    local shownD = info.shownDiseasePressure
    if shownD == nil then
        add(FT.l10n("ft_soilnut_disease", "Disease"), FT.l10n("ft_soilnut_tr_unscouted", "Unscouted - scout before treating."), FT.C.MUTED)
    elseif shownD >= PRESSURE_ACTION_THRESH then
        add(FT.l10n("ft_soilnut_disease", "Disease"), FT.l10n("ft_soilnut_tr_fungicide", "Apply FUNGICIDE immediately."), FT.C.NEGATIVE)
    end

    -- Unknown or stale pH must not paint the green all-clear.
    if #rows == 0 and phMode ~= "stale" and phMode ~= "unavailable" then
        add("-", FT.l10n("ft_soilnut_tr_all_clear", "All clear - no treatment needed."), FT.C.POSITIVE)
    end
    return rows
end

--- Label + value on one line; bar on the next. Returns new y (below bar).
local function _drawMetricBar(self, x, y, cw, label, valueText, ratio, color)
    local rowTop = y
    self.r:appText(x + FT.px(6), rowTop, FT.FONT.SMALL, label,
        RenderText.ALIGN_LEFT, FT.C.TEXT_DIM, true)
    self.r:appText(x + cw - FT.px(6), rowTop, FT.FONT.SMALL, valueText,
        RenderText.ALIGN_RIGHT, FT.C.TEXT_NORMAL, true)
    -- Drop clearly below the label before painting the track (avoids overlap).
    local barY = rowTop - FT.py(14)
    local barW = cw - FT.px(12)
    local fill = math.max(0, math.min(1, tonumber(ratio) or 0))
    self.r:progressBar(x + FT.px(6), barY, barW, fill, 1.0, color)
    -- progressBar bottom is barY; height ~5px upward. Advance past it, reserving the next
    -- label's own rendered height so the gap holds at every content-font scale.
    return barY - FT.FONT.SMALL * ((FT.LAYOUT and FT.LAYOUT.fontScale) or 1) - FT.py(6)
end

--- [FT-LB] Live chord for a Soil action (BUILD 22:36 hint sweep). Prefers
--- SettingsHub's shared RfLiveBinding; falls back to the proven engine call so
--- a SettingsHub-less install behaves identically; falls back to the default
--- string when the action carries no binding. The help table below is rebuilt
--- per draw, so a rebind shows the next time the page renders.
local function _liveChord(actionName, default)
    -- ASH-150: LiveKeyLabel full-chord contract. `default` kept for call-site
    -- signature only; never presented as live.
    if LiveKeyLabel ~= nil and type(LiveKeyLabel.resolve) == "function" then
        local label, kind = LiveKeyLabel.resolve(actionName)
        if type(label) == "string" and label ~= "" then
            return label
        end
    end
    if LiveKeyLabel ~= nil and type(LiveKeyLabel.unavailableText) == "function" then
        return LiveKeyLabel.unavailableText()
    end
    return "unavailable"
end

local function _truncate(str, maxLen)
    str = tostring(str or "")
    if FT.utf8Len(str) <= maxLen then return str end
    return FT.utf8Sub(str, math.max(1, maxLen - 1)) .. "…"
end

-- ── SF-73 section 7, W1c: the card's AUTO target block ─────────────────────
-- Optional depth over Soil's own host reads (SoilFertilitySystem): the crop window as a field
-- report, the reading where the player stands with its soil cell size, the field's last
-- confirmed AUTO target pass, and a pause one of the farm's machines is in right now. Each
-- read is guarded and protected, and Soil answers nil while SF-73 is locked; an older Soil
-- lacks the method. Either way the card is today's card. The wording is the host's (Soil's
-- HUD and PDA card), in FarmTablet's own keys. Read only: nothing here writes to Soil, toggles
-- AUTO or changes another app's field status.

local function _tgtText(key, fallback) return FT.l10n(key, fallback) end

-- The crop window's relationship words (Soil's PDA card words).
local TGT_REL = {
    BELOW        = { key = "ft_soiltgt_rel_below", fallback = "low" },
    APPROACHING  = { key = "ft_soiltgt_rel_near",  fallback = "near" },
    IDEAL        = { key = "ft_soiltgt_rel_ok",    fallback = "ok" },
    ABOVE        = { key = "ft_soiltgt_rel_high",  fallback = "high" },
    UNDETERMINED = { key = "ft_soiltgt_rel_unknown", fallback = "?" },
}
-- One line per confirmed footprint outcome, then its note (the host's kinds; never a field claim).
local TGT_STATE = {
    REACHED            = { key = "ft_soiltgt_state_reached",   fallback = "Last pass: target reached" },
    SHORT_BINDING      = { key = "ft_soiltgt_state_binding",   fallback = "Last pass: short, blend limit" },
    SHORT_HARDWARE     = { key = "ft_soiltgt_state_hardware",  fallback = "Last pass: short, machine limit" },
    SHORT_SUPPLY       = { key = "ft_soiltgt_state_supply",    fallback = "Last pass: short, ran out" },
    SHORT_QUANTIZED    = { key = "ft_soiltgt_state_quantized", fallback = "Last pass: short, under a map step" },
    APPLICATION_FAILED = { key = "ft_soiltgt_state_failed",    fallback = "Last pass: product spent" },
}
local TGT_NOTE = {
    scope   = { key = "ft_soiltgt_scope",   fallback = "One footprint, not the whole field" },
    binding = { key = "ft_soiltgt_binding", fallback = "More would overshoot %s" },
    failed  = { key = "ft_soiltgt_failed",  fallback = "Local N/P/K is not confirmed." },
}
-- A machine's pause, by the reason Soil's surfaces name (the host's own words for each).
local TGT_REASON = {
    UNSUPPORTED_CROP            = { key = "ft_soiltgt_r_unsupported_crop", fallback = "AUTO paused: no growing crop" },
    UNKNOWN_GROUND              = { key = "ft_soiltgt_r_unavailable",      fallback = "AUTO paused: target unavailable" },
    OUTSIDE_MAP                 = { key = "ft_soiltgt_r_unavailable",      fallback = "AUTO paused: target unavailable" },
    MIXED_CROP                  = { key = "ft_soiltgt_r_mixed_crop",       fallback = "AUTO paused: crop boundary" },
    MIXED_FIELD                 = { key = "ft_soiltgt_r_mixed_field",      fallback = "AUTO paused: field boundary" },
    FARM_ACCESS                 = { key = "ft_soiltgt_r_farm_access",      fallback = "AUTO paused: no access to this land" },
    UNKNOWN_PRODUCT             = { key = "ft_soiltgt_r_unknown_product",  fallback = "AUTO paused: invalid product" },
    SOWABILITY_UNKNOWN          = { key = "ft_soiltgt_r_sowability",       fallback = "AUTO paused: sowing without target fertilizer" },
    NOZZLE_PARTIAL              = { key = "ft_soiltgt_r_nozzle_partial",   fallback = "AUTO paused: not all boom sections on" },
    CELL_OVERLAP                = { key = "ft_soiltgt_r_cell_overlap",     fallback = "AUTO paused: work areas overlap" },
    CULTIVATION_NO_TARGET       = { key = "ft_soiltgt_r_cultivation",      fallback = "AUTO paused: no target on a cultivator" },
    SOURCE_CONTRACT_UNAVAILABLE = { key = "ft_soiltgt_r_source_contract",  fallback = "AUTO paused: supply route not supported" },
    DOUBLED_AMOUNT_ACTIVE       = { key = "ft_soiltgt_r_doubled",          fallback = "AUTO paused: double rate is on" },
    FOOTPRINT_PRIMING           = { key = "ft_soiltgt_r_priming",          fallback = "AUTO: preparing the footprint" },
}
-- The field's last no-crop pause, the PDA card's own words (Soil's sf_tgt_pda_state_paused and
-- sf_tgt_pda_pause_hint): a pause, never a pass, with the manual hint and no litres.
local TGT_PAUSE = {
    line = { key = "ft_soiltgt_state_paused", fallback = "Last pause: no growing crop" },
    note = { key = "ft_soiltgt_pause_hint",   fallback = "Turn AUTO off to apply manually" },
}

--- One guarded, protected read from Soil: nil when the method is absent (an older Soil) or fails.
local function _soilRead(soilSys, name, ...)
    local fn = soilSys and soilSys[name]
    if type(fn) ~= "function" then return nil end
    local ok, r = pcall(fn, soilSys, ...)
    if ok then return r end
    return nil
end

--- Two machines pausing on one field: Soil itself names the reason its own surfaces put first
--- (its published read over both reasons), so the choice never rests on the order the vehicle
--- list is walked in, and no copy of Soil's order lives here.
local function _firstReason(soilSys, a, b)
    if a == nil then return b end
    if b == nil or a == b then return a end
    local pick = _soilRead(soilSys, "getTargetPrimaryReason", { reasons = { a, b } })
    if pick == a or pick == b then return pick end
    return (a < b) and a or b
end

--- The farmland under the local player (the vehicle's position while driving), or nil.
local function _playerFarmland()
    if g_localPlayer == nil or type(g_localPlayer.getPosition) ~= "function" or g_farmlandManager == nil then return nil end
    local ok, px, _, pz = pcall(g_localPlayer.getPosition, g_localPlayer)
    if not ok or type(px) ~= "number" or type(pz) ~= "number" then return nil end
    local okF, id = pcall(g_farmlandManager.getFarmlandIdAtWorldPosition, g_farmlandManager, px, pz)
    if not okF or type(id) ~= "number" or id <= 0 then return nil end
    return { id = id, x = px, z = pz }
end

--- The pauses the farm's own machines are in right now, by the field each result names. Only a
--- current result counts (active): a parked machine's last result is not a field's state.
local function _livePauses(soilSys, farmId)
    local out = {}
    if type(soilSys.getApplicationTargetResult) ~= "function" or type(soilSys.getTargetPrimaryReason) ~= "function" then
        return out
    end
    local vehicles = g_currentMission and g_currentMission.vehicleSystem and g_currentMission.vehicleSystem.vehicles
    if type(vehicles) ~= "table" then return out end
    for _, v in pairs(vehicles) do
        local okO, owner = pcall(function() return v:getOwnerFarmId() end)
        if okO and owner == farmId then
            local r = _soilRead(soilSys, "getApplicationTargetResult", v)
            if type(r) == "table" and r.active == true and type(r.fieldId) == "number" then
                local reason = _soilRead(soilSys, "getTargetPrimaryReason", r)
                if reason ~= nil and TGT_REASON[reason] ~= nil then
                    out[r.fieldId] = _firstReason(soilSys, out[r.fieldId], reason)
                end
            end
        end
    end
    return out
end

local function _relWords(rel)
    local words = {}
    for _, n in ipairs({ "N", "P", "K" }) do
        local x = type(rel.nutrients) == "table" and rel.nutrients[n] or nil
        local e = TGT_REL[x and x.relationship or "UNDETERMINED"] or TGT_REL.UNDETERMINED
        words[#words + 1] = _tgtText(e.key, e.fallback)
    end
    return words
end

local function _litres(x)
    if type(x) ~= "number" or x ~= x or x == math.huge or x == -math.huge then return "?" end
    return string.format(math.abs(x) < 10 and "%.2f" or "%.1f", x)
end

--- The card's target block, or nil when Soil does not answer (locked, an older Soil, no record).
--- lines: { text, color }; hasPass: the card shows a confirmed dose, so the plan below is labelled
--- an estimate (never placed beside it as if they agreed).
local function _targetBlock(soilSys, card, here, live)
    local rel = _soilRead(soilSys, "getCropNutrientRelationship", card.id)
    if type(rel) ~= "table" then return nil end
    local lines = {}
    local function add(text, color) lines[#lines + 1] = { text = text, color = color } end
    if rel.cropKey ~= nil and type(rel.nutrients) == "table" then
        local w = _relWords(rel)
        add(FT.l10nFormat("ft_soiltgt_window", "Field report: N %s, P %s, K %s", w[1], w[2], w[3]), FT.C.TEXT_NORMAL)
    else
        add(FT.l10n("ft_soiltgt_window_none", "Field report: crop window unavailable"), FT.C.MUTED)
    end
    local members = card.memberIds or { card.id }
    local isMember = {}
    for _, id in ipairs(members) do isMember[id] = true end
    -- Where the player stands: Soil's LOCAL map reading at its soil cell size.
    if here ~= nil and isMember[here.id] then
        local loc = _soilRead(soilSys, "getCropNutrientRelationship", here.id, here.x, here.z)
        local grain = nil
        if type(loc) == "table" and type(loc.nutrients) == "table" then
            for _, n in ipairs({ "N", "P", "K" }) do
                local x = loc.nutrients[n]
                if x and x.knowledgeState == "KNOWN" and type(x.grainMetres) == "number" and x.grainMetres > 0 then
                    grain = grain or x.grainMetres
                end
            end
        end
        if grain ~= nil then
            local w = _relWords(loc)
            add(FT.l10nFormat("ft_soiltgt_local", "Here, %s m cells: N %s, P %s, K %s",
                string.format("%.1f", grain), w[1], w[2], w[3]), FT.C.TEXT_NORMAL)
        else
            add(FT.l10n("ft_soiltgt_local_none", "Here: no soil reading"), FT.C.MUTED)
        end
    end
    -- The field's last confirmed pass, for its current crop only (the newest over the field's
    -- farmlands); drawn only when this Soil keeps one.
    local hasPass = false
    local passRead = type(soilSys.getLastTargetPassForField) == "function"
    local pass = nil
    if passRead then
        for _, id in ipairs(members) do
            local p = _soilRead(soilSys, "getLastTargetPassForField", id)
            if type(p) == "table" and TGT_STATE[p.doseState] ~= nil and p.cropKey ~= nil and p.cropKey == rel.cropKey
               and (pass == nil or (tonumber(p.notedAt) or 0) > (tonumber(pass.notedAt) or 0)) then
                pass = p
            end
        end
    end
    -- The field's last no-crop pause, under the PDA card's rules (Soil #1090): its stamp is the field
    -- report's crop when it was noted, it shows only when newer than the pass (a tie goes to the
    -- pass), and a pause naming denied access is never this farm's (Soil records none; this is the
    -- farm-scope rule kept on our side too). Read only when this Soil keeps pauses.
    local pause = nil
    if type(soilSys.getLastTargetPauseForField) == "function" then
        for _, id in ipairs(members) do
            local q = _soilRead(soilSys, "getLastTargetPauseForField", id)
            local denied = false
            for _, x in ipairs(type(q) == "table" and type(q.reasons) == "table" and q.reasons or {}) do
                if x == "FARM_ACCESS" then denied = true end
            end
            if type(q) == "table" and not denied and q.fieldCrop ~= nil and q.fieldCrop == rel.cropKey
               and (pause == nil or (tonumber(q.notedAt) or 0) > (tonumber(pause.notedAt) or 0)) then
                pause = q
            end
        end
        if pause ~= nil and pass ~= nil and not ((tonumber(pause.notedAt) or 0) > (tonumber(pass.notedAt) or 0)) then
            pause = nil
        end
    end
    if pause ~= nil then
        add(_tgtText(TGT_PAUSE.line.key, TGT_PAUSE.line.fallback), FT.C.WARNING)
        add(_tgtText(TGT_PAUSE.note.key, TGT_PAUSE.note.fallback), FT.C.TEXT_DIM)
    elseif passRead then
        if pass ~= nil then
            hasPass = true
            local s = TGT_STATE[pass.doseState]
            local color = (pass.doseState == "REACHED" and FT.C.POSITIVE)
                or (pass.doseState == "APPLICATION_FAILED" and FT.C.NEGATIVE) or FT.C.WARNING
            add(_tgtText(s.key, s.fallback), color)
            local note
            if pass.doseState == "SHORT_BINDING" then
                note = string.format(_tgtText(TGT_NOTE.binding.key, TGT_NOTE.binding.fallback), tostring(pass.binding or "?"))
            elseif pass.doseState == "APPLICATION_FAILED" then
                note = _tgtText(TGT_NOTE.failed.key, TGT_NOTE.failed.fallback)
            else
                note = _tgtText(TGT_NOTE.scope.key, TGT_NOTE.scope.fallback)
            end
            add(note, FT.C.TEXT_DIM)
            add(FT.l10nFormat("ft_soiltgt_litres", "Planned %s L, applied %s L",
                _litres(pass.plannedLitres), _litres(pass.physicalLitres)), FT.C.TEXT_DIM)
        else
            add(FT.l10n("ft_soiltgt_state_none", "Last pass: none on this crop"), FT.C.MUTED)
        end
    end
    -- A pause one of the farm's machines is in now, on this field.
    local reason = nil
    for _, id in ipairs(members) do reason = _firstReason(soilSys, reason, live[id]) end
    if reason ~= nil then
        local e = TGT_REASON[reason]
        add(_tgtText(e.key, e.fallback), reason == "FOOTPRINT_PRIMING" and FT.C.TEXT_DIM or FT.C.WARNING)
    end
    return { lines = lines, hasPass = hasPass }
end

FarmTabletUI:registerDrawer(FT.APP.SOIL_FERT, function(self)
    local AC = FT.appColor(FT.APP.SOIL_FERT)

    if self:drawHelpPage("_soilHelp", FT.APP.SOIL_FERT, "Soil Fertilizer", AC, {
        { title = "WHAT THIS APP SHOWS",
          body  = FT.l10n("ft_soilnut_help_what_body", "One card per owned field: N / P / K / pH / OM /\n" ..
                  "Weed / Pest / Disease as current vs expected bars,\n" ..
                  "plus a TREATMENT plan with rates when a nutrient\n" ..
                  "or pressure needs work."), literalBody = true },
        { title = FT.l10n("ft_soilnut_help_urgency_title", "URGENCY ORDER"),
          body  = FT.l10n("ft_soilnut_help_urgency_body", "Cards are sorted by SoilFertilizer urgency so the\n" ..
                  "fields that need attention first rise to the top.\n" ..
                  "Left tick: green OK · yellow WATCH · red URGENT."), literalTitle = true, literalBody = true },
        { title = FT.l10n("ft_soilnut_treatment", "TREATMENT"),
          -- [FT-LB] live SF_TREATMENT chord, not a hardcoded default.
          body  = FT.l10nFormat("ft_soilnut_help_treatment_body", "Prescriptions mirror the %s Soil Treatment\n" ..
                  "dialog (product rates + protection actions).\n" ..
                  "Disease stays Unscouted until you scout the field.", _liveChord("SF_TREATMENT", "Right Shift+T")),
          literalTitle = true, literalBody = true },
        { title = "NUTRIENT COLOURS",
          body  = FT.l10n("ft_soilnut_help_colours_body", "Green = on target  |  Yellow = fair  |  Red = poor.\n" ..
                  "Bars show current / expected (ppm for N/P/K)."), literalBody = true },
        { title = FT.l10n("ft_soilnut_help_ph_title", "pH + ORGANIC MATTER"),
          body  = FT.l10n("ft_soilnut_help_ph_body", "Optimal pH is 6.5 (band ~6.0–7.5).\n" ..
                  "OM is a 0–10 soil scale (not a percent).\n" ..
                  "Healthy band sits around 3.5–5.0."), literalTitle = true, literalBody = true },
    }) then return end

    local startY = self:drawAppHeader("Soil Fertilizer", "", nil, true)
    local x, contentY, cw, _ = self:contentInner()
    local scrollY = self:getContentScrollY()
    local y = startY + scrollY

    local mgr = _manager()
    if not mgr then
        self.r:appText(x, y - FT.py(12), FT.FONT.BODY,
            "Soil Fertilizer mod not detected.", RenderText.ALIGN_LEFT, FT.C.TEXT_DIM)
        self.r:appText(x, y - FT.py(30), FT.FONT.SMALL,
            "Install FS25_SoilFertilizer to use this app.", RenderText.ALIGN_LEFT, FT.C.TEXT_DIM)
        self:drawInfoIcon("_soilHelp", AC)
        return
    end

    local soilSys = mgr.soilSystem
    local settings = mgr.settings
    if not soilSys or not soilSys.isInitialized then
        self.r:appText(x, y - FT.py(12), FT.FONT.BODY,
            "Soil system is initializing...", RenderText.ALIGN_LEFT, FT.C.WARNING)
        self:drawInfoIcon("_soilHelp", AC)
        return
    end

    if settings then
        local en = settings.enabled ~= false
        -- Banner bottom is at y-22; leave clear air before FIELDS so Active
        -- never paints on top of the section header.
        self.r:appRect(x - FT.px(4), y - FT.py(22), cw + FT.px(8), FT.py(20),
            { AC[1] * 0.10, AC[2] * 0.10, AC[3] * 0.10, 0.95 })
        self.r:appText(x, y - FT.py(18), FT.FONT.SMALL,
            en and "Active" or "DISABLED", RenderText.ALIGN_LEFT, en and FT.C.POSITIVE or FT.C.WARNING)
        if soilSys.PFActive then
            self.r:appText(x + cw - FT.px(8), y - FT.py(18), FT.FONT.TINY,
                "PF DLC active", RenderText.ALIGN_RIGHT, FT.C.INFO)
        end
        y = y - FT.py(36)
    end

    local farmId = self.system.data:getPlayerFarmId()
    local ownedFields = self.system.data:getOwnedFields(farmId) or {}
    if #ownedFields == 0 then
        self.r:appText(x, y - FT.py(10), FT.FONT.BODY,
            "No owned fields found.", RenderText.ALIGN_LEFT, FT.C.TEXT_DIM)
        self:drawInfoIcon("_soilHelp", AC)
        return
    end

    local SC = _soilConstants()
    local ppm = (SC and SC.PPM_DISPLAY) or { N = 1, P = 1, K = 1 }
    local phOpt = (SC and SC.PH_OPTIMAL) or 6.5

    -- Cache + urgency sort once per open (FieldJobs / Rotation pattern).
    local cache = self.system._soilCardCache
    local idParts = {}
    for _, f in ipairs(ownedFields) do
        idParts[#idParts + 1] = tostring(f.id)
    end
    table.sort(idParts)
    -- Refresh periodically so nutrient/treatment values stay live while open.
    local now = (g_time and g_time) or 0
    local cacheKey = tostring(farmId) .. "|" .. table.concat(idParts, ",")
    local stale = cache == nil or cache.key ~= cacheKey
        or (cache.at ~= nil and (now - cache.at) > 2000)
    if stale then
        local cards = {}
        -- SF-73 (W1c): read once per refresh, for every card.
        local here = _playerFarmland()
        local live = _livePauses(soilSys, farmId)
        for _, f in ipairs(ownedFields) do
            local info = _pcall(function() return soilSys:getFieldInfo(f.id) end)
            local urgency = 0
            if type(soilSys.getFieldUrgency) == "function" then
                urgency = _pcall(function() return soilSys:getFieldUrgency(f.id) end) or 0
            end
            local card = {
                id = f.id,
                memberIds = f.memberIds,
                area = f.area or (info and info.fieldArea) or 0,
                crop = (info and info.lastCrop and FT.l10nAuto(info.lastCrop)) or f.cropName or FT.l10n("ft_auto_empty_3", "Empty"),
                info = info,
                urgency = tonumber(urgency) or 0,
            }
            -- Optional depth: a fault here never takes the card down (it draws as today).
            if info ~= nil then
                local okT, tgt = pcall(_targetBlock, soilSys, card, here, live)
                if okT then card.tgt = tgt end
            end
            cards[#cards + 1] = card
        end
        table.sort(cards, function(a, b)
            if a.urgency == b.urgency then return a.id < b.id end
            return a.urgency > b.urgency
        end)
        cache = { key = cacheKey, at = now, cards = cards }
        self.system._soilCardCache = cache
    end

    y = self:drawSection(y, FT.l10nFormat("ft_soilnut_fields_fmt", "FIELDS  (%d)", #cache.cards), true)

    for _, card in ipairs(cache.cards) do
        local info = card.info
        local uCol = _urgencyColor(card.urgency)
        local pad = FT.px(8)
        local innerX = x + pad
        local innerW = cw - pad * 2
        local treats = (info ~= nil) and _buildTreatments(info, SC, settings) or {}

        -- Size the card from real content so fields never paint over each other.
        local metricRows = (info ~= nil) and 8 or 0
        local metricH = metricRows * FT.py(24)
        local headerH = FT.py(40) -- title + chips on one band, ha under title
        local treatLineH = FT.py(15)
        local treatH = 0
        if info ~= nil then
            treatH = FT.py(6) + _treatmentLineCount(treats) * treatLineH
        else
            treatH = FT.py(20)
        end
        -- SF-73 (W1c): the target block's title and lines, only when Soil answered.
        local tgt = card.tgt
        local tgtH = (tgt ~= nil) and (FT.py(4) + (1 + #tgt.lines) * treatLineH) or 0
        local cardH = headerH + metricH + tgtH + treatH + FT.py(14)
        local cardBottom = y - cardH

        self.r:appRect(x - FT.px(2), cardBottom, cw + FT.px(4), cardH, FT.C.BG_CARD)
        self.r:appRect(x - FT.px(2), cardBottom, FT.px(3), cardH, uCol)

        -- Header band: Field # left, URGENT/FERT chips right (no second overlapping line).
        local urgencyTxt = _urgencyLabel(card.urgency)
        local showFert = info ~= nil and info.needsFertilization
        local fertTxt = FT.l10n("ft_soilnut_fert", "FERT")
        local chipGap = FT.px(5)
        local chipsW = _chipWidth(urgencyTxt)
        if showFert then
            chipsW = chipsW + chipGap + _chipWidth(fertTxt)
        end
        local rightEdge = x + cw - FT.px(6)
        local chipsLeft = rightEdge - chipsW
        local titleMaxChars = 18
        local titleBudget = chipsLeft - innerX - FT.px(10)
        if titleBudget > 0 then
            titleMaxChars = math.max(10, math.floor(titleBudget / FT.px(6.5)))
        end
        local crop = _truncate(card.crop, math.max(6, titleMaxChars - 10))
        local title = FT.l10nFormat("ft_soilnut_field_title_fmt", "Field #%s  ·  %s", tostring(card.id), crop)
        self.r:appText(innerX, y - FT.py(2), FT.FONT.BODY, title,
            RenderText.ALIGN_LEFT, FT.C.TEXT_BRIGHT, true)

        local chipY = y - FT.py(4)
        local cx = rightEdge
        if showFert then
            local fw = _chipWidth(fertTxt)
            cx = cx - fw
            _chip(self, cx, chipY, fertTxt, FT.C.WARNING)
            cx = cx - chipGap
        end
        local uw = _chipWidth(urgencyTxt)
        cx = cx - uw
        _chip(self, cx, chipY, urgencyTxt, uCol)

        local haTxt = (card.area and card.area > 0) and FT.l10nFormat("ft_auto_1f_ha", "%.1f ha", card.area) or ""
        if haTxt ~= "" then
            self.r:appText(innerX, y - FT.py(18), FT.FONT.SMALL, haTxt,
                RenderText.ALIGN_LEFT, FT.C.TEXT_DIM, true)
        end
        y = y - headerH

        if info == nil then
            self.r:appText(innerX, y, FT.FONT.SMALL, FT.l10n("ft_soilnut_no_soil_data_field", "No soil data for this field."),
                RenderText.ALIGN_LEFT, FT.C.MUTED, true)
            y = y - FT.py(16)
        else
            local ct = info.cropTargets
            local thresh = (SC and SC.STATUS_THRESHOLDS) or {}
            local tN = (ct and ct.N and ct.N.opt) or ((thresh.nitrogen and thresh.nitrogen.fair) or 50)
            local tP = (ct and ct.P and ct.P.opt) or ((thresh.phosphorus and thresh.phosphorus.fair) or 40)
            local tK = (ct and ct.K and ct.K.opt) or ((thresh.potassium and thresh.potassium.fair) or 40)

            local function ppmVal(v, factor)
                return math.floor((tonumber(v) or 0) * (factor or 1) + 0.5)
            end

            local nVal = info.nitrogen and info.nitrogen.value or 0
            local pVal = info.phosphorus and info.phosphorus.value or 0
            local kVal = info.potassium and info.potassium.value or 0
            y = _drawMetricBar(self, innerX, y, innerW, FT.l10nAuto("N"),
                FT.l10nFormat("ft_soil_ppm_pair", "%d / %d ppm", ppmVal(nVal, ppm.N), ppmVal(tN, ppm.N)),
                nVal / math.max(tN, 1), _statusColor(info.nitrogen and info.nitrogen.status))
            y = _drawMetricBar(self, innerX, y, innerW, FT.l10nAuto("P"),
                FT.l10nFormat("ft_soil_ppm_pair", "%d / %d ppm", ppmVal(pVal, ppm.P), ppmVal(tP, ppm.P)),
                pVal / math.max(tP, 1), _statusColor(info.phosphorus and info.phosphorus.status))
            y = _drawMetricBar(self, innerX, y, innerW, FT.l10nAuto("K"),
                FT.l10nFormat("ft_soil_ppm_pair", "%d / %d ppm", ppmVal(kVal, ppm.K), ppmVal(tK, ppm.K)),
                kVal / math.max(tK, 1), _statusColor(info.potassium and info.potassium.status))

            local phMode, phVal, phLast = _classifyPH(info)
            local phText, phRatio, phCol = _phBar(phMode, phVal, phLast, phOpt)
            y = _drawMetricBar(self, innerX, y, innerW, FT.l10nAuto("pH"),
                phText, phRatio, phCol)

            local om = info.organicMatter or 0
            local omCol = (om >= 3.5) and FT.C.POSITIVE or ((om >= 3.0) and FT.C.WARNING or FT.C.NEGATIVE)
            y = _drawMetricBar(self, innerX, y, innerW, FT.l10n("ft_soilnut_om", "OM"),
                string.format("%.1f / %.1f", om, OM_TARGET), om / OM_MAX, omCol)

            local weed = info.weedPressure or 0
            y = _drawMetricBar(self, innerX, y, innerW, FT.l10n("ft_soilnut_weed", "Weed"),
                string.format("%.0f / <%d", weed, PRESSURE_ACTION_THRESH),
                weed / 100, _barColor(weed / 100, true))

            local pest = info.pestPressure or 0
            y = _drawMetricBar(self, innerX, y, innerW, FT.l10n("ft_soilnut_pest", "Pest"),
                string.format("%.0f / <%d", pest, PRESSURE_ACTION_THRESH),
                pest / 100, _barColor(pest / 100, true))

            local shownD = info.shownDiseasePressure
            if shownD == nil then
                y = _drawMetricBar(self, innerX, y, innerW, FT.l10n("ft_soilnut_disease", "Disease"),
                    FT.l10n("ft_soilnut_unscouted", "Unscouted"), 0, FT.C.MUTED)
            else
                y = _drawMetricBar(self, innerX, y, innerW, FT.l10n("ft_soilnut_disease", "Disease"),
                    string.format("%.0f / <%d", shownD, PRESSURE_ACTION_THRESH),
                    shownD / 100, _barColor(shownD / 100, true))
            end

            if tgt ~= nil then
                y = y - FT.py(4)
                self.r:appText(innerX, y, FT.FONT.SMALL, FT.l10n("ft_soiltgt_title", "AUTO target"),
                    RenderText.ALIGN_LEFT, FT.C.TEXT_ACCENT, true)
                y = y - treatLineH
                for _, line in ipairs(tgt.lines) do
                    self.r:appText(innerX + FT.px(12), y, FT.FONT.SMALL, line.text,
                        RenderText.ALIGN_LEFT, line.color or FT.C.TEXT_NORMAL, true)
                    y = y - treatLineH
                end
            end

            y = y - FT.py(4)
            -- Beside a confirmed AUTO dose, the plan's rates are labelled the estimate they are.
            local planTitle = (tgt ~= nil and tgt.hasPass)
                and FT.l10n("ft_soilnut_treatment_plan_estimate", "TREATMENT PLAN (estimate)")
                or FT.l10n("ft_soilnut_treatment_plan", "TREATMENT PLAN")
            self.r:appText(innerX, y, FT.FONT.SMALL, planTitle,
                RenderText.ALIGN_LEFT, FT.C.TEXT_ACCENT, true)
            y = y - treatLineH
            if #treats == 0 then
                self.r:appText(innerX, y, FT.FONT.SMALL,
                    FT.l10n("ft_soilnut_no_actions", "No actions - levels look fine."),
                    RenderText.ALIGN_LEFT, FT.C.POSITIVE, true)
                y = y - treatLineH
            else
                for _, row in ipairs(treats) do
                    self.r:appText(innerX, y, FT.FONT.SMALL, row.label,
                        RenderText.ALIGN_LEFT, row.color or FT.C.TEXT_DIM, true)
                    y = y - treatLineH
                    local products = _splitProducts(row.text)
                    local bodyColor = FT.C.TEXT_NORMAL
                    if row.label == "pH" and row.color == FT.C.MUTED then
                        bodyColor = FT.C.MUTED
                    end
                    for _, part in ipairs(products) do
                        -- Full rate strings (no 42-char truncate) — one product per line.
                        self.r:appText(innerX + FT.px(12), y, FT.FONT.SMALL, part,
                            RenderText.ALIGN_LEFT, bodyColor, true)
                        y = y - treatLineH
                    end
                end
            end
        end

        -- Pin cursor to the pre-sized card bottom, then gap before the next card.
        y = cardBottom - FT.py(10)
    end

    self:setContentHeight(startY - y + scrollY + FT.py(28))
    self:drawInfoIcon("_soilHelp", AC)
    self:drawScrollBar()
end)
