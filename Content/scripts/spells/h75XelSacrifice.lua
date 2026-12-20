local Base = require("spells/spellEffect")
local X = require("h75-xel:combat/h75XelLib")
local Script = setmetatable({}, {__index = Base})
Script.__index = Script

--- Heroes VII 7.5 Xel: Astral Sacrifice (Wormor active ability).
--- The Wormor sacrifices itself: every ally (not undead, war machines or summons; constructs count) regains amount (default 100) + hero Power x perPower (default 10) health and can resurrect (healing only under the Ring of Oblivion).
--- Hero Power is read from the caster (war machines inherit the hero's primary stats, X.heroStat). The Wormor then leaves the battlefield (becomes a ghost; the artifact is kept and it fights again in the next battle).

function Script:applicableGeneral(mechanics, problem) return true end

function Script:apply(mechanics, server, target)
	local battle = mechanics:getBattle()
	local caster = mechanics:getUnitCaster()
	if caster == nil or not caster:isAlive() then return end
	local side = caster:getSide()
	local amount = (self.amount or 100) + X.heroStat(caster, "spellpower", 0) * (self.perPower or 10)
	local healed, raised = {}, {}
	-- Corpse revival as in heal.lua: skip a hex taken by a living stack, an obstacle or a corpse revived earlier in this pass
	local function free(u)
		if not u:isDead() then return true end
		local hexes = u:getHexes()
		for i = 1, hexes:size() do
			local hex = hexes:at(i)
			if #battle:getUnitsIf(function(o) return o ~= u and o:isValidTarget(false) and o:coversPos(hex) end) > 0 then return false end
			if #battle:getObstaclesOnPos(hex, true) > 0 then return false end
			for _, r in ipairs(raised) do if r:coversPos(hex) then return false end end
		end
		return true
	end
	for _, u in ipairs(battle:getUnitsIf(function(u) return u:getSide() == side and u:unitID() ~= caster:unitID() and not u:isTurret() end)) do
		if not u:hasBonuses({ type = "UNDEAD" }) and not u:hasBonuses({ type = "SIEGE_WEAPON" }) and not u:isGhost() and not u:copy():isSummoned() and free(u) then
			if u:isDead() then table.insert(raised, u) end
			server:healUnit(battle, u, amount, X.healLevel(u), ENUM.HealPower.permanent)   -- healing only under the Ring of Oblivion
			table.insert(healed, { unit = u })
		end
	end
	if server:describeChanges() and #healed > 0 then
		server:showBattleAnimation(battle, healed, "h75/fx/h75Sacrifice", "", 1.0, true)
	end
	-- No deferred on the last animation before leaving (rule: when the stack leaves the battlefield right after, do not defer)
	if server:describeChanges() then
		server:showBattleAnimation(battle, { { unit = caster } }, "h75/fx/h75Sacrifice", "", 1.0, false)
	end
	-- Not removeUnit: it sets the count to zero, and the battle result (BattleResultProcessor) would take away a war machine artifact with count 0, losing the Wormor for good.
	-- Turned into a ghost like the Greek petrobolos (aomGrePetroLib): leaves the battlefield, cannot act, blocks no hex, keeps its count and fights again in the next battle.
	local st = caster:copy(); st:setGhost(true); st:setHadMorale(true); server:changeUnit(battle, st, 0)
	if server:describeChanges() then server:refreshBattleUnits(battle) end
end

--- Healing estimate while targeting: health and resurrections for the hovered ally
function Script:getHealthChange(mechanics, spellTarget)
	local caster = mechanics:getUnitCaster()
	local u = spellTarget[1] and spellTarget[1].unit
	if caster == nil or u == nil or u:getSide() ~= caster:getSide() or u:unitID() == caster:unitID() or u:isTurret()
		or u:hasBonuses({ type = "UNDEAD" }) or u:hasBonuses({ type = "SIEGE_WEAPON" }) or u:isGhost() or u:copy():isSummoned() then
		return { hpDelta = 0, unitsDelta = 0 }
	end
	local amount = (self.amount or 100) + X.heroStat(caster, "spellpower", 0) * (self.perPower or 10)
	local healed, raised = u:copy():heal(amount, X.healLevel(u), ENUM.HealPower.permanent)
	return { hpDelta = healed or 0, unitsDelta = raised or 0, unitType = u:getCreature() }
end

function Script:describeTargetStep(mechanics, partialTarget, hoveredHex) return nil end

return Script
