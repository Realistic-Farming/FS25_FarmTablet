--!load: src/core/Constants.lua, src/utils/DataProvider.lua
-- The tablet's forecast with Weather Guard read one sampled moment of each day (getForecastRain and
-- getForecastTemperature). A 3-hour shower at 06:00 read as a dry day when the sample fell on a dry
-- slot. Weather Guard now has day reads (getForecastDayRain: the day's largest rain scale, rain hours,
-- covered hours; getForecastDayTemperature: the day's high and low), and the tablet reads those.
-- Without the day reads (an older Weather Guard) it reads what it read before.
--
-- THE ENTRY-POINT BAR. Everything comes out of the real FT_DataProvider:getWeather. The world is a
-- stand-in for Weather Guard on g_currentMission.weatherGuard (the handle the tablet reads): a table
-- of per-day numbers that the one-moment getters and the day reads both answer from, so the two
-- readers can disagree about the same day, as they do in the game. Nothing recomputes the tablet's rules
-- except the day's expected condition, which is written out again per row.

local function group(name, fn)
    local ok, err = pcall(fn)
    if not ok then T.ok(name .. " [group crashed]", false, tostring(err)) end
end

Season = { SPRING = 1, SUMMER = 2, AUTUMN = 3, WINTER = 4 }

-- day -> { moment = rain at the sampled moment, dayRain = {rainScale,rainHours,coveredHours}|false,
--          moment temperature, dayTemp = {high,low}|false }
local function world(days, opts)
    opts = opts or {}
    local calls = { moment = 0, day = 0 }
    local wg = {
        getCurrentSky = function() return { rainScale = 0, temperature = 10, cloudCoverage = 0, humidity = 0.5 } end,
        getWeatherMode = function() return 1 end,
        getWeatherModeName = function() return "Real" end,
        getForecastHorizonDays = function() return opts.horizon or 5 end,
        getForecastRain = function(_, d) calls.moment = calls.moment + 1; local e = days[d]; return e and e.moment end,
        getForecastTemperature = function(_, d) local e = days[d]; return e and e.momentTemp end,
    }
    if not opts.old then
        wg.getForecastDayRain = function(_, d)
            calls.day = calls.day + 1
            if opts.dayRainThrows then error("boom") end
            local e = days[d]; return e and e.dayRain or nil
        end
        wg.getForecastDayTemperature = function(_, d) local e = days[d]; return e and e.dayTemp or nil end
    end
    g_currentMission.weatherGuard = wg
    g_currentMission.time = (g_currentMission.time or 0) + 100000   -- past the 2 s cache
    g_currentMission.environment = {
        currentSeason = 1,
        weatherSystem = { getCurrentTemperature = function() return 10 end, getRainFallScale = function() return 0 end,
                          getCloudCoverage = function() return 0 end },
    }
    return calls
end
local function forecast() local w = FT_DataProvider.new():getWeather(); return w and w.forecast, w end

-- Day 1: a 3-hour shower the sampled moment misses. Day 2: a storm day. Day 3: dry both ways.
-- Day 4: the day has no high (engine does not cover it). Day 5: the day read is nil (past the horizon).
local DAYS = {
    [1] = { moment = 0,    momentTemp = 9,  dayRain = { rainScale = 0.45, rainHours = 3, coveredHours = 24 }, dayTemp = { high = 24.39, low = 15.37 } },
    [2] = { moment = 0.2,  momentTemp = 12, dayRain = { rainScale = 0.85, rainHours = 10, coveredHours = 24 }, dayTemp = { high = 18.6, low = 9 } },
    [3] = { moment = 0,    momentTemp = 14, dayRain = { rainScale = 0,    rainHours = 0, coveredHours = 24 }, dayTemp = { high = 22.2, low = 11 } },
    [4] = { moment = 0.3,  momentTemp = 13, dayRain = { rainScale = 0.04, rainHours = 0, coveredHours = 12 }, dayTemp = { low = 8 } },
}

group("R reached", function()
    world(DAYS)
    local fc, w = forecast()
    T.ok("R1 [reached] the Weather Guard forecast runs, real", type(fc) == "table" and w.forecastIsReal == true and fc[1].source == "weatherguard")
end)

group("D the day reads are used", function()
    local calls = world(DAYS)
    local fc = forecast()
    T.eq("D1 a shower the sampled moment misses: the day is Rainy", fc[1].condKey, "rain")
    T.eq("D2 its rain intensity is the day's largest rain scale (45)", fc[1].rainIntensity, 45)
    T.eq("D3 its rain hours are published", fc[1].rainHours, 3)
    T.eq("D4 its covered hours are published", fc[1].coveredHours, 24)
    T.eq("D5 the row's temperature is the day's high, rounded", fc[1].temperature, 24)
    T.eq("D6 the day's high is published whole", fc[1].tempHigh, 24.39)
    T.eq("D7 the day's low is published whole", fc[1].tempLow, 15.37)
    T.eq("D8 a storm day (0.85) is Stormy though the moment read 0.2", fc[2].condKey, "storm")
    T.eq("D9 a dry day is Clear", fc[3].condKey, "clear")
    T.eq("D10 the dry day's intensity is 0", fc[3].rainIntensity, 0)
    T.ok("D11 the day reads were asked", calls.day >= 4)
    T.eq("D13 a high of 18.6 rounds up to 19", fc[2].temperature, 19)
    T.eq("D12 the rain scale of the day is published as a number", fc[2].rainScale, 0.85)
end)

group("T a day without a high", function()
    world(DAYS)
    local fc = forecast()
    T.eq("T1 no high: the one-moment temperature stands in (13)", fc[4].temperature, 13)
    T.eq("T2 no high published", fc[4].tempHigh, nil)
    T.eq("T3 the low is still published", fc[4].tempLow, 8)
    T.eq("T4 a day of 0.04 rain scale is Clear (threshold 0.05 as before)", fc[4].condKey, "clear")
    T.eq("T5 a half-covered day publishes its covered hours", fc[4].coveredHours, 12)
end)

group("H horizon", function()
    world(DAYS)
    local fc = forecast()
    T.eq("H1 the day read is nil for day 5: the forecast stops at 4 rows", #fc, 4)
    world(DAYS, { horizon = 2 })
    fc = forecast()
    T.eq("H2 the horizon of Weather Guard still limits the rows", #fc, 2)
    world({}, {})
    fc = forecast()
    T.eq("H3 no day at all: no rows", #fc, 0)
end)

group("O an older Weather Guard (no day reads)", function()
    local calls = world(DAYS, { old = true })
    local fc = forecast()
    T.eq("O1 reads the sampled moment: day 1 is Clear as before", fc[1].condKey, "clear")
    T.eq("O2 day 2 intensity is the moment's 0.2 (20)", fc[2].rainIntensity, 20)
    T.eq("O3 the temperature is the moment's (9)", fc[1].temperature, 9)
    T.eq("O4 no rain hours", fc[1].rainHours, nil)
    T.eq("O5 no day high published", fc[1].tempHigh, nil)
    T.eq("O6 stops at the first nil moment (day 5), 4 rows", #fc, 4)
    T.eq("O7 the day reads were never asked", calls.day, 0)
end)

group("E errors and bad answers", function()
    world(DAYS, { dayRainThrows = true })
    local fc = forecast()
    T.eq("E1 a day read that throws is the horizon edge, no crash: 0 rows", #fc, 0)
    local bad = { [1] = { moment = 0, dayRain = { rainScale = "x" }, dayTemp = { high = 5, low = 1 } } }
    world(bad)
    fc = forecast()
    T.eq("E2 a rain scale that is not a number is not a fake 0: 0 rows", #fc, 0)
    local d = { [1] = { moment = 0.5, dayRain = { rainScale = 0.3, rainHours = 2, coveredHours = 24 }, dayTemp = { high = 5, low = 1 } } }
    world(d)
    fc = forecast()
    T.eq("E3 an item with the moment read at 0.5 still reads the day (0.3): Rainy", fc[1].condKey, "rain")
    T.eq("E4 rain intensity 30", fc[1].rainIntensity, 30)
    world({ [1] = { dayRain = { rainScale = 0.07, rainHours = 0, coveredHours = 24 }, dayTemp = { high = 5, low = 1 } } })
    fc = forecast()
    T.eq("E7 a day whose rain scale is 0.07 (above 0.05, below 0.1) is Rainy, as the tablet always judged it", fc[1].condKey, "rain")
    local over = { [1] = { dayRain = { rainScale = 1.7, rainHours = 24, coveredHours = 24 }, dayTemp = { high = -3.6, low = -9 } } }
    world(over)
    fc = forecast()
    T.eq("E5 intensity is capped at 100", fc[1].rainIntensity, 100)
    T.eq("E6 a negative high rounds to the nearest whole", fc[1].temperature, -4)
end)
