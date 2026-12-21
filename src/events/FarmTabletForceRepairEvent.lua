-- =========================================================
-- FarmTabletForceRepairEvent
--
-- Force-complete the tablet repair on a dedicated server.
--
-- The tablet display state is client-local (each player's own tablet can break),
-- but the repair fee has to be charged on the server. A client that force-repairs
-- sends this event; the server charges the fee to the SENDER'S OWN farm and sends
-- the confirm back to that one connection; the receiving client then completes its
-- local repair.
--
-- The farm id in the message is not trusted. The server reads the sender's farm from
-- its own record of the connection (FSBaseMission:getFarmId(connection)), so a client
-- cannot charge another farm. The field stays in the message so both ends read the
-- same bytes, and the server ignores it. The confirm goes to the sender only, so
-- no other player's repair is completed by it.
-- =========================================================

FarmTabletForceRepairEvent = FarmTabletForceRepairEvent or {}
local FarmTabletForceRepairEvent_mt = Class(FarmTabletForceRepairEvent, Event)

InitEventClass(FarmTabletForceRepairEvent, "FarmTabletForceRepairEvent")

function FarmTabletForceRepairEvent.emptyNew()
    local self = Event.new(FarmTabletForceRepairEvent_mt)
    return self
end

function FarmTabletForceRepairEvent.new(farmId)
    local self = FarmTabletForceRepairEvent.emptyNew()
    self.farmId = farmId
    return self
end

function FarmTabletForceRepairEvent:readStream(streamId, connection)
    self.farmId = streamReadInt32(streamId)
    self:run(connection)
end

function FarmTabletForceRepairEvent:writeStream(streamId, connection)
    streamWriteInt32(streamId, self.farmId)
end

--- The farm a connection acts for, as the server knows it, or nil. A connection with no
--- player, the spectator farm (0) and the invalid farm pay nothing.
---@param connection table|nil
---@return number|nil farmId
function FarmTabletForceRepairEvent.senderFarmId(connection)
    if connection == nil or g_currentMission == nil or g_currentMission.getFarmId == nil then
        return nil
    end
    local ok, farmId = pcall(g_currentMission.getFarmId, g_currentMission, connection)
    if not ok or type(farmId) ~= "number" then
        return nil
    end
    local invalid = FarmManager ~= nil and FarmManager.INVALID_FARM_ID or 15
    if farmId <= 0 or farmId == invalid then
        return nil
    end
    return farmId
end

function FarmTabletForceRepairEvent:run(connection)
    if g_server ~= nil then
        -- Server authority: charge the fee to the sender's own farm (never the farm the
        -- message names), then confirm to that connection only so the requesting client
        -- can complete its local repair.
        local farmId = FarmTabletForceRepairEvent.senderFarmId(connection)
        if farmId == nil then
            return
        end
        local fee = FT ~= nil and FT.FORCE_REPAIR_FEE or 3000
        local ok = false
        pcall(function()
            local farm = g_farmManager ~= nil and g_farmManager:getFarmById(farmId) or nil
            if farm ~= nil and farm.changeBalance ~= nil then
                farm:changeBalance(-fee, MoneyType.OTHER)
                if g_currentMission ~= nil and g_currentMission.addMoneyChange ~= nil then
                    g_currentMission:addMoneyChange(-fee, farmId, MoneyType.OTHER, true)
                end
                ok = true
            end
        end)
        if ok and connection.sendEvent ~= nil then
            connection:sendEvent(FarmTabletForceRepairEvent.new(farmId))
        end
    elseif g_FarmTablet ~= nil and g_FarmTablet.ui ~= nil then
        -- Receiving client: the fee is charged, finish the local repair.
        pcall(function()
            g_FarmTablet.ui:_completeLocalForceRepair()
        end)
    end
end
