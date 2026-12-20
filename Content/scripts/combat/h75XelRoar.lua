local Base = require("battleEvent/battleEvent")
local X = require("h75-xel:combat/h75XelLib")
local Script = setmetatable({}, {__index = Base})
Script.__index = Script

--- Heroes VII 7.5 Xel: Terrifying Roar (Screamer)
--- No retaliation comes from BLOCKS_RETALIATION on the creature. Here: enemies hit by its attack get -val Morale (default 2) for 3 rounds;
--- Undead, constructs and units already hit by the roar are not affected (7.5: no effect on feared units, not refreshed). Shown as H75_ROAR_H75C.

local KEY = "h75Roar"

function Script:onAfterAttack(server, battle, unit, other, payload)
	if payload.isCounter or not unit:isAlive() then return end
	local v, any = self.val or 2, false
	for _, e in ipairs(X.hitTargets(unit, payload)) do
		local t = e.unit
		if t:isAlive() and battle:isHostile(unit, t) and X.living(t) and not t:hasBonuses({ type = "H75_ROAR_H75C" })
			and not t:hasBonuses({ type = "MIND_IMMUNITY" }) and not X.negImmune(t) then
			server:addUnitBonus(battle, t, {
				type = "MORALE", val = -v, hidden = true, stacking = KEY,
				duration = ENUM.BonusDuration.nTurns, turns = 3,
				sourceType = ENUM.BonusSource.other, sourceID = unit:getCreature():getJsonKey()
			}, false)
			X.S.setShow(server, battle, t, "H75_ROAR_H75C", 3, 3, KEY, unit:getCreature():getJsonKey())   -- val = rounds left
			if server:describeChanges() then
				server:showBattleAnimation(battle, { { unit = t } }, "h75/fx/h75Roar", "", 1.0, true)
			end
			X.log(server, battle, 1, { X.name(t) }, { v })
			any = true
		end
	end
	if any and server:describeChanges() then server:refreshBattleUnits(battle) end   -- refresh after deferred animations
end

return Script
