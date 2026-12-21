--!load: src/core/Constants.lua, src/events/FarmTabletForceRepairEvent.lua
-- FT-247-force_repair_sender_farm_test.lua: the force repair fee is charged to the sender's own farm
-- (Realistic-Farming/FS25_FarmTablet#247).
--
-- THE BUG. FarmTabletForceRepairEvent read the farm id from the network message and the server charged
-- that farm the repair fee (3000). A client could name any farm, as often as it liked, and that farm paid.
-- The confirmation was broadcast, so every other client whose own tablet was in repair completed its
-- repair for free.
--
-- THE RULE. The server charges the farm it knows the sender by (FSBaseMission:getFarmId(connection)), never
-- the farm in the message; a sender with no player, the spectator farm or the invalid farm pays nothing and
-- gets no confirmation; the confirmation goes to the sender's connection only.
--
-- THE ENTRY-POINT BAR. The event is delivered to the server the way the engine delivers one: the client
-- builds FarmTabletForceRepairEvent.new(farmId) and writes it (writeStream) into a stream; the server makes
-- an empty event of the class and reads it (readStream) together with the connection, and readStream runs
-- it. The money lands on real farm objects whose changeBalance is the only thing that moves a balance.
-- Only engine objects are stubbed: the mission (getFarmId answers the farm of a connection, as the engine
-- does through the player of the connection, and nil when there is none), the farm manager, the server
-- and the connections.
--
-- What this bar does not do: it does not run the tablet's own repair screen, and it does not run a real
-- multiplayer session. The server cannot know whether a client's tablet is in repair (that state is on
-- the client), so a sender can still charge its own farm repeatedly; that harms only the sender's farm.

local FEE = 3000

local function group(name, fn)
    local ok, err = pcall(fn)
    if not ok then T.ok(name .. " [group crashed]", false, tostring(err)) end
end

-- A server world: farms 0 (the spectator farm, which exists in the game), 1 to 3 and 15 (the invalid id,
-- present here so a check that skips it would show) with 100000 each, and the engine surface the event
-- reaches. opts.hostFarm is the farm of a listen host's local player; a dedicated server has none.
local function world(opts)
    opts = opts or {}
    local w = { charges = {}, changes = {}, broadcasts = 0, sent = {}, completed = 0 }
    w.farms = {}
    for _, id in ipairs({ 0, 1, 2, 3, 15 }) do
        local farm = { id = id, balance = 100000 }
        if not (opts.noChangeBalanceFor == id) then
            farm.changeBalance = function(self, amount, moneyType)
                self.balance = self.balance + amount
                w.charges[#w.charges + 1] = { farm = self.id, amount = amount, moneyType = moneyType }
            end
        end
        w.farms[id] = farm
    end
    FarmManager = { SPECTATOR_FARM_ID = 0, SINGLEPLAYER_FARM_ID = 1, INVALID_FARM_ID = 15 }
    g_farmManager = { getFarmById = function(_, id) return w.farms[id] end }
    g_currentMission = {
        -- the engine (FSBaseMission:getFarmId): with a connection, the farm of the player behind it, nil
        -- when there is none; with no connection, the local player's farm (a listen host), else nil
        getFarmId = function(_, connection)
            if connection == nil then return opts.hostFarm end
            return connection.farmId
        end,
        addMoneyChange = function(_, amount, farmId, moneyType, show)
            w.changes[#w.changes + 1] = { amount = amount, farm = farmId, moneyType = moneyType, show = show }
        end,
    }
    g_server = { broadcastEvent = function() w.broadcasts = w.broadcasts + 1 end }
    g_client = nil
    g_FarmTablet = { ui = { _completeLocalForceRepair = function() w.completed = w.completed + 1 end } }
    return w
end

local function connection(w, farmId)
    return { farmId = farmId, sendEvent = function(self, event) w.sent[#w.sent + 1] = { to = self, event = event } end }
end

-- The engine's path: the client writes the event, the server reads it with the connection.
local function deliver(namedFarm, conn)
    local stream = _sfMockStream()
    FarmTabletForceRepairEvent.new(namedFarm):writeStream(stream, nil)
    local ev = FarmTabletForceRepairEvent.emptyNew()
    ev:readStream(stream, conn)
    return stream, ev
end

local function chargedTo(w, farmId)
    local n, total = 0, 0
    for _, c in ipairs(w.charges) do
        if c.farm == farmId then n = n + 1; total = total + c.amount end
    end
    return n, total
end

-- ── R: the sender's own farm pays, whatever the message names ─────────────────────────────
group("R", function()
    local w = world()
    local c1, c2 = connection(w, 1), connection(w, 2)
    deliver(2, c1)   -- farm 1's connection names farm 2
    T.eq("R1 a message naming farm 2 from farm 1's connection leaves farm 2's balance alone", w.farms[2].balance, 100000)
    local n1, t1 = chargedTo(w, 1)
    T.eq("R2 farm 1, the sender, is charged once", n1, 1)
    T.eq("R3 and by the fee", t1, -FEE)
    T.eq("R4 farm 2 is not charged at all", (chargedTo(w, 2)), 0)
    T.eq("R5 the money change shown is for farm 1", w.changes[1] and w.changes[1].farm, 1)
    T.eq("R6 the money change is the fee", w.changes[1] and w.changes[1].amount, -FEE)
    T.eq("R7 the confirmation goes out once", #w.sent, 1)
    T.ok("R8 and to the sender's connection", w.sent[1] ~= nil and w.sent[1].to == c1, "sent to another connection")
    T.eq("R9 the server broadcasts nothing", w.broadcasts, 0)
    T.eq("R10 another farm's connection gets no confirmation", (function()
        local n = 0
        for _, s in ipairs(w.sent) do if s.to == c2 then n = n + 1 end end
        return n
    end)(), 0)
    T.eq("R11 the confirmation names the farm that was charged", w.sent[1] and w.sent[1].event.farmId, 1)
end)

group("R-named", function()
    -- whatever farm id the message names, only the sender pays
    local named = { 3, 99, 0, 15, -1 }
    for _, id in ipairs(named) do
        local w = world()
        deliver(id, connection(w, 1))
        local n1 = chargedTo(w, 1)
        T.eq("RN a message naming " .. tostring(id) .. " charges farm 1 once", n1, 1)
        T.eq("RN and farms 2 and 3 not at all (naming " .. tostring(id) .. ")", (chargedTo(w, 2)) + (chargedTo(w, 3)), 0)
    end
end)

group("R-repeat", function()
    -- the server cannot know the tablet's state, so a sender can charge its own farm again; nobody else pays
    local w = world()
    local c1 = connection(w, 1)
    deliver(2, c1); deliver(3, c1); deliver(2, c1)
    local n1, t1 = chargedTo(w, 1)
    T.eq("RR1 three events from farm 1 charge farm 1 three times", n1, 3)
    T.eq("RR2 by three fees", t1, -3 * FEE)
    T.eq("RR3 and farms 2 and 3 stay untouched", w.farms[2].balance + w.farms[3].balance, 200000)
end)

-- ── A: a sender that cannot pay pays nothing and gets no confirmation ─────────────────────
group("A", function()
    local cases = {
        { "no player behind the connection", nil },
        { "the spectator farm", 0 },
        { "the invalid farm", 15 },
    }
    for _, case in ipairs(cases) do
        local w = world()
        local conn = connection(w, case[2])
        deliver(1, conn)   -- the message names a real farm
        T.eq("A " .. case[1] .. ": no farm is charged", #w.charges, 0)
        T.eq("A " .. case[1] .. ": no money change", #w.changes, 0)
        T.eq("A " .. case[1] .. ": no confirmation", #w.sent, 0)
        T.eq("A " .. case[1] .. ": nothing broadcast", w.broadcasts, 0)
    end
    -- no connection on a listen host: the engine answers with the host's own farm, which must not pay
    local w = world({ hostFarm = 2 })
    deliver(1, nil)
    T.eq("A a delivery with no connection charges nothing (not the host's farm either)", #w.charges, 0)
    T.eq("A and confirms nothing", #w.sent + w.broadcasts, 0)
end)

-- ── C: controls that hold before and after ────────────────────────────────────────────────
group("C", function()
    local w = world()
    local c1 = connection(w, 1)
    deliver(1, c1)   -- the honest request: the tablet names its own farm
    local n1, t1 = chargedTo(w, 1)
    T.eq("C1 an honest request charges farm 1 once", n1, 1)
    T.eq("C2 by the fee", t1, -FEE)
    T.eq("C3 with the OTHER money type", w.charges[1] and w.charges[1].moneyType, MoneyType.OTHER)
    T.eq("C4 and the money change uses the same type and shows", w.changes[1] and (w.changes[1].moneyType == MoneyType.OTHER and w.changes[1].show == true), true)
    T.ok("C5 the sender gets its confirmation (one event, on its own connection)", #w.sent == 1 and w.sent[1].to == c1,
        "sent=" .. tostring(#w.sent) .. " broadcasts=" .. tostring(w.broadcasts))

    local w2 = world({ noChangeBalanceFor = 1 })
    deliver(1, connection(w2, 1))
    T.eq("C6 a farm that cannot change its balance gets no confirmation", #w2.sent + w2.broadcasts, 0)

    local stream = _sfMockStream()
    FarmTabletForceRepairEvent.new(2):writeStream(stream, nil)
    local ev = FarmTabletForceRepairEvent.emptyNew()
    ev.farmId = streamReadInt32(stream)
    T.eq("C7 the message still carries one Int32 with the id", ev.farmId, 2)
    T.eq("C8 and the stream is drained with no type or length error", stream.typeErrors + stream.underflows + (#stream.q - (stream.r - 1)), 0)
end)

-- ── L: the receiving client completes its own repair, once ────────────────────────────────
group("L", function()
    local w = world()
    g_server = nil   -- a client
    FarmTabletForceRepairEvent.new(1):run(nil)
    T.eq("L1 the client that receives the confirmation completes its repair once", w.completed, 1)
    local w2 = world()
    deliver(1, connection(w2, 1))
    T.eq("L2 the server itself never completes a tablet repair", w2.completed, 0)
end)
