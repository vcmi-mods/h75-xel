local Base = require("battleEvent/battleEvent")
local X = require("h75-xel:combat/h75XelLib")
local Script = setmetatable({}, {__index = Base})
Script.__index = Script

--- Heroes VII 7.5 Xel "secret abilities": Chemical Boost (Scavenger, Iron Chewer), Toxic Shot (Toxic Gargoyle, Contaminated Gargoyle)
---
--- At battle start, when the own hero's addInfo.stat (knowledge / attack) >= addInfo.need (default 10, 20 points in H7):
---   +addInfo.hp health; with addInfo.dmg > 0 also +dmg% damage (Chemical Boost);
---   addInfo.shoot = true (Toxic Shot): at the end of its own turn shoots one prey on the field again for 50% damage, without using ammo.
--- Hero stat = stack primary stat minus the creature's own (val holds the creature's own Attack, used for attack). Shown as H75_SECRET_H75C.

local KEY, WAIT = "h75Secret", "h75SecretWait"

local function active(unit)
	return unit:hasBonuses({ type = "H75_SECRET_H75C" })
end

function Script:onBattleStart(server, battle, unit, other, payload)
	if not unit:isAlive() then return end
	local stat = self.stat or "knowledge"
	if X.heroStat(unit, stat, stat == "attack" and (self.val or 0) or 0) < (self.need or 10) then return end
	local src = unit:getCreature():getJsonKey()
	local function add(d)
		d.stacking = KEY; d.duration = ENUM.BonusDuration.oneBattle
		d.sourceType = ENUM.BonusSource.other; d.sourceID = src
		server:addUnitBonus(battle, unit, d, false)
	end
	if (self.hp or 0) > 0 then add({ type = "STACK_HEALTH", val = self.hp, hidden = true }) end
	if (self.dmg or 0) > 0 then add({ type = "GENERAL_DAMAGE_PREMY", val = self.dmg, hidden = true }) end
	add({ type = "H75_SECRET_H75C", val = self.hp or 0 })
	X.log(server, battle, 24, { X.name(unit) }, {})
	server:refreshBattleUnits(battle)
end

function Script:onWait(server, battle, unit, other, payload)
	X.A.setMark(server, battle, unit, WAIT, 1, 1)
end

function Script:onActionFinished(server, battle, unit, other, payload)
	if not self.shoot or not X.A.ownTurnEnded(server, battle, unit, other, WAIT) then return end
	if not unit:isAlive() or not active(unit) or not X.A.canShoot(unit) then return end
	local best, bestHp = nil, 0
	for _, t in ipairs(battle:getUnitsIf(function(o) return X.isPrey(o) and battle:isHostile(unit, o) end)) do
		if X.S.canHit(battle, unit, t) and t:getAvailableHealth() > bestHp then best, bestHp = t, t:getAvailableHealth() end
	end
	if best == nil then return end
	local dmg = X.A.attackDamage(server, unit, best, 50, true)
	if dmg <= 0 then return end
	local _, killed = X.A.hit(server, battle, best, dmg, server:describeChanges() and "h75/fx/h75ToxicShot" or nil)
	X.log(server, battle, 4, { X.name(unit), X.name(best) }, { dmg })
	if (killed or 0) > 0 then X.A.perish(server, battle, best, killed) end
	server:refreshBattleUnits(battle)
end

return Script
