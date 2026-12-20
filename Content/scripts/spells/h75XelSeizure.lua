local Base = require("spells/spellEffect")
local X = require("h75-xel:combat/h75XelLib")
local Script = setmetatable({}, {__index = Base})
Script.__index = Script

--- Heroes VII 7.5 Xel: Seizure (active ability of Xel Monstrosity and Xel Abomination, once per battle, counted by xelH7AbUse in the same spell)
--- all 1-hex stacks on the field (both sides, except Xel, arrow towers and war machines) take min-max x caster count earth damage;
--- cripple = true (Abomination): the hit enemy also gets Defense -50% and Speed -50% until the end of its next action (2 engine rounds as a fallback).

function Script:applicableGeneral(mechanics, problem) return true end

local function victims(battle, caster)
	return battle:getUnitsIf(function(u)
		return u:isAlive() and not u:isGhost() and not u:isTurret() and not u:isInvincible()
			and not u:getCreature():isDoubleWide() and not X.isXel(u)
			and not u:hasBonuses({ type = "SIEGE_WEAPON" })
	end)
end

function Script:apply(mechanics, server, target)
	local battle = mechanics:getBattle()
	local caster = mechanics:getUnitCaster()
	if caster == nil or not caster:isAlive() then return end
	local n = caster:getCount()
	local describe = server:describeChanges()
	-- The 7.5 A_Nova: PS_BridgeDestroy on the caster, one battlefield-wide PS_EarthquakeDust at the impact (mNoDuplicateVFX, not repeated per target)
	if describe then server:showBattleAnimation(battle, { { unit = caster } }, "h75/fx/h75Seizure", "", 1.0, true) end
	for _, u in ipairs(victims(battle, caster)) do
		local dmg = server:rngInt(self.min or 7, self.max or 22) * n
		local v, killed = X.magicHit(server, battle, u, dmg, "earth", nil, nil, self.spellKey or "h75XelAbSeizure")
		-- Only a real hit applies the debuff (magicHit already checks level immunity, magic resistance, earth and negative-effect immunity and returns 0 when blocked); resistance is not rolled a second time
		if self.cripple and (v or 0) > 0 and u:isAlive() and battle:isHostile(caster, u) then
			X.A.addTurnBuff(server, battle, u, "h75Seizure", {
				{ type = "PRIMARY_SKILL", subtype = "primarySkill.defence", val = -50, valueType = ENUM.BonusValueType.percentToAll, hidden = true },
				{ type = "STACKS_SPEED", val = -50, valueType = ENUM.BonusValueType.percentToAll, hidden = true },
				{ type = "H75_SEIZURE_H75C", val = 50 },
			})
		end
		if (killed or 0) > 0 then X.A.perish(server, battle, u, killed) end
	end
	X.log(server, battle, 15, { X.name(caster) }, {})
	if describe then server:refreshBattleUnits(battle) end
end

--- Damage estimate while targeting: the hovered stack, by average damage and earth reduction (without magic resistance)
function Script:getHealthChange(mechanics, spellTarget)
	local caster = mechanics:getUnitCaster()
	local u = spellTarget[1] and spellTarget[1].unit
	if caster == nil or u == nil or not u:isAlive() or u:isGhost() or u:isTurret() or u:isInvincible()
		or u:getCreature():isDoubleWide() or X.isXel(u) or u:hasBonuses({ type = "SIEGE_WEAPON" }) then
		return { hpDelta = 0, unitsDelta = 0 }
	end
	local avg = math.floor(((self.min or 7) + (self.max or 22)) / 2 * caster:getCount())
	local v = X.schoolDamage(u, avg, "earth")
	if v <= 0 then return { hpDelta = 0, unitsDelta = 0 } end
	local first, per, n = u:getFirstHPleft(), u:getMaxHealth(), u:getCount()
	local killed = 0
	if v >= first then killed = math.min(n, 1 + math.floor((v - first) / per)) end
	return { hpDelta = -math.min(v, u:getTotalHealth()), unitsDelta = -killed }
end

function Script:describeTargetStep(mechanics, partialTarget, hoveredHex) return nil end

return Script
