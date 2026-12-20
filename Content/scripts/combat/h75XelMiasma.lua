local Base = require("battleEvent/battleEvent")
local X = require("h75-xel:combat/h75XelLib")
local Script = setmetatable({}, {__index = Base})
Script.__index = Script

--- Heroes VII 7.5 Xel: Ancient Miasma (Mine Soldier, Mine Sentinel) and Devouring Miasma (Mine Sentinel)
---
--- Ancient Miasma: when its own attack is a lucky strike (battle events do not say whether it was lucky, so roll again with h7StatusLib.crit),
---   adjacent non-Xel enemies take val x count damage of a random school (fire, water, air, earth) each, and the own hero saves addInfo.mana mana (reduced cost next round).
--- Devouring Miasma (addInfo.devour = true): when this stack acts again this round thanks to good morale (second end of action),
---   the same damage, and heals adjacent Xel allies val x count health (no resurrection).

local MORALE_KEY = "h75MiasmaActs"

local function burst(server, battle, unit, per, healFriends)
	local n = unit:getCount()
	local adj = X.A.adjacentUnits(battle, unit, function(o) return o:isAlive() end)
	local hit = false
	for _, o in ipairs(adj) do
		if battle:isHostile(unit, o) and not X.isXel(o) and X.S.canHit(battle, unit, o) then
			local _, killed = X.magicHit(server, battle, o, per * n, X.randomSchool(server), "h75/fx/h75Miasma"); hit = true
			if (killed or 0) > 0 then X.A.perish(server, battle, o, killed) end
		elseif healFriends and not battle:isHostile(unit, o) and X.isXel(o) then
			server:healUnit(battle, o, per * n, ENUM.HealLevel.heal, ENUM.HealPower.permanent)
		end
	end
	return hit
end

function Script:onAfterAttack(server, battle, unit, other, payload)
	if payload.isCounter or self.devour or not unit:isAlive() then return end
	if not X.S.crit(server, battle, unit) then return end
	if burst(server, battle, unit, self.val or 1, false) then
		X.manaCredit(server, battle, unit, self.mana or 5)
		X.log(server, battle, 2, { X.name(unit) }, {})
		server:refreshBattleUnits(battle)
	end
end

function Script:onRoundStart(server, battle, unit, other, payload)
	if not self.devour then X.manaRoundStart(server, battle, unit) end
	X.A.clearMark(server, battle, unit, MORALE_KEY)
end

--- Waiting is not an action (onActionFinished also fires when a wait ends; cancel it out first)
function Script:onWait(server, battle, unit, other, payload)
	if not self.devour then return end
	X.A.setMark(server, battle, unit, MORALE_KEY, (X.A.markValue(unit, MORALE_KEY) or 0) - 1, 1)
end

--- Good morale: second complete end of action in the same round
function Script:onActionFinished(server, battle, unit, other, payload)
	if not self.devour or other == nil or other:unitID() ~= unit:unitID() or not unit:isAlive() then return end
	local acts = (X.A.markValue(unit, MORALE_KEY) or 0) + 1
	X.A.setMark(server, battle, unit, MORALE_KEY, acts, 1)
	if acts ~= 2 then return end
	burst(server, battle, unit, self.val or 1, true)
	X.log(server, battle, 3, { X.name(unit) }, {})
	server:refreshBattleUnits(battle)
end

return Script
