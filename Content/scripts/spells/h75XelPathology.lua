local Base = require("spells/spellEffect")
local X = require("h75-xel:combat/h75XelLib")
local Script = setmetatable({}, {__index = Base})
Script.__index = Script

--- Heroes VII 7.5 Xel: the effect part of the faction spell Pathology (the damage-over-time trigger is added by core:timed in the same spell).
--- The target enemy becomes prey (as long as the spell) and records damage per round = caster Power x perPower + base (shown bonus H75_PLAGUE_H75C);
--- with spread = true (expert) also marks h75PlagueSpread; on death h75XelExtra.lua (kind = plague) passes it to one adjacent enemy.
--- When applied by contagion (target has the h75PlagueCarry mark) it keeps the original damage, does not spread further and lasts 2 rounds.

function Script:applicableGeneral(mechanics, problem) return true end

--- When inheriting spellEffect the engine only passes hexes (dest.unit is nil); replace the hex with the stack on it (otherwise the whole effect did nothing when cast by a hero)
function Script:transformTarget(mechanics, aimPoint, spellTarget)
	local battle, out = mechanics:getBattle(), {}
	for _, d in ipairs(spellTarget) do
		if d.unit ~= nil then out[#out + 1] = d
		elseif d.hex ~= nil and d.hex:isValid() then
			local u = battle:getUnitByPos(d.hex, true)
			if u ~= nil then out[#out + 1] = { unit = u, hex = d.hex } end
		end
	end
	return out
end

function Script:apply(mechanics, server, target)
	local battle = mechanics:getBattle()
	local dest = target[1]
	local unit = dest and dest.unit
	if unit == nil or not unit:isAlive() then return end
	-- Units immune to negative effects or to Pathology get neither Prey nor Pathology (magic resistance is checked by the engine for the whole cast)
	if X.negImmune(unit) or X.spellImmune(unit, "h75XelPathology") then return end
	local turns = math.max(1, mechanics:getEffectDuration() or 1)
	local carry = X.A.markValue(unit, "h75PlagueCarry")
	local dmg
	if carry then
		dmg = carry; turns = 2
		X.A.clearMark(server, battle, unit, "h75PlagueCarry")
	else
		dmg = (mechanics:getEffectPower() or 0) * (self.perPower or 4) + (self.base or 10)
	end
	X.S.setShow(server, battle, unit, "H75_PLAGUE_H75C", dmg, turns, "h75PlagueShow", "h75-xel:h75XelPathology")
	X.S.setShow(server, battle, unit, X.PREY, turns, turns, X.PREY_KEY, "h75-xel:h75XelPathology")
	if self.spread and not carry then X.A.setMark(server, battle, unit, "h75PlagueSpread", 1, turns) end
	if server:describeChanges() then server:refreshBattleUnits(battle) end
end

function Script:describeTargetStep(mechanics, partialTarget, hoveredHex) return nil end

return Script
