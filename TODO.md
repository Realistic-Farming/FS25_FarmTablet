# TODO: FS25_FarmTablet

> Ecosystem role: **Hub** · Part of the Realistic Farming connected suite
> Status: FILLED from the ecosystem audit/baseline, kept current.
> Convention: `[ ]` open · `[~]` in progress · `[x]` done · `[!]` blocked. Newest at the top of each section.

## Bugs
- [x] 2026-10-14: **The build stopped at npm on Windows (MAINTENANCE row 315).** `build.py` now resolves npm with `shutil.which`. From a fresh worktree, development's build stops at npm with WinError 2 and writes no zip; this branch's build runs npm install and writes the zip. Against development built with `tools/test/node_modules` linked in, so it gets past npm: 148 entries, one of them `docs/kingmods-description.txt`; this branch's has 147, with exactly that file removed, every other entry byte-identical (CRC), nothing added. Build tooling only (TESTING row 577).
- [x] 2026-10-13: **Fast wheel scrolling stuttered (#212).** Each notch rebuilt the whole app page, clearing the layer twice; now the frame redraws once per burst (`FarmTabletUI:_flushContentScroll`), a click draws a pending scroll first, and one redraw clears once. Bar `FT-212-scroll_coalesce_spec_test.lua`, battery `mutate_ft212_scroll.py`. In game: TESTING row 553.
- [x] 2026-10-06: **The tablet shows a stale version (MAINTENANCE row 236).** FT.VERSION was a hand-kept copy of modDesc.xml's `<version>` and drifted (2.6.0.6 shown on 2.6.0.11). `src/core/Constants.lua` now takes the version the engine read from modDesc into its mod manager (`g_modManager:getModByName(FarmTabletModName).version`), and keeps the constant as the fallback. Bar `tools/test/version-label-check.mjs`, battery `tools/test/mutate_version_label.py`. In-game check pending (TESTING row 495).

- [x] 2026-08-31: **Weather dial refusal now visible (issue #140).** The World Weather chips called `WeatherGuard:requestWeatherMode` inside a bare `pcall` and discarded the result, so on a dedicated server a refused or errored change looked like "nothing happened" with no message. The chip handler now captures the return, clears any stale notice on success, and on failure draws a notice line above the dial: admin-only wording when the player is not a host or master user, WeatherGuard-refused wording otherwise. In-game verification pending.

- [x] 2026-07-30: `src/apps/ProStaffApp.lua:111` failed to COMPILE - `...` referenced from inside an anonymous function ("cannot use '...' outside of a vararg function"). Lua 5.1 does not let a nested closure see the enclosing function's vararg. The whole file was rejected, so the ProStaff app was dead in every session. `safeGet` now passes the varargs straight to `pcall` (no inner closure) and guards a missing method.
- [ ] **ROOT CAUSE, still open: `build.py` has NO Lua 5.1 syntax gate**, which is the only reason the above reached the game. SoilFertilizer catches this class of error before it can ship (its pre-commit hook runs `luaparse` pinned to 5.1 over every source file, plus a lint pass). Port that gate here: either a `tools/test/` harness of our own, or a syntax step in `build.py` that fails the build. A compile error in one app file takes the file down silently, so this is worth more than any individual fix.

## From the ecosystem audit (Arissani)
- [ ] Focus state (Point 1): goHome / openTablet / unlock should pass nil, not the previous appId. Three one-line fixes in FarmTabletUI.lua.
- [x] Confirmed: MarketDynamicsApp and RandomWorldEventsApp are real apps, not stubs (autoDetect registers them when handles present).

## Bugs
- [x] FT-006 TabletForceRepair on a dedicated server (2026-08-18): the client hit "Money can only be deducted on the server" and could not force-complete a display repair on a dedi. New `FarmTabletForceRepairEvent` (src/events/): the client sends the request, the server charges the 3000 fee via `farm:changeBalance` + `addMoneyChange`, then broadcasts a confirm that completes the requesting client's local repair (`_completeLocalForceRepair`). The single-player path in `forceCompleteRepair` is unchanged. Lua 5.1 syntax clean; built and uploaded to the RF Dev server (SHA256 byte-verified).
- [ ] Focus state passes previous appId instead of nil on goHome/openTablet/unlock (Point 1).
- [x] FT-001 `_exitEditMode()` restores camera rotation (fixed, merged to main).
- [x] FT-002 Nil guard on `g_currentMission` in `SettingsManager:getSettings()` (fixed, merged to main).
- [x] FT-003 / FT-004 / FT-005: additional FarmTablet bugs fixed in 2026-07-26 bug sweep, merged to main.

## Features / enhancements
- [x] The Worker Costs app's roster hints name the live Open Worker Roster key, not 'ALT+H' (Wizard, #226, 2026-10-13). In-game check pending (TESTING row 532).
- [x] System Settings shows an enum's chosen value (a ratio as its percent) and opens a group on the first tap; groups start closed (Wizard, #219, 2026-10-05). In-game check pending (TESTING row 460).
- [x] The retired Crop Stress app id opens Irrigation Suite instead of nothing (Wizard, #216, 2026-10-05). In-game check pending (TESTING row 442).
- [x] The App Store keeps a Seasonal Crop Stress row that opens Irrigation Suite (Wizard, #214, 2026-10-05). In-game check pending (TESTING row 441).
- [x] Help pages draw their Back control on the header layer, so the body clip no longer hides it (Wizard, #215, 2026-10-05). In-game check pending (TESTING row 439).
- [x] Market Movers no longer scales an animal's per-head price by 1,000 (Wizard, #217, 2026-10-04); the heading over animal rows stays loose until its strings are translated. In-game check pending (TESTING row 426).
- [x] The Organic app names each barn instead of printing its internal id (Wizard, #213, 2026-10-04). In-game check pending (TESTING row 425).
- [x] SF-73, the Soil app's last pause (2026-10-03): a stubble field after a refused AUTO pass reads "Last pause: no growing crop", as the PDA does, from Soil's guarded getLastTargetPauseForField under the PDA card's rules. Bar: `tools/test/soil-target-block-check.mjs` rows Q1 to Q13; battery `tools/test/mutate_w1c_soil_target.py` M21 to M28.
- [x] SF-73 W1c, the Soil app's AUTO target block (#209, 2026-10-03): the crop window as a field report, the local soil reading with its cell size, the field's last confirmed AUTO pass with its litres, and a current pause of one of the farm's own machines, all from Soil's guarded reads; the plan beside a confirmed dose reads as an estimate. Bar: `tools/test/soil-target-block-check.mjs` (entry-point row E, the real tablet load). In-game check: TESTING row 408.
- [x] Organic app compost display (OM-201, 2026-08-18): the COMPOST stub in `OrganicApp` now renders live batch rows from SF's `CompostManager` (`getBatchRows`), with READY/remaining days, output litres and the organic-safe tag. Requires the SF cross-mod handle (`mission.compostManager`, PR alongside). Read-only display.
- [~] TabletForceRepair console command (TEMPORARY): force-completes a display repair for a fixed 3000 fee so the player can use the tablet again. To be removed and replaced by the real repair station when it ships.
- [x] Irrigation Suite app (FT #100): a read-only SCS operating picture (coverage overlay + system status), built to Wizard's UI brief and merged; real frame-cache for the coverage overlay (03a6198).
- [x] Rotation Planner app (FT #99): reads SoilFertilizer's #739 rotation data surface (lastCrop3 + bonus countdown), prefers the SF-blessed candidate pool.
- [x] Soil tablet field-card redesign (FT #101): the Soil app field cards reworked per Tyson's approval.
- [x] App text scales with the tablet + a font-size setting (#96); Weather app help copy dejargoned (#91).
- [x] App icons for irrigation_suite / rotation_planner / system_settings (gen_icons emblems + baked DDS).
- [x] FieldSentry admin gate is now fail-closed, not fail-open (security).
- [ ] Financial Cockpit page (FT-6): read-only financial HEALTH heart + instruments + self-recorded monthly history via its own StateLedger module. Brief staged; buildable on the Time Guard handle. Not started.
- [ ] DataProvider renderer object pool (Point 2, not blocking).
- [ ] Pocket Profile / Worker Profiles app (deferred; depends on WorkerCosts).

## Cross-mod integration
- [ ] Reads all companion handles: soilFertilityManager + fieldSentry, cropStressManager, incomeManager, taxManager, workerCostsManager, npcFavorSystem, MarketDynamics, randomWorldEvents (+ external UsedPlus, RoleplayPhone, Akita).
- [x] Publishes `g_currentMission.farmTablet` (focus) and `g_currentMission.ftInvoiceManager` (invoices, read by RoleplayPhone).

## Docs / localization
- [ ] Keep all 26 languages in step for any new app label or string.
- [ ] Update README/version on each release.

## Blocked / waiting on
- [!] Pocket Profile app (waits on: FS25_WorkerCosts built + stable, and the sprite art pipeline decision).

## 2026-12-12: the Workshop app's REPAIR VEHICLE button repairs through the engine

- [x] `src/apps/WorkshopApp.lua` (REPAIR VEHICLE click): checks the vehicle's owner farm's money against `getRepairPrice()`, sends `WearableRepairEvent.new(vehicle, true)` to the server connection and hides the button for 5 s while the answer is out. The old direct writes and the `VehicleRepairEvent` branch are gone.
- [x] Tests: `tools/test/lua/FT-workshop_repair_engine_test.lua` (27 checks, through the registered drawer and its onClick), `tools/test/mutate_ft_workshop_repair_engine.py` (21 mutants, all killed).
- [~] In game and multiplayer not tested.
- [ ] The help text of the REPAIR BUTTON says "instantly restore"; it does not say the repair now costs the engine's price. Not changed here (the help strings are in the translation files).
- [ ] `FarmAdminApp.lua` REPAIR ALL still calls `setDamageAmount(0, true)` on each vehicle directly, with no event and no price. Whether it is meant to be a free admin action is a design question; not changed here.
## Financial Cockpit history without StateLedger (2026-12-11)
- [x] Own file `farm_tablet_financial_history.xml` (bar and 23 mutants).
- [~] In game (owed): record a month, save, reload with StateLedger absent, and check the rows return.
- [ ] Not part of this change: `FieldJobsApp` loads at source time when the mission may be nil, and `provider.xml` is global, not per save.
## 2026-12-09: the mouse wheel reaches the last line of an app page (#239)

- [x] `src/apps/SoilNutrientApp.lua`: the card height uses `_metricBarAdvance()`, the same value the bars advance by. `src/FarmTabletUI.lua`: `drawAppHeader` records `FT.LAYOUT.bodyStartY`, `_drawContent` clears it, `setContentHeight` measures the visible body from it down to the floor.
- [~] Owed: the in-game check (one Soil card, wheel to the end, last plan line visible; several cards; one other long page), multiplayer.
- [ ] Old workaround pads become blank space at the end of the page now that the travel is measured from the body: Settings (`SettingsApp.lua` +900), Updates (+120), `MarketDynamicsApp.lua`, Farm Stats (+28). They can be cut back in their own change.
- [ ] The scroll bar's thumb size still divides by the whole inner box, not the body below the header.
- [ ] Pages that draw a fixed strip under the header and measure their height from below it (Personnel and Irrigation Suite draw tab buttons; App Store, Settings and Updates start below a sub-header, not checked in detail) get part of the travel and stay short by the strip's height. They could pass their own start to `setContentHeight`. Not proved on a real page.
## 2026-12-09: the Soil app's URGENT and WATCH chips use Soil's 0 to 100 scale (#238)

- [x] `src/apps/SoilNutrientApp.lua`: `_urgencyColor` and `_urgencyLabel` compare with `URGENCY_URGENT = 55` and `URGENCY_WATCH = 30`, not 0.55 and 0.30. No new string, no new key.
- [~] Owed: the in-game check (a field with a small need shows OK; one with a large need shows URGENT), multiplayer.
## 2026-12-09: the Worker Costs "Wages Accrued" total adds the farm's own wages (#237)

- [x] `src/apps/IncomeApp.lua` (Worker Costs drawer): the total reads `workerSystem.monthlyCosts[farmId]`, where `farmId` is `getPlayerFarmIdStrict()`, and adds the positive `amount` of each worker row. Worker Costs has no public getter for one farm's accrual (`_accrualByFarm` is private), so the app reads the table it documents.
- [x] Tests: `tools/test/lua/FT-237-wages_accrued_total_test.lua` (22 checks, through the real drawer), `tools/test/mutate_ft237_wages_accrued_total.py` (10 mutants, all killed). Suite 60 passed, 0 failed.
- [~] In game and multiplayer not tested.
- [ ] `PersonnelApp.lua` and `FinancialCockpitApp.lua` show the roster snapshot's `monthAccrued`, which counts every farm. Not changed here.

## 2026-12-10: the tablet forecast reads the Weather Guard day reads (Weather Guard #12)

- [x] `src/utils/DataProvider.lua` (`getWeather`, Weather Guard branch): rows come from `getForecastDayRain` and `getForecastDayTemperature` when Weather Guard publishes them; the row also carries `rainHours`, `coveredHours`, `tempHigh`, `tempLow`. Without them the code reads `getForecastRain` and `getForecastTemperature` as before.
- [x] Tests: `tools/test/lua/FT-forecast-day_reads_test.lua` (36 checks, through the real `getWeather`), `tools/test/mutate_ft_forecast_day_reads.py` (15 mutants, all killed). Suite 74 passed, 0 failed.
- [~] In game: 14 of 14 on a forced forecast with the Weather Guard PR build; multiplayer not tested.
- [ ] `WeatherApp.lua` does not draw rain hours or the low yet (needs new strings in every language).

## 2026-12-05: the Soil app gives no nitrogen advice while Soil says nitrogen is exempt (Realistic-Farming/FS25_SoilFertilizer#1192, #235)
- [x] `src/apps/SoilNutrientApp.lua`: `_nitrogenSource`, no N plan row and a neutral untargeted N bar while exempt; new key `ft_soil_ppm` in all 26 files.
- [~] Owed: pea in game, multiplayer (a client computes the flag from its own density maps), a merged card in game.
- [ ] Merged cards: one member farmland stands for N and the card does not name it; its total covers that farmland only; the FERT chip, urgency and "Field report" line stay the lead's.
- [ ] With Soil Fertilizer's AUTO part of Realistic-Farming/FS25_SoilFertilizer#1192: word its new pause reason in `TGT_REASON`; until then the card drops a reason it does not know.
- [ ] The help page still says the bars show current / expected; the exempt N bar shows the reading alone (needs translations).
- [ ] Separate, found while testing: the URGENT and WATCH limits (0.55, 0.30) are applied to Soil's 0 to 100 urgency.
- [ ] Separate, found while testing: with one field card in the Soil app, the mouse wheel stops above the last lines of the treatment plan.
## 2026-12-09: the legacy weather forecast uses the game's season numbers (#236)

- [x] `src/utils/DataProvider.lua` (`getWeather`, the projection used without Weather Guard): `SEASONAL_RAIN` and the seasonal mid temperature are keyed by `Season.SPRING` to `Season.WINTER` (1 to 4), not 0 to 3. A missing season keeps the spring row, as the old fallback 0 did.
- [x] Tests: `tools/test/lua/FT-236-forecast_season_keys_test.lua` (14 checks, through the real `getWeather`), `tools/test/mutate_ft236_forecast_season_keys.py` (10 mutants, all killed). Suite 52 passed, 0 failed.
- [~] In game and multiplayer not tested.
- [ ] `FT_DataProvider:getSeasonName` still reads `SEASON_NAMES[seasonIdx + 1]`, so the game's season 1 (spring) shows as "Summer" on the lock screen and in Farm Stats. Same fault, other lines, not changed here.
## 2026-12-20: a predicted cash shortage bands red when the outlook is partial (RSF-F130)

- [x] `src/apps/FinancialCockpitApp.lua` (`_outlookPresentation`): a shortfall above 0 and a negative minimum band "red" whatever the outlook status (OK or PARTIAL). A nonnegative PARTIAL estimate still bands "partial". The two branches that cannot print the amount are unchanged (`_moneyKnown` returns text for any finite number, so they are not reached).
- [x] Tests: `tools/test/lua/FT-F130-shortage_band_test.lua` (26 checks), `tools/test/mutate_ft_f130_shortage_band.py` (10 mutants, all killed). Suite 352 passed, 0 failed.
- [~] In game and multiplayer not tested.

## 2026-12-21: the force repair fee is charged to the sender's own farm (#247)

- [x] `src/events/FarmTabletForceRepairEvent.lua`: the server charges the farm of the sending connection, not the farm in the message, and sends the confirmation to that connection only. Bar `tools/test/lua/FT-247-force_repair_sender_farm_test.lua`, battery `tools/test/mutate_ft247_force_repair_sender_farm.py` (12 of 12 killed).
- [~] In game and multiplayer not tested.
- [ ] The server cannot see a client's tablet state, so repeated requests from one farm each charge that farm. A server-side limit would need the repair state on the server; not done here.

## 2026-12-21: the Personnel app offers its roster controls only to a player with the farm's hire right

- [x] `src/apps/PersonnelApp.lua`: `mayHire()` asks `mgr:localPlayerMayHire()`; PIN, UNPIN, FIRE, HIRE and REROLL are not drawn without the right and their handlers do nothing.
- [x] Bar `tools/test/lua/FT-personnel_roster_hire_right_test.lua` (29 checks), battery `tools/test/mutate_ft_personnel_hire_right.py` (15 mutants, all killed).
- [~] In game and multiplayer not tested.
