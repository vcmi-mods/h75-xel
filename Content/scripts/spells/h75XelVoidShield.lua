local Base = require("spells/spellEffect")
local X = require("h75-xel:combat/h75XelLib")
local Script = setmetatable({}, {__index = Base})
Script.__index = Script

--- Heroes VII 7.5 Xel: Void Shield (Xel Colossus active ability, once per battle; needs no target so the AI uses it too).
--- Picks an ally automatically (not war machines, arrow towers or ghosts): the one with the most negative spell effects first, ties go to the highest current health;
--- Applies the hidden spell named by addInfo.buff (core:timed: negative-effect immunity, Morale +2, Luck +2) for `turns` rounds.

function Script:applicableGeneral(mechanics, problem) return true end

local function negatives(unit)
	local seen, n = {}, 0
	local list = unit:getBonuses({ sourceType = ENUM.BonusSource.spellEffect })
	for i = 1, list:size() do
		local id = list:getBonus(i):getSourceID()
		local spell = LIBRARY:getSpellByName(id)
		if spell and not seen[id] and spell:isNegative() then seen[id] = true; n = n + 1 end
	end
	return n
end

function Script:apply(mechanics, server, target)
	local battle = mechanics:getBattle()
	local caster = mechanics:getUnitCaster()
	if caster == nil or not caster:isAlive() then return end
	local buff = LIBRARY:getSpellByName(self.buff or "h75-xel:h75XelAbVoidShieldBuff")
	if buff == nil then return end
	local pick, best
	for _, u in ipairs(battle:getUnitsIf(function(u) return u:isAlive() and not u:isGhost() and not u:isTurret()
		and u:getSide() == caster:getSide() and not u:hasBonuses({ type = "SIEGE_WEAPON" }) end)) do
		local score = negatives(u) * 1000000000 + u:getAvailableHealth()   -- pick by current health (getTotalHealth is the battle-start total and does not drop with damage)
		if best == nil or score > best then pick, best = u, score end
	end
	if pick == nil then return end
	server:applySpellEffects(battle, caster, buff, { pick }, 3, self.turns or 3, true)
	if server:describeChanges() then
		server:showBattleAnimation(battle, { { unit = pick } }, "h75/fx/h75VoidShield", "", 1.0, true)
		server:refreshBattleUnits(battle)
	end
end

function Script:describeTargetStep(mechanics, partialTarget, hoveredHex) return nil end

return Script
