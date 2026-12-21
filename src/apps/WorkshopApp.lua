-- =========================================================
-- FarmTablet v2 – Workshop App
-- • Detects workshop placeables owned by the player's farm
-- • Detects nearby vehicles (35 m radius)
-- • Shows diagnostics: fuel, wear, operating hours
-- • "REPAIR" button uses FS25 wear/repair APIs
-- =========================================================

--- serviceShed / myWorkshop_01 → Service Shed / My Workshop 01
local function _prettyShopName(name)
    name = tostring(name or "")
    if name == "" then return "Workshop" end
    name = name:match("([^/\\]+)$") or name
    name = name:gsub("%.xml$", "")
    name = name:gsub("(%l)(%u)", "%1 %2")
    name = name:gsub("(%u+)(%u%l)", "%1 %2")
    name = name:gsub("[_%-]+", " ")
    name = name:gsub("%s+", " "):match("^%s*(.-)%s*$") or name
    return (name:lower():gsub("(%a)([%w']*)", function(a, b)
        return a:upper() .. b
    end))
end

FarmTabletUI:registerDrawer(FT.APP.WORKSHOP, function(self)
    local AC = FT.appColor(FT.APP.WORKSHOP)

    if self:drawHelpPage("_workshopHelp", FT.APP.WORKSHOP, "Workshop", AC, {
        { title = "NEARBY VEHICLES",
          body  = "Any vehicle within 35 metres appears automatically.\n" ..
                  "Walk closer to a machine to see it in the list.\n" ..
                  "Up to 6 vehicles are shown at a time." },
        { title = "SELECT / UNPIN",
          body  = "Click SELECT on a vehicle to pin its diagnostics in\n" ..
                  "the panel below. Pinned vehicles stay visible even\n" ..
                  "when you walk away. Click UNPIN to release it." },
        { title = "FUEL BAR",
          body  = "Shows current fuel level, litres remaining, and tank\n" ..
                  "capacity (e.g. 78%  (390L / 500L)).\n" ..
                  "Green >= 50%  |  Yellow >= 20%  |  Red < 20%." },
        { title = "WEAR BAR",
          body  = "Component wear as a percentage (0% = new, 100% = worn).\n" ..
                  "Green <= 30%  |  Yellow <= 65%  |  Red > 65%.\n" ..
                  "High wear reduces vehicle efficiency and can cause\n" ..
                  "breakdowns - repair before reaching 80%." },
        { title = "REPAIR BUTTON",
          body  = "Only shown when a workshop placeable is on your farm\n" ..
                  "and the selected vehicle has more than 2% wear.\n" ..
                  "Click to instantly restore the vehicle to new condition." },
    }) then return end

    local data   = self.system.data
    local farmId = data:getPlayerFarmId()
    local nearby = data:getNearbyVehicles(35)

    -- Locate owned workshop placeables
    local workshops = {}
    if g_currentMission and g_currentMission.placeableSystem then
        for _, p in pairs(g_currentMission.placeableSystem.placeables) do
            local isWorkshop = p.spec_workshop ~= nil
            if not isWorkshop then
                local tn = (p.typeName or p.className or ""):lower()
                if tn:find("workshop") then isWorkshop = true end
            end
            if isWorkshop then
                local ownerOk = true
                if p.getOwnerFarmId then ownerOk = (p:getOwnerFarmId() == farmId) end
                if ownerOk then table.insert(workshops, p) end
            end
        end
    end

    local sel    = self.system.workshopSelectedVehicle
    local shopsText = (#workshops == 1) and FT.l10nFormat("ft_workshop_shop_one", "%d shop", #workshops)
        or FT.l10nFormat("ft_workshop_shops", "%d shops", #workshops)
    local nearbyText = (#nearby == 1) and FT.l10nFormat("ft_workshop_vehicle_nearby_one", "%d vehicle nearby", #nearby)
        or FT.l10nFormat("ft_workshop_vehicles_nearby", "%d vehicles nearby", #nearby)
    local startY = self:drawAppHeader("Workshop", shopsText .. "  |  " .. nearbyText, nil, true)
    local x, contentY, cw, _ = self:contentInner()
    local scrollY = self:getContentScrollY()
    local y    = startY + scrollY

    -- Validate selection is still nearby
    if sel then
        local found = false
        for _, v in ipairs(nearby) do if v.vehicle == sel then found = true; break end end
        if not found then self.system.workshopSelectedVehicle = nil; sel = nil end
    end

    -- Workshop status banner (sized from content, clear gap before NEARBY).
    local accent = AC
    local pad = FT.px(8)
    local bannerH = FT.py(18)
    if #workshops == 0 then
        local bannerBottom = y - bannerH
        self.r:appRect(x - FT.px(4), bannerBottom, cw + FT.px(8), bannerH,
            {accent[1]*0.12, accent[2]*0.12, accent[3]*0.12, 0.95})
        self.r:appText(x + pad, y - FT.py(12), FT.FONT.SMALL,
            "No workshop found on this farm  (repairs disabled)",
            RenderText.ALIGN_LEFT, FT.C.WARNING)
        -- Extra air so the next section header cannot sit inside this bar.
        y = bannerBottom - FT.py(14)
    else
        local ws = workshops[1]
        local wsName = "Workshop"
        if ws.getName then
            local n = ws:getName()
            if n ~= nil and tostring(n) ~= "" then wsName = tostring(n) end
        end
        if wsName == "Workshop" and ws.configFileName then
            wsName = ws.configFileName:match("([^/\\]+)%.xml$") or wsName
        end
        wsName = _prettyShopName(wsName)
        local bannerBottom = y - bannerH
        self.r:appRect(x - FT.px(4), bannerBottom, cw + FT.px(8), bannerH,
            {accent[1]*0.10, accent[2]*0.10, accent[3]*0.10, 0.95})
        self.r:appText(x + pad, y - FT.py(12), FT.FONT.SMALL, wsName,
            RenderText.ALIGN_LEFT, FT.C.POSITIVE)
        self.r:appText(x + cw - pad, y - FT.py(12), FT.FONT.TINY, "REPAIRS AVAILABLE",
            RenderText.ALIGN_RIGHT, FT.C.TEXT_ACCENT)
        y = bannerBottom - FT.py(14)
    end

    if #nearby == 0 then
        self.r:appText(x + pad, y, FT.FONT.BODY, "No vehicles within 35 m.",
            RenderText.ALIGN_LEFT, FT.C.TEXT_DIM)
        self.r:appText(x + pad, y - FT.py(18), FT.FONT.SMALL,
            "Walk closer to a vehicle to inspect it.", RenderText.ALIGN_LEFT, FT.C.MUTED)
        self:drawInfoIcon("_workshopHelp", AC)
        return
    end

    y = self:drawSection(y, FT.l10nFormat("ft_workshop_nearby_fmt", "NEARBY  (%d)", #nearby), true)
    local btnW = FT.px(46)
    local btnH = FT.py(18)

    for i = 1, #nearby do
        local v = nearby[i]
        local isSel = (v.vehicle == sel)
        if isSel then
            self.r:appRect(x - FT.px(4), y - FT.py(4), cw + FT.px(8), btnH + FT.py(6),
                {accent[1]*0.12, accent[2]*0.12, accent[3]*0.12, 0.95})
        end
        local nm = v.name
        if FT.utf8Len(nm) > 22 then nm = FT.utf8Sub(nm, 20) .. ">" end
        -- Same left pad as shop banner / section header text.
        self.r:appText(x + pad, y, FT.FONT.SMALL, nm, RenderText.ALIGN_LEFT,
            isSel and FT.C.TEXT_BRIGHT or FT.C.TEXT_NORMAL)
        local wearColor = v.wearPct <= 30 and FT.C.POSITIVE or v.wearPct <= 65 and FT.C.WARNING or FT.C.NEGATIVE
        self.r:appText(x + cw - btnW - FT.px(62), y, FT.FONT.TINY,
            FT.l10nFormat("ft_workshop_near_row_fmt", "%sm  %s%%W", v.distance, v.wearPct), RenderText.ALIGN_LEFT,
            v.wearPct > 65 and wearColor or FT.C.TEXT_DIM, true)
        local vehicle = v.vehicle
        local btn = self.r:button(x + cw - btnW, y - FT.py(5), btnW, btnH,
            FT.l10nAuto(isSel and "UNPIN" or "SELECT"), isSel and FT.C.BTN_ACTIVE or FT.C.BTN_NEUTRAL,
            { onClick = function()
                self.system.workshopSelectedVehicle = isSel and nil or vehicle
                self:switchApp(FT.APP.WORKSHOP)
            end }, true)
        table.insert(self._contentBtns, btn)
        y = y - FT.py(24)
    end

    if not sel then
        y = y - FT.py(4)
        self.r:appText(x, y, FT.FONT.SMALL, "Select a vehicle above to inspect.",
            RenderText.ALIGN_LEFT, FT.C.TEXT_DIM)
        self:drawInfoIcon("_workshopHelp", AC)
        return
    end

    local selData = nil
    for _, v in ipairs(nearby) do if v.vehicle == sel then selData = v; break end end
    if not selData then self:drawInfoIcon("_workshopHelp", AC); return end

    y = y - FT.py(4)
    y = self:drawRule(y, 0.4)
    y = self:drawSection(y, "DIAGNOSTICS")

    local fullName = (sel.getFullName and sel:getFullName()) or selData.name
    if FT.utf8Len(fullName) > 26 then fullName = FT.utf8Sub(fullName, 24) .. ">" end
    y = self:drawRow(y, "Vehicle", fullName)

    local fuelPct   = selData.fuelPct
    local fuelColor = fuelPct >= 50 and FT.C.POSITIVE or fuelPct >= 20 and FT.C.WARNING or FT.C.NEGATIVE
    y = self:drawRow(y, "Fuel",
        FT.l10nFormat("ft_workshop_fuel_fmt", "%.0f%%  (%.0fL / %.0fL)", fuelPct, selData.fuel, selData.fuelCap), nil, fuelColor, nil, true)
    y = y + FT.py(FT.SP.ROW) - FT.py(16)
    y = self:drawBar(y, fuelPct, 100, fuelColor)

    local wearPct   = selData.wearPct
    local wearColor = wearPct <= 30 and FT.C.POSITIVE or wearPct <= 65 and FT.C.WARNING or FT.C.NEGATIVE
    y = self:drawRow(y - FT.py(4), "Wear", string.format("%d%%", wearPct), nil, wearColor, nil, true)
    y = y + FT.py(FT.SP.ROW) - FT.py(16)
    y = self:drawBar(y, wearPct, 100, wearColor)

    y = self:drawRow(y - FT.py(4), "Operating Hours", selData.opHours .. " h")

    local pendingUntil = self.system.workshopRepairPending and self.system.workshopRepairPending[sel]
    -- While a sent repair is unanswered (5 s) the button is not drawn: no second charge.
    local repairPending = pendingUntil ~= nil and pendingUntil > (g_currentMission.time or 0)
    if #workshops > 0 and wearPct > 2 and not repairPending then
        y = y - FT.py(8)
        local _, repairBtn = self:drawButton(y, FT.l10nAuto("REPAIR VEHICLE"), FT.C.BTN_PRIMARY, {
                onClick = function()
                    -- The engine's own repair: the same event the base game's workshop
                    -- screen sends. The server charges the repair price to the vehicle's
                    -- farm and sets the damage to 0 (WearableRepairEvent, Wearable:repairVehicle).
                    local repaired = false
                    local pend = self.system.workshopRepairPending
                    local now = g_currentMission.time or 0
                    if pend ~= nil and pend[sel] ~= nil and pend[sel] > now then return end
                    if sel.repairVehicle ~= nil and sel.getRepairPrice ~= nil and WearableRepairEvent ~= nil
                        and g_client ~= nil and g_client:getServerConnection() ~= nil then
                        -- The server charges the vehicle's own farm, so that farm's money is what counts.
                        local canPay = false
                        local ownerFarm = sel.getOwnerFarmId and g_farmManager and g_farmManager:getFarmById(sel:getOwnerFarmId())
                        if ownerFarm ~= nil and ownerFarm.money ~= nil then
                            canPay = ownerFarm.money >= sel:getRepairPrice()
                        end
                        if canPay then
                            g_client:getServerConnection():sendEvent(WearableRepairEvent.new(sel, true))
                            -- The server applies the repair; on a client the result arrives later.
                            -- Until then (5 s) the button is not drawn, so a second click cannot charge twice.
                            self.system.workshopRepairPending = self.system.workshopRepairPending or {}
                            self.system.workshopRepairPending[sel] = now + 5000
                            repaired = true
                        elseif InfoDialog ~= nil and g_i18n ~= nil then
                            InfoDialog.show(g_i18n:getText("shop_messageNotEnoughMoneyToBuy"))
                        end
                    end
                    if repaired then
                        self.system.data:invalidate()
                        self:switchApp(FT.APP.WORKSHOP)
                    end
                end
            }, true)
    end

    self:setContentHeight(startY - y + scrollY)
    self:drawScrollBar()
    self:drawInfoIcon("_workshopHelp", AC)
end)
