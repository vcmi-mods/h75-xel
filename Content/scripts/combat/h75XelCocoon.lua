local Base = require("battleEvent/battleEvent")
local X = require("h75-xel:combat/h75XelLib")
local Script = setmetatable({}, {__index = Base})
Script.__index = Script

--- Heroes VII 7.5 Xel: Proliferation (Xel Scorpion, addInfo.kind = "summon") and Unstable (Cocoon, addInfo.kind = "unstable")
---
--- Proliferation: at battle start a cocoon stack is summoned next to the Xel Scorpions (summoned, gone after the battle), count = scorpion count x addInfo.per (default 3.6 = 8 x 0.45).
--- Unstable: a cocoon that has lived addInfo.rounds rounds (default 3) explodes at the start of the next round: adjacent stacks (both sides, except Xel) take val x count earth damage,
---   and then the cocoon disappears. It does not explode if killed early. No deferred on the animation before leaving.

local AGE = "h75CocoonAge"
local COCOON = "h75-xel:h75XelCocoon"

function Script:onBattleStart(server, battle, unit, other, payload)
	if self.kind ~= "summon" then return end
	if not unit:isAlive() or unit:isClone() or unit:copy():isSummoned() then return end
	local creature = LIBRARY:getCreatureByName(COCOON)
	if creature == nil then return end
	local n = math.max(1, math.floor(unit:getCount() * (self.per or 3.6) + 0.5))
	local hex = battle:getAvailableHex(creature, unit:getSide(), unit:getPosition())
	if hex == nil or not hex:isValid() then return end
	local before = {}
	for _, c in ipairs(battle:getUnitsIf(function(o) return o:getCreature():getJsonKey() == COCOON end)) do before[c:unitID()] = true end
	server:addUnit(battle, { count = n, type = creature, side = unit:getSide(), position = hex, summoned = true })
	for _, c in ipairs(battle:getUnitsIf(function(o) return o:isAlive() and o:getCreature():getJsonKey() == COCOON and not before[o:unitID()] end)) do
		X.S.setShow(server, battle, c, "H75_COCOON_H75C", 3, nil, "h75CocoonShow")   -- explosion countdown
	end
	if server:describeChanges() then server:refreshBattleUnits(battle) end
	X.log(server, battle, 13, { X.name(unit) }, { n })
end

function Script:onRoundStart(server, battle, unit, other, payload)
	if self.kind ~= "unstable" or not unit:isAlive() then return end
	if unit:hasBonuses({ type = "H75_BURST_H75C" }) then X.A.setMark(server, battle, unit, "h75CocoonN", unit:getCount(), nil) end
	local age = (X.A.markValue(unit, AGE) or 0) + 1
	X.A.setMark(server, battle, unit, AGE, age, nil)
	if age < (self.rounds or 3) then   -- those summoned at battle start explode at the start of round 4
		X.S.setShow(server, battle, unit, "H75_COCOON_H75C", (self.rounds or 3) - age, nil, "h75CocoonShow")
		-- h75XelTick (priority 0) syncs status icons before this script (100), so the icon number would keep last round's value; sync again after the change
		if server:describeChanges() then X.syncIcon(server, battle, unit) end
		return
	end
	local per, n, dealt = self.val or 5, unit:getCount(), 0
	local describe = server:describeChanges()
	if describe then server:showBattleAnimation(battle, { { unit = unit } }, "h75/fx/h75CocoonBurst", "", 1.0, false) end
	for _, o in ipairs(X.A.adjacentUnits(battle, unit, function(o) return o:isAlive() and not o:isTurret() and not X.isXel(o)
		and o:getCreature():getJsonKey() ~= unit:getCreature():getJsonKey() end)) do
		local v, killed = X.magicHit(server, battle, o, per * n, "earth", nil)
		if (killed or 0) > 0 then X.A.perish(server, battle, o, killed) end
		dealt = dealt + (v or 0)
	end
	X.log(server, battle, 14, { X.name(unit) }, { dealt })
	server:removeUnit(battle, unit)
	if describe then server:refreshBattleUnits(battle) end
end

--- Cocoons grown by Parasitism (expert) carry H75_BURST_H75C and also explode when killed early (same damage, no removeUnit).
function Script:onDeath(server, battle, unit, other, payload)
	if self.kind ~= "unstable" or unit:isAlive() or not unit:hasBonuses({ type = "H75_BURST_H75C" }) then return end
	local okG, ghost = pcall(function() return unit:isGhost() end)
	if okG and ghost then return end
	local per, n, dealt = self.val or 5, math.max(1, X.A.markValue(unit, "h75CocoonN") or 1), 0
	if server:describeChanges() then server:showBattleAnimation(battle, { { unit = unit } }, "h75/fx/h75CocoonBurst", "", 1.0, true) end
	for _, o in ipairs(X.A.adjacentUnits(battle, unit, function(o) return o:isAlive() and not o:isTurret() and not X.isXel(o)
		and o:getCreature():getJsonKey() ~= unit:getCreature():getJsonKey() end)) do
		local v, killed = X.magicHit(server, battle, o, per * n, "earth", nil)
		if (killed or 0) > 0 then X.A.perish(server, battle, o, killed) end
		dealt = dealt + (v or 0)
	end
	X.log(server, battle, 14, { X.name(unit) }, { dealt })
	if server:describeChanges() then server:refreshBattleUnits(battle) end
end

return Script
