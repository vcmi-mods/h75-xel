-- Radioactive Fallout: Zul's specialty. At the start of each round radiation deals earth damage to all enemy stacks: small (1-hex) stacks 5 + hero level x 1, large (2-hex) stacks 10 + hero level x 2.
-- Counts as earth spell damage: school, negative-effect and level immunities apply, earth and all-school spell damage reduction apply, magic resistance is rolled as usual (h75XelLib.magicHit).
-- Applied as BATTLE_EVENT_TRIGGER in the hero specialty (inherited by the whole army); the hero level comes from H75_HERO_LEVEL_H75C (TIMES_HERO_LEVEL) in the same specialty.
-- Counted once per side per round: like the Hammer of Thor, two hidden counters SEEN / TICK tell whether this side has been processed this round.
local Base = require("battleEvent/battleEvent")
local X = require("h75-xel:combat/h75XelLib")
local Script = setmetatable({}, {__index = Base})
Script.__index = Script

local SEEN, TICK, LEVEL = "H75_FALLOUT_SEEN_H75C", "H75_FALLOUT_TICK_H75C", "H75_HERO_LEVEL_H75C"

local function setValue(server, battle, unit, bonusType, value)
	local old = unit:getBonuses({ type = bonusType })
	if old:size() > 0 then server:removeUnitBonuses(battle, unit, old) end
	if value > 0 then
		server:addUnitBonus(battle, unit, { type = bonusType, sourceType = ENUM.BonusSource.other, val = value,
			valueType = ENUM.BonusValueType.baseNumber, duration = ENUM.BonusDuration.oneBattle, hidden = true }, false)
	end
end

function Script:onBattleStart(server, battle, unit, other)
	setValue(server, battle, unit, SEEN, 1)
	self:pulse(server, battle, unit, 1)
end

function Script:onRoundStart(server, battle, unit, other)
	if not unit:isAlive() then return end
	local seen = unit:getBonusesValue({ type = SEEN }) + 1
	setValue(server, battle, unit, SEEN, seen)
	self:pulse(server, battle, unit, seen)
end

function Script:pulse(server, battle, unit, seen)
	if not unit:isAlive() or unit:copy():isSummoned() then return end
	local side = unit:getSide()
	local own = battle:getUnitsIf(function(u) return u:isAlive() and u:getSide() == side and u:getBonusesValue({ type = SEEN }) > 0 end)
	local done = 0
	for _, u in ipairs(own) do done = math.max(done, u:getBonusesValue({ type = TICK })) end
	if done >= seen then return end
	for _, u in ipairs(own) do setValue(server, battle, u, TICK, seen) end

	local level = math.max(1, unit:getBonusesValue({ type = LEVEL }))
	local hit = 0
	for _, e in ipairs(battle:getUnitsIf(function(u) return u:isAlive() and u:getSide() ~= side and not u:isGhost() and not u:isTurret() end)) do
		if not e:hasBonuses({ type = "SIEGE_WEAPON" }) then
			local ok, big = pcall(function() return e:doubleWide() end)
			if not ok then ok, big = pcall(function() return e:getCreature():isDoubleWide() end) end
			big = ok and big == true
			local dmg = big and ((self.big or 10) + 2 * level) or ((self.small or 5) + level)
			local v, killed = X.magicHit(server, battle, e, dmg, "earth", "h75/fx/h75Fallout")
			if (killed or 0) > 0 then X.A.perish(server, battle, e, killed) end
			if (v or 0) > 0 then hit = hit + 1 end
		end
	end
	if hit > 0 then
		if server:describeChanges() then server:refreshBattleUnits(battle) end
		X.log(server, battle, 16, { }, { hit })
	end
end

return Script
