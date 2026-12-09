--!load: src/core/Constants.lua, src/utils/DataProvider.lua
-- #236: the forecast that runs without Weather Guard keyed its rain chance and its seasonal
-- temperature by 0 to 3, but the game numbers its seasons 1 to 4 (Season.SPRING = 1, SUMMER = 2,
-- AUTUMN = 3, WINTER = 4; env.currentSeason holds those values). Spring read the summer row,
-- summer the autumn row, autumn the winter row, and winter fell to the default (0.25 and 15).
--
-- THE ENTRY-POINT BAR. The numbers come out of the real FT_DataProvider:getWeather. The world is
-- a stand-in for the game: an environment whose currentSeason is the game's number, a weather
-- system that reports a fixed temperature and no cloud, and no Weather Guard, so the legacy
-- projection runs. Nothing here recomputes the tables. On day 5 of the forecast the blend is 1,
-- so the rain chance is the season's own rain value and the temperature moves 30% of the way to
-- the season's own mid temperature.

local function group(name, fn)
    local ok, err = pcall(fn)
    if not ok then T.ok(name .. " [group crashed]", false, tostring(err)) end
end

-- The engine's own numbers (read in game on FS25 1.25.1.0). Set here, as the game sets them.
Season = { SPRING = 1, SUMMER = 2, AUTUMN = 3, WINTER = 4 }

local NAMES = { [1] = "spring", [2] = "summer", [3] = "autumn", [4] = "winter" }
-- What each season must give on day 5, from the table the code states for it (rain chance in percent,
-- and the temperature in degrees from a start of 0): rain 30, 12, 28, 35; mid temperature 12, 24, 14, 2.
local WANT_RAIN = { [1] = 30, [2] = 12, [3] = 28, [4] = 35 }
local WANT_TEMP = { [1] = 3,  [2] = 7,  [3] = 4,  [4] = 0 }   -- floor(0 + (mid - 0) * 1 * 0.3)

--- The forecast the real getWeather gives for a season number (nil = the game gives none).
local function forecastFor(season)
    g_currentMission.weatherGuard = nil
    g_currentMission.time = (g_currentMission.time or 0) + 100000   -- past the 2 s cache
    g_currentMission.environment = {
        currentSeason = season,
        weatherSystem = {
            getCurrentTemperature = function() return 0 end,
            getRainFallScale = function() return 0 end,
            getCloudCoverage = function() return 0 end,
        },
    }
    local w = FT_DataProvider.new():getWeather()
    return w and w.forecast
end

group("R reached", function()
    local fc = forecastFor(1)
    T.ok("R1 [reached] the legacy projection runs: 5 days, source projected", type(fc) == "table" and #fc == 5 and fc[5].source == "projected")
end)

group("S each season uses its own row", function()
    for season = 1, 4 do
        local fc = forecastFor(season)
        local d5 = fc and fc[5] or {}
        T.eq("S" .. season .. "a " .. NAMES[season] .. " (game number " .. season .. ") day-5 rain chance is its own", d5.rainProb, WANT_RAIN[season])
        T.eq("S" .. season .. "b " .. NAMES[season] .. " day-5 temperature moves toward its own mid temperature", d5.temperature, WANT_TEMP[season])
    end
end)

group("W winter is not the default", function()
    local fc = forecastFor(4)
    -- The default row (an unknown season) is 25 percent rain and a mid temperature of 15.
    T.ok("W1 winter does not fall to the default row (rain 25, mid 15 would give temperature 4)", fc[5].rainProb ~= 25 and fc[5].temperature ~= 4)
end)

group("U a season the table does not know", function()
    local fc = forecastFor(nil)
    T.eq("U1 no season keeps the spring row (rain 30)", fc[5].rainProb, 30)
    fc = forecastFor(0)
    T.eq("U2 season 0 is not a game season: the default row (rain 25)", fc[5].rainProb, 25)
    fc = forecastFor(5)
    T.eq("U3 season 5 is not a game season: the default row (rain 25)", fc[5].rainProb, 25)
    T.eq("U4 the default row's temperature moves toward 15: floor(0 + 15 * 0.3)", fc[5].temperature, 4)
end)
