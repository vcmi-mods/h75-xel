local Base = require("spells/spellEffect")
local X = require("h75-xel:combat/h75XelLib")
local Script = setmetatable({}, {__index = Base})
Script.__index = Script

--- Heroes VII 7.5 Xel: the healing part of Warrior's Fury (Alpha Beetle active ability, once per battle, takes no turn):
--- The casting stack regains pct% (default 30) of its total health at battle start (full-stack total, getTotalHealth); it can bring back creatures lost this battle (not above the starting count; healing only under the Ring of Oblivion). The double attack (3 rounds) is also given only to the caster here (core:timed on a NO_TARGET spell would give it to every stack, enemies included).

function Script:applicableGeneral(mechanics, problem) return true end

function Script:apply(mechanics, server, target)
	local battle = mechanics:getBattle()
	local caster = mechanics:getUnitCaster()
	if caster == nil or not caster:isAlive() then return end
	require("h75-xel:xelh7/h7abLib").markNoSkip(server, battle, caster)
	local amount = math.floor(caster:getTotalHealth() * (self.pct or 30) / 100)
	if amount > 0 then
		server:healUnit(battle, caster, amount, X.healLevel(caster), ENUM.HealPower.permanent)   -- heal only refills the top creature; this can bring back creatures lost this battle (healing only under the Ring of Oblivion)
	end
	server:addUnitBonus(battle, caster, { type = "ADDITIONAL_ATTACK", val = 1, stacking = "h75XelFuryTwice",
		sourceType = ENUM.BonusSource.spellEffect, sourceID = "h75-xel:h75XelAbFury", sourceSecondaryID = 0,
		duration = ENUM.BonusDuration.nTurns, turns = self.turns or 3 }, false)
	if server:describeChanges() then
		server:showBattleAnimation(battle, { { unit = caster } }, "h75/fx/h75Fury", "", 1.0, true)
		server:refreshBattleUnits(battle)
	end
end

--- Healing estimate while targeting: health the casting stack regains and creatures it can bring back
function Script:getHealthChange(mechanics, spellTarget)
	local caster = mechanics:getUnitCaster()
	if caster == nil or not caster:isAlive() then return { hpDelta = 0, unitsDelta = 0 } end
	local amount = math.floor(caster:getTotalHealth() * (self.pct or 30) / 100)
	if amount <= 0 then return { hpDelta = 0, unitsDelta = 0 } end
	local healed, raised = caster:copy():heal(amount, X.healLevel(caster), ENUM.HealPower.permanent)
	return { hpDelta = healed or 0, unitsDelta = raised or 0, unitType = caster:getCreature() }
end

function Script:describeTargetStep(mechanics, partialTarget, hoveredHex) return nil end

return Script
