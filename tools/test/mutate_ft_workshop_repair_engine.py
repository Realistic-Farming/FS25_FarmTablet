# Workshop app REPAIR VEHICLE through the engine: targeted mutation battery.
# Rows live in tools/test/lua/FT-workshop_repair_engine_test.lua.
# Each mutation edits src/apps/WorkshopApp.lua in place, runs the suite, and restores the file.
# A mutation is KILLED when the suite fails. Anchors must match exactly once.
# RUN IT ALONE: it edits a production file in place.
#
# Usage: python3 tools/test/mutate_ft_workshop_repair_engine.py [id-prefix ...]
import os, subprocess, sys

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
APP = os.path.join(ROOT, "src/apps/WorkshopApp.lua")

MUTATIONS = [
 ("M01-event-never-sent", "g_client:getServerConnection():sendEvent(WearableRepairEvent.new(sel, true))", "local _unused = WearableRepairEvent.new(sel, true)", "the click sends nothing"),
 ("M02-wrong-vehicle", "WearableRepairEvent.new(sel, true)", "WearableRepairEvent.new(workshops[1], true)", "the event names the workshop, not the vehicle"),
 ("M03-not-at-selling-point", "WearableRepairEvent.new(sel, true)", "WearableRepairEvent.new(sel, false)", "the flag the workshop screen sends is dropped"),
 ("M04-no-money-check", "canPay = ownerFarm.money >= sel:getRepairPrice()", "canPay = true; local _ = ownerFarm", "repair with too little money"),
 ("M05-money-off-by-one", "ownerFarm.money >= sel:getRepairPrice()", "ownerFarm.money > sel:getRepairPrice()", "exactly the price is refused"),
 ("M06-money-inverted", "ownerFarm.money >= sel:getRepairPrice()", "ownerFarm.money <= sel:getRepairPrice()", "the check reversed"),
 ("M07-no-dialog", "InfoDialog.show(g_i18n:getText(\"shop_messageNotEnoughMoneyToBuy\"))", "local _ = 0", "a refused repair is silent"),
 ("M08-refresh-after-refusal", "                        elseif InfoDialog ~= nil and g_i18n ~= nil then\n", "                        else repaired = true\n                            if InfoDialog ~= nil and g_i18n ~= nil then end\n                        end\n                        if false then\n", "a refused repair still refreshes (and the dialog is lost)"),
 ("M09-no-refresh", "                        self.system.data:invalidate()\n", "", "the page keeps the old wear"),
 ("M10-no-redraw", "                        self:switchApp(FT.APP.WORKSHOP)\n                    end\n                end\n            }, true)", "                    end\n                end\n            }, true)", "the page is not redrawn"),
 ("M11-no-connection-guard", "and g_client ~= nil and g_client:getServerConnection() ~= nil then", "then", "no client connection raises"),
 ("M12-no-class-guard", "sel.getRepairPrice ~= nil and WearableRepairEvent ~= nil\n", "sel.getRepairPrice ~= nil\n", "a missing event class raises"),
 ("M13-no-vehicle-guard", "if sel.repairVehicle ~= nil and sel.getRepairPrice", "if true and sel.getRepairPrice", "a vehicle without the repair function is sent"),
 ("M14-old-wear-write-back", "                    local repaired = false\n                    local pend", "                    local repaired = false\n                    if sel.spec_wearable then sel.spec_wearable.totalAmount = 0 end\n                    local pend", "the old direct write returns"),
 ("M16-player-farm-money", "g_farmManager:getFarmById(sel:getOwnerFarmId())", "g_farmManager:getFarmById(1)", "the player's farm money decides, not the owner's"),
 ("M17-no-pending-record", "                            self.system.workshopRepairPending[sel] = now + 5000\n", "", "a second click can charge again"),
 ("M18-pending-guard-removed", "if pend ~= nil and pend[sel] ~= nil and pend[sel] > now then return end", "", "the click is not guarded while the answer is out"),
 ("M19-pending-forever", "self.system.workshopRepairPending[sel] = now + 5000", "self.system.workshopRepairPending[sel] = math.huge", "a refused repair hides the button for good"),
 ("M20-button-drawn-while-pending", "if #workshops > 0 and wearPct > 2 and not repairPending then", "if #workshops > 0 and wearPct > 2 then", "the button stays while the answer is out"),
 ("M21-missing-price-can-pay", "if sel.repairVehicle ~= nil and sel.getRepairPrice ~= nil and WearableRepairEvent", "if sel.repairVehicle ~= nil and WearableRepairEvent", "a vehicle without a price is sent"),
 ("M15-threshold", "wearPct > 2 and not repairPending then", "wearPct > 0 and not repairPending then", "the button shows at 1 percent"),
]

def run():
    r = subprocess.run(["node", os.path.join(ROOT, "tools/test/run-tests.mjs")], cwd=ROOT, capture_output=True, text=True)
    return r.returncode

def main():
    pre = sys.argv[1:]
    orig = open(APP, encoding="utf-8", newline="").read()
    if run() != 0:
        print("BASELINE FAILS: the suite is not green before mutating"); sys.exit(2)
    bad = 0; n = 0
    try:
        for mid, old, new, why in MUTATIONS:
            if pre and not any(mid.startswith(x) for x in pre): continue
            n += 1
            if orig.count(old) != 1:
                print(f"{mid}: ANCHOR APPLIES {orig.count(old)} TIMES"); bad += 1; continue
            open(APP, "w", encoding="utf-8", newline="").write(orig.replace(old, new))
            rc = run()
            if rc == 0:
                print(f"{mid}: SURVIVED ({why})"); bad += 1
            else:
                print(f"{mid}: killed ({why})")
    finally:
        open(APP, "w", encoding="utf-8", newline="").write(orig)
    print(f"{n - bad}/{n} killed")
    sys.exit(1 if bad else 0)

main()
