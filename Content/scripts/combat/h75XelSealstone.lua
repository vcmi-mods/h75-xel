-- Sealstone (Xel war machine):
--   Mark of Ruin: each shot gives the target a random harmful effect (h7StatusLib.randomDebuff: the 7.5 random negative list, immunities apply).
--   Charge / Overload: charges on round `charge` (default 2) and releases all its energy at the start of the next round; every enemy stack gets a random harmful effect. Once per battle.
-- The Sealstone is controlled by the computer (CPU_CONTROLLED); the "Charge" that is clicked by hand in 7.5 fires automatically on a fixed round here.
local Base = require("battleEvent/battleEvent")
local X = require("h75-xel:combat/h75XelLib")
local Script = setmetatable({}, {__index = Base})
Script.__index = Script

local ROUND = "H75_SEALSTONE_ROUND_H75C"

local function setValue(server, battle, unit, value)
	local old = unit:getBonuses({ type = ROUND })
	if old:size() > 0 then server:removeUnitBonuses(battle, unit, old) end
	server:addUnitBonus(battle, unit, { type = ROUND, sourceType = ENUM.BonusSource.other, val = value,
		valueType = ENUM.BonusValueType.baseNumber, duration = ENUM.BonusDuration.oneBattle, hidden = true }, false)
end

function Script:onBattleStart(server, battle, unit, other)
	setValue(server, battle, unit, 1)
end

function Script:onRoundStart(server, battle, unit, other)
	if not unit:isAlive() then return end
	local r = unit:getBonusesValue({ type = ROUND }) + 1
	setValue(server, battle, unit, r)
	if r ~= (self.charge or 2) + 1 then return end
	local n = 0
	for _, e in ipairs(battle:getUnitsIf(function(u) return X.S.canHit(battle, unit, u) end)) do
		if not X.resists(server, e, 3) and X.S.randomDebuff(server, battle, unit, e) then n = n + 1 end   -- randomDebuff does not roll magic resistance, so check it first
	end
	if server:describeChanges() then
		server:showBattleAnimation(battle, { { unit = unit } }, "h75/fx/h75Overload", "", 1.0, true)
		server:refreshBattleUnits(battle)
	end
	X.log(server, battle, 17, { X.name(unit) }, { n })
end

function Script:onAfterAttack(server, battle, unit, other, payload)
	if not unit:isAlive() then return end
	-- On hit, the 7.5 Curse Seal plays FX_DispelMagic.PS_DispelMagicImpact under the target (h75SealHit)
	local shown = {}
	for _, e in ipairs(X.hitTargets(unit, payload)) do
		local t = e.unit
		if t:isAlive() and not X.resists(server, t, 3) and X.S.randomDebuff(server, battle, unit, t) then table.insert(shown, { unit = t }) end
	end
	if #shown > 0 and server:describeChanges() then
		server:showBattleAnimation(battle, shown, "h75/fx/h75SealHit", "", 1.0, true)
		server:refreshBattleUnits(battle)
	end
end

return Script
