local Base = require("battleEvent/battleEvent")
local X = require("h75-xel:combat/h75XelLib")
local Script = setmetatable({}, {__index = Base})
Script.__index = Script

--- Heroes VII 7.5 Xel: bonuses of elites and champions against "prey". addInfo.kind:
---   accuracy  Tracker Accuracy (Aethermancer, Aether Archon): no range penalty when shooting prey
---   attack    Tracker Mark: Attack (Xel Monstrosity): +val Attack against prey
---   punish    Punish (Mutant Beetle, Alpha Beetle): on hitting prey, addInfo.chance% (default 30) extra min-max x count physical damage
---   morale    Inspiring Strike (Giant Scorpion, Xel Scorpion): after hitting prey, own Morale +val until the end of the next round

local KEY = "h75Hunt"

local function clear(server, battle, unit)
	X.A.removeByStacking(server, battle, unit, "NO_DISTANCE_PENALTY", KEY)
	X.A.removeByStacking(server, battle, unit, "PRIMARY_SKILL", KEY)
end

function Script:onBeforeAttack(server, battle, unit, other, payload)
	clear(server, battle, unit)
	if other == nil or not X.isPrey(other) or not battle:isHostile(unit, other) then return end
	local d = nil
	if self.kind == "accuracy" and payload.ranged then
		d = { type = "NO_DISTANCE_PENALTY", val = 0 }
	elseif self.kind == "attack" then
		d = { type = "PRIMARY_SKILL", subtype = "primarySkill.attack", val = self.val or 4 }
	end
	if d == nil then return end
	d.hidden = true; d.stacking = KEY
	d.duration = ENUM.BonusDuration.nTurns + ENUM.BonusDuration.untilAttack; d.turns = 1
	d.sourceType = ENUM.BonusSource.other; d.sourceID = unit:getCreature():getJsonKey()
	server:addUnitBonus(battle, unit, d, false)
end

function Script:onAfterAttack(server, battle, unit, other, payload)
	clear(server, battle, unit)
	if not unit:isAlive() then return end
	for _, e in ipairs(X.hitTargets(unit, payload)) do
		local t = e.unit
		if X.isPrey(t) and battle:isHostile(unit, t) then
			if self.kind == "punish" and t:isAlive() and X.roll(server, battle, unit, self.chance or 30) then
				local dmg = server:rngInt(self.min or 9, self.max or 14) * unit:getCount()
				local _, killed = X.A.hit(server, battle, t, dmg, server:describeChanges() and "h75/fx/h75Punish" or nil)
				X.log(server, battle, 5, { X.name(unit), X.name(t) }, { dmg })
				if (killed or 0) > 0 then X.A.perish(server, battle, t, killed) end
				server:refreshBattleUnits(battle)
			elseif self.kind == "morale" and not payload.isCounter then
				X.S.setShow(server, battle, unit, "MORALE", self.val or 1, 2, KEY .. "Morale")
				X.log(server, battle, 25, { X.name(unit) }, { self.val or 1 })
			end
		end
	end
end

return Script
