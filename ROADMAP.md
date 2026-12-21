# Roadmap: FS25_FarmTablet

> Ecosystem role: **Hub** · Part of the Realistic Farming connected suite
> Status: FILLED from the ecosystem audit/baseline.
> Forward-looking only. Shipped history lives in CHANGELOG.md and the releases.

## How to use this file
- Populate the milestones below from the audit baseline once it lands.
- Each item should be small enough to map to a `TODO.md` entry.
- Keep it honest: near-term is committed, mid-term is intended, long-term is aspirational.

## Current baseline
- Version at baseline: v2.5.3.0 (development); Rotation Planner + Irrigation Suite apps shipped this cycle.
- Audit reference: ecosystem-dev-tracking systems/farm-tablet-* Point 1-3 (2026-06-29)
- Baseline date: 2026-06-29 (updated 2026-07-25)

## Near-term (next release cycle)
- [x] Organic app compost display (OM-201, 2026-08-18): the COMPOST section of the Organic app now shows live compost batch state from SoilFertilizer's CompostManager (`g_currentMission.compostManager:getBatchRows`): batch id, days remaining or READY + output litres, and the organic-safe tag. Read-only; starting/collecting stays on the SF console commands. Replaces the "waiting on compost production API" stub.
- [x] TabletForceRepair works on a dedicated server (2026-08-18): the client previously hit "Money can only be deducted on the server" and could never force-complete a display repair on a dedi. The fee is now charged server-authoritatively through a new FarmTabletForceRepairEvent (client requests, server deducts, broadcast confirm completes the local repair), and the single-player path is unchanged. Remains a temporary command, removed when the repair station ships.
- [~] TEMPORARY `TabletForceRepair` console command: force-completes a display repair for a fixed 3000 fee until the real repair station ships, then it is removed.
- [ ] Focus state fix (Point 1): make goHome / openTablet / unlock pass nil instead of the previous appId (three one-line changes in FarmTabletUI.lua).
- [x] Keep the ecosystem-map current: MarketDynamicsApp and RandomWorldEventsApp are NOT stubs (source files exist; autoDetect registers them when the handles are present).
- [x] 2026-07-26 bug sweep: FT-001 (camera rotation restore), FT-002 (nil guard on g_currentMission), FT-003/FT-004/FT-005 fixed and merged to main.

## Mid-term (this season)
- [ ] Financial Cockpit page (FT-6): read-only financial health page with a self-recorded monthly history module. Brief staged, buildable on the Time Guard handle; opt-in follow-ons per companion (FuelCosts spend, DairyCore income, RWE money attribution, ProStaff/WorkerCosts co-op figure).
- [ ] DataProvider renderer object pool (Point 2): replace the per-refresh allocate/destroy with a pool. Perf, not blocking.
- [~] Polish the companion apps as their mods complete their bedrock migrations. Progress: Irrigation Suite (SCS), Rotation Planner (SF #739), and the Soil field-card redesign landed this cycle.

## Long-term / aspirational
- [ ] Worker Profiles / Pocket Profile app: a portrait grid over the WorkerCosts companion API with a full per-worker profile. Depends on WorkerCosts being built and stable.

## Cross-mod / ecosystem dependencies
- [ ] Reads every companion handle; each app's readiness tracks that mod's own progress.
- [ ] Pocket Profile app (blocks on: FS25_WorkerCosts stable + the sprite/art pipeline decision).

## Deferred / parked
- Pocket Profile: filed post-rollout, evaluate after WorkerCosts is stable.


## 2026-08-31 (Fred): weather dial refusal made visible (issue #140)
- [x] The World Weather chips no longer swallow the WeatherGuard result. A refused or errored change now draws a notice above the dial instead of silently doing nothing (admin-only wording for non-admins, WeatherGuard-refused wording otherwise). In-game verification pending.

## 2026-10-03 (Fred): SF-73 W1c, the Soil app shows Soil Fertilizer's AUTO target (#209)
- [x] FarmTablet's optional depth for SF-73 section 7. When Soil Fertilizer answers (its Experimental Systems on), each owned field's card in the Soil app shows the crop window as a field report, the soil reading where the player stands with its cell size, the field's last confirmed AUTO target pass for its current crop with planned and applied litres, and a pause one of the farm's own machines is in now, in Soil's own words. Beside a confirmed dose the treatment plan reads "TREATMENT PLAN (estimate)". Read only and guarded: a locked or older Soil draws the card as before. 35 keys in all 26 locales, 32 of them Soil's own text and translations. In-game verification pending (TESTING row 408).

## 2026-10-03 (Fred): SF-73, the Soil app shows a field's last no-crop pause
- [x] The Soil app also reads Soil Fertilizer's last-pause read (getLastTargetPauseForField, Soil #1090), feature-detected, so a stubble field after a refused AUTO pass reads "Last pause: no growing crop" with the manual hint, as the PDA card does, instead of "Last pass: none on this crop". The PDA card's rules hold: only while the field reports the crop the pause was noted under, only when newer than the last pass (a tie goes to the pass), the newest over a merged field's farmlands, never a pause naming denied access. A Soil without the read draws as before. Two keys in all 26 locales, Soil's own text. In-game verification pending.

## 2026-10-04 (Fred): the Organic app names its barns, and Market Movers prices animals per head (Wizard, #213 and #217)

- [x] Organic app (#213, merged at 262b62f3): a barn card shows the barn's name, by the same ladder the Dairy app uses (the row's own name, then the placeable's, then the existing barn label with a short id cut by characters), never its 32-character internal id. On a pure client the name resolves only when DairyCore's barn id is the client's own placeable id; otherwise the short id shows, as on the Dairy card.
- [x] Market Movers (#217, merged at 38bd868e): an animal's per-head price is no longer multiplied by 1,000; a row counts as per head when the animal system knows its fill type, and a save without an animal system takes the old path.
- The "(per 1,000 L)" heading still sits above animal rows: rewording it needs three translated strings, a follow-up Wizard names in #217. The in-game checks are TESTING rows 425 and 426. Docs by Fred's catch-up, on Tyson's word of 2026-10-04.

## 2026-10-05 (Fred via Desk): Help pages show their Back control (Wizard, #215)

- [x] Help pages (#215, merged at 33937f2): the Back control is drawn on the fixed header layer, just above the accent divider at the right, so the body clip no longer hides it. Before, it sat under the clip: a culled sliver with no label that still answered clicks. New renderer call `headerButton`, the header-layer twin of `button`; bar `tools/test/help-back-visible-check.mjs`.
- The control sits above the divider rather than beside the "Help" subtitle as first asked, because the renderer has no text measurement (declared in #215). The in-game check is TESTING row 439. Docs by Fred's catch-up, on Tyson's word of 2026-10-05.

## 2026-10-05 (Fred via Desk): the App Store keeps a Seasonal Crop Stress row, and the retired Crop Stress id opens Irrigation Suite (Wizard, #214 and #216)

- [x] App Store (#214, merged at 90ced81): MOD INTEGRATIONS keeps a "Seasonal Crop Stress" row whose OPEN goes to Irrigation Suite, so a player looking for that mod still finds it. This partly reverses the App Store listing removal of #159 under the 2026-09-08 ruling; merged on Tyson's word. Bar `tools/test/appstore-integration-row-check.mjs`.
- [x] Retired id (#216, merged at 7f91b71): `crop_stress` is back in `FT.APP` as a legacy id beside `DIGGING` and `BUCKET`, and `AppRegistry.resolve` sends it to Irrigation Suite, so a saved startup app, favourite or rail tile holding it opens Irrigation Suite instead of nothing. Bar `tools/test/app-resolve-check.mjs`.
- The in-game checks are TESTING rows 441 and 442. Docs by Fred's catch-up, on Tyson's word of 2026-10-05.

## 2026-10-06 (Fred): System Settings shows an enum's chosen value, and a group opens on the first tap (Wizard, #219)

- [x] System Settings (#219, merged at a5199367): an enum setting's live value is painted as the declared option nearest to it, which is the value the player chose, and an enum whose options are all ratios with at least one fraction is painted as the percent it means, so a chosen 0.80 reads 80% and never a long decimal such as 0.800000011920929. A list of plain numbers (0, 1, 2) still shows the number. Module groups start closed and the first tap opens one (the closed start decided by Tyson, 2026-10-05, via Desk); a group you open stays open for the session. Bar `tools/test/settings-enum-value-check.mjs`.
- The in-game check is TESTING row 460. SettingsHub #23 (MAINTENANCE 217) is the hub-side fix for enum values that cross the network as float32. Docs by Fred's catch-up, on Tyson's word of 2026-10-05.

## 2026-10-06 (Fred): the tablet shows the build's own version (MAINTENANCE row 236)

- [x] Version label: the Settings page header and its Version row, the welcome header and the welcome notice now show the version from the mod's own modDesc.xml, which the game already reads at load, instead of a hand-kept copy that had drifted (testers on 2.6.0.11 read "FarmTablet v2.6.0.6"). The old constant stays only as a fallback when the game has no record. Bar `tools/test/version-label-check.mjs` (8 cases through the whole tablet's load), battery `tools/test/mutate_version_label.py`. The in-game check is TESTING row 495.

## 2026-10-13 (Fred (via Desk)): fast wheel scrolling no longer rebuilds the page on every notch (#212)

- [x] Scrolling an app page (Settings most of all) with the mouse wheel used to clear and rebuild the whole page on every notch, twice over, so a fast burst rebuilt it many times before a frame was drawn and the game stuttered (MarkusVII's report and diagnosis). A notch now only moves the page; the frame redraws it once, however many notches came, and a click draws a pending scroll first so the buttons are where the page now is. One redraw clears the layer once. Bar `tools/test/lua/FT-212-scroll_coalesce_spec_test.lua` from the real `_onMouse` and `update`, battery `tools/test/mutate_ft212_scroll.py`, 5 of 5. Design origin none.
- The in-game check is TESTING row 553.

## 2026-10-14 (Fred (via Desk)): keyboard defaults (Wizard, #226)

- [x] The Worker Costs app's two roster hints read the live Open Worker Roster key instead of 'ALT+H', which was never bound. The three strings become %s templates through FT.l10nFormat in all 26 languages, and `src/utils/LiveKeyLabel.lua` is added. No default key changes in this mod. (Wizard's #226, merged at 02810128 on 2026-10-13, one PR of his keyboard-defaults wave.)
- The in-game check is TESTING row 532. Docs by Fred's catch-up (R-51), on Tyson's word of 2026-10-14.

## 2026-10-14 (Fred (via Desk)): the build script packs only the mod (MAINTENANCE row 315)

- [x] `build.py` finds npm on Windows (`shutil.which`). It called npm by its bare name, which Python cannot launch on Windows (npm is `npm.cmd`), so a build without `tools/test/node_modules` stopped with WinError 2 before writing the zip. It also keeps `docs/` out of the zip: its Markdown was already excluded, but `docs/kingmods-description.txt` shipped, and nothing in the mod loads it.
- Build tooling only, no in-game check (TESTING row 577). Found by a fleet sweep that built every mod once from development in a throwaway worktree, on Tyson's word of 2026-10-14.

## 2026-12-12: the Workshop app's REPAIR VEHICLE button repairs through the engine

- [x] The button sends the engine's own `WearableRepairEvent` for the selected vehicle, as the base game's workshop screen does. The server then charges the repair price to the vehicle's farm and sets the damage to 0. Before, the button wrote the paint wear field, a field the engine does not have, and a call the workshop placeable does not have. On a client it sent `VehicleRepairEvent`, which FS25 does not have. The damage the app shows as Wear never changed and no price was charged.
- [x] The price is read from the farm that owns the vehicle, because the server charges that farm. While a sent repair is unanswered (5 s) the button is not drawn, so a second click cannot charge twice. With too little money the button shows the engine's not-enough-money message and sends nothing, as the base game's workshop screen does.
- [x] Unit tests: new `FT-workshop_repair_engine_test.lua` (27 checks; 11 passed, 16 failed on the unchanged source). Mutation battery `mutate_ft_workshop_repair_engine.py`: 21 of 21 killed.
- [~] Not proved: in game (the change is reached only from a click on the tablet screen, which the test harness cannot make), multiplayer.
## 2026-12-11: the Financial Cockpit keeps its monthly history without StateLedger (no issue)

- [x] Without StateLedger the cockpit still recorded every closed month, and each reload started the history again. It now writes `farm_tablet_financial_history.xml` in the savegame folder with the career save and reads it when it binds. With StateLedger the module is registered as before and no file is written. A client neither writes nor reads it.
- [x] `bind()` no longer marks itself done while the savegame folder is unknown; it tries again on the next call. The page no longer says "No StateLedger (live vitals only)" when the own file keeps the history.
- [x] Bar `FT-d13-cockpit_history_own_file_test.lua` and `mutate_ft_cockpit_history_own_file.py` (23 mutants, all killed).
- [~] Not proved: the game itself (the real XMLFile calls), and multiplayer.
## 2026-12-09: the mouse wheel reaches the last line of an app page (#239)

- [x] `setContentHeight` took the travel as the content height less the whole inner box, but the body starts below the app header, so the travel was short by the header's height (about 48 reference pixels) less the page's own bottom pad. Pages that start their body right under the header and pad little (the Soil app, a plain page of rows) stopped short of their last lines. It now takes the depth from where the body starts down to the floor. In the test, one Soil card (N, a UREA line, a UAN32 line, P, "Above target - skip P product this pass.") ended with its last line 0.023 of the screen height below the floor at the default text size, and 0.067 below at the largest (1.5); it is now drawn at the end of the wheel at 1.0, 1.25 and 1.5. Pages that pad a lot (Settings) already reached their end and now end with more blank space; pages with a fixed strip under the header (Personnel, Irrigation Suite) are still short by the strip's height.
- [x] The Soil card's own height is sized with the same bar advance the card draws. It reserved 24 reference pixels a metric bar and drew about 29.7 (more at larger text), so at every text size the card was shorter than its lines (about 46 reference pixels at 1.0), cards overlapped with three on screen, and the page height under-measured it. At the default size every Soil card with data is now about 46 reference pixels taller, and the one-card scroll maximum goes from 0.0222 to 0.1093.
- [x] Tests: `tools/test/lua/FT-239_soil_scroll_end_test.lua` (38 checks, 14 fail on development), battery `tools/test/mutate_ft_239_scroll_end.py` (10 of 10 killed). `tools/test/renderer-parity-check.mjs` allows one named change: the Farm Stats page now scrolls a little into its own bottom pad and draws a scroll bar it does not need (a small cosmetic change, not a fix).
- [~] Not proved: in game (the test is owed), a controller, other screen sizes, multiplayer. Only the Soil app and a plain test page are driven through the wheel; the other pages share the function.
## 2026-12-09: the Soil app's URGENT and WATCH chips use Soil's 0 to 100 scale (#238)

- [x] A field card's chip and left tick read Soil's `getFieldUrgency`, a score from 0 to 100, and compared it with 0.55 and 0.30. Nearly every field with any need drew URGENT and the red tick: only N short (about 12 of 100) read URGENT. The limits are now 55 (URGENT) and 30 (WATCH) on that scale, the same shares. The card order is unchanged.
- [x] Tests: `tools/test/lua/FT-238_soil_urgency_scale_test.lua` (33 checks, 15 fail on development), battery `tools/test/mutate_ft_238_soil_urgency_scale.py` (10 of 10 killed). The Soil stand-in in `tools/test/renderer-literal-flag-check.mjs` gave 0.8 for the urgency; it now gives 80.
- [~] Not proved: in game (the test is owed), multiplayer, a controller. No text changed, so no language is affected.
## 2026-12-09: the Worker Costs "Wages Accrued" total adds the farm's own wages (#237)

- [x] The Worker Costs app shows the wages accrued this month for the farm of the player who holds the tablet. Before, the row added each value of Worker Costs' monthly table as a number. That table holds one table per farm and per worker, so the app raised a Lua error as soon as one wage was accrued.
- [x] Unit tests: 60 passed, 0 failed (new `FT-237-wages_accrued_total_test.lua`, 22 checks; 7 passed, 13 failed on the unchanged source, where the last group stops at the error and 2 checks do not run). Mutation battery `mutate_ft237_wages_accrued_total.py`: 10 of 10 killed.
- [~] Not proved: in game (no run of FS25 for this change), multiplayer. On a client the table is empty, so the row shows 0 there; that was not changed. The Personnel and Financial Cockpit apps read the roster snapshot's `monthAccrued`, which is not per farm; not changed here.

## 2026-12-10: the tablet forecast reads the Weather Guard day reads (Weather Guard #12)

- [x] With a Weather Guard that has the day reads, each forecast row is the whole day: its largest rain scale, its rain hours, its high and low. Before, each row was one sampled moment of the day, so a 3-hour shower at 06:00 showed as a clear day when the sample fell on a dry slot. The temperature on a row is the day's high. A Weather Guard without the day reads gives the rows it gave before.
- [x] Unit tests: 74 passed, 0 failed (new `FT-forecast-day_reads_test.lua`, 36 checks; 18 failed on the unchanged source). Mutation battery `mutate_ft_forecast_day_reads.py`: 15 of 15 killed.
- [~] Not proved: multiplayer; a real forecast of days 1 to 5 (the in-game run forces one); snow and hail days. The screen draws no rain hours or low yet (needs new translated strings, a later change).

## 2026-12-05: the Soil app gives no nitrogen advice while Soil says nitrogen is exempt (Realistic-Farming/FS25_SoilFertilizer#1192, #235)
- [x] While `getFieldInfo().nitrogenExempt` is true (soybean or pea standing, as Soil Fertilizer judges it), the treatment plan has no N row and the N bar shows the soil reading alone, in a neutral colour, against no target. A merged card whose lead farmland is exempt takes its N figures from the first other member that is not exempt. The tablet keeps no crop list and no growth rule. With a Soil that publishes no such field, the card is as before.
- [x] Tests: `tools/test/lua/FT-legume_no_n_advice_test.lua` (75 checks), battery `tools/test/mutate_ft_legume_no_n_advice.py` (26 of 26 killed).
- [x] In game (FS25 1.25.1.0, single player) with the draft Realistic-Farming/FS25_SoilFertilizer#1200: a planter-sown soybean sown and not up, emerged, mid growth, harvest-ready and cut, with wheat, green bean and bare-field controls; and both tablet builds with SoilFertilizer `development`, whose card draws were identical.
- [~] Not proved: pea in game, multiplayer, a merged card in game, a combine harvest, languages other than English.
- Needs Realistic-Farming/FS25_SoilFertilizer#1200 (a draft, for the release after 2.6.1.0).
## 2026-12-09: the legacy weather forecast uses the game's season numbers (#236)

- [x] Without Weather Guard, the forecast's rain chance and temperature now follow the season of the game. Before, each season used the row of the next one (spring the summer row, summer the autumn row, autumn the winter row) and winter used the default row (25 percent rain, mid temperature 15). Now spring gives 30 percent rain and a mid temperature of 12, summer 12 and 24, autumn 28 and 14, winter 35 and 2.
- [x] Unit tests: 52 passed, 0 failed (new `FT-236-forecast_season_keys_test.lua`, 14 checks; 4 passed, 10 failed on the unchanged source). Mutation battery `mutate_ft236_forecast_season_keys.py`: 10 of 10 killed.
- [~] Not proved: in game (no run of FS25 for this change), multiplayer. The season name shown on the lock screen and in the Farm Stats app (`getSeasonName`) counts from 0 as well and is not changed here.
## 2026-12-20: a predicted cash shortage bands red when the outlook is partial (RSF-F130)

- [x] The Financial Cockpit's one-period outlook row, its forecast teaser and the farm health heart now treat a negative supported minimum (a shortfall above 0, or a lowest cash below 0) as the shortage warning, whatever the outlook status. Before, a shortage under a PARTIAL outlook was banded "partial". The Income mod marks its outlook PARTIAL whenever an input is missing and always records at least one, so a shortage never banded red and the heart did not read Critical while the Income mod offered an emergency loan. A nonnegative PARTIAL estimate stays partial, as the brief says.
- [x] Unit tests: new `FT-F130-shortage_band_test.lua` (26 checks, through the registered cockpit drawer; 5 failed on the unchanged source). Mutation battery `mutate_ft_f130_shortage_band.py`: 10 of 10 killed.
- [~] Not proved: in game, multiplayer. The Income mod's emergency-loan view is a stand-in with the shape its own code returns.

## 2026-12-21: the force repair fee is charged to the sender's own farm (#247)

- [x] On a dedicated server the tablet's force repair sends `FarmTabletForceRepairEvent` and the server charges the repair fee (3000). The server now takes the farm from its own record of the sending connection (`FSBaseMission:getFarmId(connection)`) and ignores the farm id in the message, so a client can no longer charge another farm. A sender with no player, the spectator farm (0) or the invalid farm pays nothing and gets no confirmation. The confirmation goes to the sender's connection only, so it no longer completes other players' repairs.
- [x] Unit tests: new `FT-247-force_repair_sender_farm_test.lua` (48 checks, through the real event the way the engine delivers it: written by the client, read by the server with the connection; 30 failed on the unchanged source). Mutation battery `mutate_ft247_force_repair_sender_farm.py`: 12 of 12 killed. Suite: 374 passed, 0 failed across 11 files.
- [~] Not proved: in game, a real multiplayer session. The server cannot see whether a client's tablet is in repair, so a sender can still charge its own farm repeatedly; that harms only its own farm.

## 2026-12-21: the Personnel app offers its roster controls only to a player with the farm's hire right

- [x] Worker Costs now checks the farm's hire right on the server for hire, fire, assign, unassign and the recruit pool refresh. The Personnel app drew PIN, UNPIN, FIRE, HIRE and REROLL for every member, so a member without the right pressed a button the server then refused, and the app still said "Hired" or "Pinned". The app now asks Worker Costs' own question (`mgr:localPlayerMayHire()`): a player without the right is offered none of the five buttons, and a press that still arrives does nothing. The tabs, the sort and filter, the roster and the recruit list are drawn as before.
- [x] A Worker Costs without `localPlayerMayHire`, or a call that raises, shows the buttons: the server decides.
- [x] Unit tests: new `FT-personnel_roster_hire_right_test.lua` (29 checks, through the real Personnel drawer and the real `_onMouse`; 9 failed on the unchanged source). Mutation battery `mutate_ft_personnel_hire_right.py`: 15 of 15 killed.
- [~] Not proved: in game, a real multiplayer session with a member who lacks the right. An open app redraws about every four seconds, so a right granted or taken away while it is open shows at the next redraw.
