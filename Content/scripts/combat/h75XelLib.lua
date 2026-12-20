--- Small helpers shared by the Heroes VII 7.5 Xel (h75-xel) battle scripts. Only loaded with require("h75-xel:combat/h75XelLib"), not registered as a script.
--- Built on the bundled h7AttackLib / h7StatusLib (hexes, damage, chances, marks, states lasting until the end of the next action).
---
---   X.A / X.S                    h7AttackLib / h7StatusLib
---   X.isXel(u)                   Xel unit (hidden bonus H75_XEL_H75C)
---   X.isPrey(u) / X.markPrey(server, battle, src, t, turns)   Prey mark (shown bonus H75_PREY_H75C, stacking group h75Prey)
---   X.living(u)                  living (excludes NON_LIVING / UNDEAD / MECHANICAL / GARGOYLE / war machines)
---   X.negImmune(u)               full immunity to negative effects (NEGATIVE_EFFECTS_IMMUNITY any)
---   X.roll(server, battle, u, pct)  chance ability, raised by Fortune-telling
---   X.healLevel(u) / X.realDeath(u)  heal only under the Ring of Oblivion; real death (excluding clones, summons, war machines, ghosts)
---   X.heroStat(unit, skill, base) primary stat of the stack's hero (stack total minus the creature's own base)
---   X.randomSchool(server)       one of fire / water / air / earth
---   X.magicHit(server, battle, t, amount, school, anim, level, spellKey, noRoll)  deals damage after school reduction (spellKey: units immune to that spell take none; noRoll: no new resistance roll)
---   X.manaCredit(server, battle, unit, n)  saves mana for the own hero (turned into reduced spell cost at the start of the next round, like h7ManaDrain)
---   X.log(server, battle, n, strings, numbers)  battle log (texts in the valueDescriptions of H75_LOG_H75C)

local A = require("h75-xel:xelh7/h7AttackLib")
local S = require("h75-xel:xelh7/h7StatusLib")
local X = { A = A, S = S }

X.XEL, X.PREY, X.PREY_KEY, X.LOG = "H75_XEL_H75C", "H75_PREY_H75C", "h75Prey", "H75_LOG_H75C"

local function has(u, t)
	local ok, r = pcall(function() return u:hasBonuses({ type = t }) end)
	return ok and r == true
end

function X.isXel(u) return u ~= nil and has(u, X.XEL) end
function X.isPrey(u) return u ~= nil and u:isAlive() and has(u, X.PREY) end
function X.living(u)
	return not has(u, "NON_LIVING") and not has(u, "UNDEAD") and not has(u, "SIEGE_WEAPON")
		and not has(u, "MECHANICAL") and not has(u, "GARGOYLE")
end

--- Chance abilities: raised by Fortune-telling (CHANGECHANCE_BOOST) before rolling
function X.roll(server, battle, unit, pct)
	local b = A.boost(unit)
	if b > 0 then pct = math.floor(pct * (100 + b) / 100) end
	return A.roll(server, battle, unit, pct)
end

--- With the Ring of Oblivion on the battlefield, resurrection becomes healing only (as in h6Restore)
function X.healLevel(unit)
	local ok, ring = pcall(function() return unit:hasBonuses({ type = "HOTA_RING_OF_OBLIVION" }) end)
	if ok and ring then return ENUM.HealLevel.heal end
	return ENUM.HealLevel.resurrect
end

--- Death-triggered script: only real deaths of normal stacks (not clones, summons, war machines or ghosts)
function X.realDeath(unit)
	if unit == nil or unit:isAlive() then return false end
	local ok, g = pcall(function() return unit:isGhost() end)
	if ok and g then return false end
	if unit:isClone() or has(unit, "SIEGE_WEAPON") then return false end
	local ok2, s = pcall(function() return unit:copy():isSummoned() end)
	if ok2 and s then return false end
	return true
end

function X.markPrey(server, battle, src, t, turns)
	if not S.canHit(battle, src, t) then return end
	local fresh = not X.isPrey(t)
	S.setShow(server, battle, t, X.PREY, turns or 3, turns or 3, X.PREY_KEY, src:getCreature():getJsonKey())
	if fresh then X.log(server, battle, 22, { X.name(t) }, { turns or 3 }) end
	if fresh and server:describeChanges() then
		server:showBattleAnimation(battle, { { unit = t } }, "h75/fx/h75Prey", "", 1.0, true)
	end
	if server:describeChanges() then X.syncIcon(server, battle, t) end
end

function X.heroStat(unit, skill, base)
	local ok, v = pcall(function()
		return unit:getBonusesValue({ type = "PRIMARY_SKILL", subtype = "primarySkill." .. skill })
	end)
	if not ok or type(v) ~= "number" then return 0 end
	return math.max(0, v - (base or 0))
end

local SCHOOLS = { "fire", "water", "air", "earth" }
function X.randomSchool(server) return SCHOOLS[server:rngInt(1, 4)] end

--- School reduction: fire, water, air and earth use SPELL_DAMAGE_REDUCTION for that school and for all magic (adds the four schools that h7AttackLib.schoolDamage does not handle)
local function has2(u, t, sub)
	local ok, r = pcall(function() return u:hasBonuses({ type = t, subtype = sub }) end)
	return ok and r == true
end
--- Full immunity to negative effects (same check as schoolDamage); Roar, Acid and the Pathogenic Field debuff skip such stacks
function X.negImmune(u)
	return has2(u, "NEGATIVE_EFFECTS_IMMUNITY", "any") or has2(u, "NEGATIVE_EFFECTS_IMMUNITY", "spellSchool.any")
end
local SUB = { fire = "spellSchool.fire", water = "spellSchool.water", air = "spellSchool.air", earth = "spellSchool.earth" }
function X.schoolDamage(t, amount, school)
	if SUB[school] == nil then return A.schoolDamage(t, amount, school) end
	if amount <= 0 or t:isInvincible() then return 0 end
	-- Only the engine's school immunity and negative-effect immunity count (as in TargetCondition); S.schoolImmune is not used because it also counts the H7 X-immunity marks that block only negative states
	if has2(t, "NEGATIVE_EFFECTS_IMMUNITY", "any") or has2(t, "NEGATIVE_EFFECTS_IMMUNITY", "spellSchool.any") then return 0 end
	for _, id in ipairs({ school, SUB[school] }) do
		if has2(t, "SPELL_SCHOOL_IMMUNITY", id) or has2(t, "NEGATIVE_EFFECTS_IMMUNITY", id) then return 0 end
	end
	local own, any = 0, 0
	pcall(function() own = t:getBonusesValue({ type = "SPELL_DAMAGE_REDUCTION", subtype = SUB[school] }) or 0 end)
	pcall(function() any = t:getBonusesValue({ type = "SPELL_DAMAGE_REDUCTION", subtype = "spellSchool.any" }) or 0 end)
	local v = amount * (100 - math.min(100, own)) / 100 * (100 - math.min(100, any)) / 100
	return math.max(0, math.floor(v))
end

--- Level immunity (LEVEL_SPELL_IMMUNITY >= level, ability damage counts as level 3) and magic resistance (MAGIC_RESISTANCE chance cancels the whole hit)
function X.resists(server, t, level)
	local lv, mr = 0, 0
	pcall(function() lv = t:getBonusesValue({ type = "LEVEL_SPELL_IMMUNITY" }) or 0 end)
	if lv >= (level or 3) then return true end
	pcall(function() mr = t:getBonusesValue({ type = "MAGIC_RESISTANCE" }) or 0 end)
	return mr > 0 and server:rngInt(1, 100) <= mr
end

--- Units immune to this spell itself (SPELL_IMMUNITY spell.<key>) take no damage; key without mod prefix
function X.spellImmune(t, key)
	if key == nil then return false end
	for _, sub in ipairs({ "spell." .. key, "spell.h75-xel:" .. key }) do
		if has2(t, "SPELL_IMMUNITY", sub) then return true end
	end
	return false
end

--- noRoll = true: later rounds of damage over time, no new magic resistance roll (checked on the first cast)
function X.magicHit(server, battle, t, amount, school, anim, level, spellKey, noRoll)
	if X.spellImmune(t, spellKey) then return 0, 0 end
	if not noRoll and X.resists(server, t, level) then return 0, 0 end
	local v = X.schoolDamage(t, amount, school)
	if v <= 0 then return 0, 0 end
	return A.hit(server, battle, t, v, server:describeChanges() and anim or nil)
end

local PENDING, TAG = "H7_MANA_PENDING_H7X", "h75ManaCredit"
function X.manaCredit(server, battle, unit, n)
	if n <= 0 then return end
	local D = require("h75-xel:xelh7/h7dLib")
	local have = D.markVal(unit, PENDING, TAG) or 0
	D.setMark(server, battle, unit, PENDING, have + n, nil, TAG, true)
end

--- At round start the saved mana becomes this round's spell cost reduction (like h7ManaDrain.onRoundStart)
function X.manaRoundStart(server, battle, unit)
	local D = require("h75-xel:xelh7/h7dLib")
	D.clearMark(server, battle, unit, "CHANGES_SPELL_COST_FOR_ALLY", TAG)
	D.clearMark(server, battle, unit, "H7_MANA_CREDIT_H7X", TAG)
	if not unit:isAlive() then return end
	local have = D.markVal(unit, PENDING, TAG) or 0
	if have <= 0 then return end
	D.clearMark(server, battle, unit, PENDING, TAG)
	D.setMark(server, battle, unit, "CHANGES_SPELL_COST_FOR_ALLY", have, 1, TAG, true)
	D.setMark(server, battle, unit, "H7_MANA_CREDIT_H7X", have, 1, TAG, false, { icon = "h75/abilities/h75XelAncientMiasma" })
end

--- Countdown display (like Shenzhou "cooldown" and "summon time"): the val of these shown bonuses is the rounds left, minus 1 at each round start.
--- In BattleNextRound the engine reduces durations before sending the round start event, so val and duration are both set to val-1 here to match.
--- Every Xel stack has the h75XelTick trigger and it runs once per round: processed stacks are marked h75Tick (1 round, cleared by the engine at the next round start).
X.TICK = { { "H75_PREY_H75C", "h75Prey" }, { "H75_ROAR_H75C", "h75Roar" }, { "H75_ACID_H75C", "h75AcidShow" },
	{ "H75_EXHAUSTED_H75C", "h75ExhaustedShow" } }
function X.tickShows(server, battle)
	if not server:describeChanges() then return end
	for _, u in ipairs(battle:getUnitsIf(function(o) return o:isAlive() end)) do
		local todo = {}
		for _, e in ipairs(X.TICK) do
			local v = 0
			pcall(function() v = u:getBonusesValue({ type = e[1] }) or 0 end)
			if v > 1 then table.insert(todo, { e, v }) end
		end
		if #todo > 0 and A.markValue(u, "h75Tick") == nil then
			A.setMark(server, battle, u, "h75Tick", 1, 1)
			for _, x in ipairs(todo) do S.setShow(server, battle, u, x[1][1], x[2] - 1, x[2] - 1, x[1][2]) end
		end
	end
end

--- Status icons (rule: states given by scripts also get a mark bonus with sourceType=spellEffect and sourceID = a description spell with iconEffect,
--- the status bar shows the icon and rounds left). Each shown bonus has a spell with only a description and no effect; marks are synced with the shown bonuses (H75_STATUS_H75C, hidden).
--- for shown bonuses with turns=true the val is the rounds left and the mark uses it as duration; others last the whole battle and are removed when the shown bonus is gone.
X.STATUS = "H75_STATUS_H75C"
X.ICON = {
	{ "H75_PREY_H75C", "h75-xel:h75XelStPrey", true }, { "H75_ROAR_H75C", "h75-xel:h75XelStRoar", true },
	{ "H75_ACID_H75C", "h75-xel:h75XelStAcid", true }, { "H75_EXHAUSTED_H75C", "h75-xel:h75XelStExhausted", true },
	{ "H75_COCOON_H75C", "h75-xel:h75XelStCocoon", true }, { "H75_ENRAGE_H75C", "h75-xel:h75XelStEnrage" },
	{ "H75_PATHOGEN_H75C", "h75-xel:h75XelStPathogen" }, { "H75_PATHOGEN_BAD_H75C", "h75-xel:h75XelStPathogenBad" },
	{ "H75_SEIZURE_H75C", "h75-xel:h75XelStSeizure" }, { "H75_PLAGUE_H75C", "h75-xel:h75XelStPlague" },
	{ "H75_RIFTCAPE_H75C", "h75-xel:h75XelStRiftCape" }, { "H75_TOTEM_H75C", "h75-xel:h75XelStTotem" },
	{ "H75_SURVIVOR_H75C", "h75-xel:h75XelStSurvivor" }, { "H75_KETTLE_H75C", "h75-xel:h75XelStKettle" },
	{ "H75_SUPPORT_H75C", "h75-xel:h75XelStSupport" }, { "H75_CLOAK_H75C", "h75-xel:h75XelStCloak" },
	{ "H75_WALKER_H75C", "h75-xel:h75XelStWalker" },
}
function X.syncIcon(server, battle, u)
	if not u:isAlive() then return end
	for _, e in ipairs(X.ICON) do
		local v = 0
		pcall(function() v = u:getBonusesValue({ type = e[1] }) or 0 end)
		local key = "h75Icon" .. e[1]
		local mine = u:getBonuses({ type = X.STATUS }):filter(function(b) return b:getStacking() == key end)
		local have, hv = mine:size() > 0, nil
		if have then pcall(function() hv = mine:getBonus(1):getVal() end) end
		local want = v > 0
		if have and (not want or (e[3] and hv ~= v)) then
			S.removeByStacking(server, battle, u, X.STATUS, key); have = false   -- exact removal (the engine does not compare stacking groups when removing)
		end
		if want and not have then
			local d = { type = X.STATUS, val = e[3] and v or 1, hidden = true, stacking = key,
				sourceType = ENUM.BonusSource.spellEffect, sourceID = e[2], sourceSecondaryID = 0 }   -- rule: the level must be given
			if e[3] then d.duration = ENUM.BonusDuration.nTurns; d.turns = v else d.duration = ENUM.BonusDuration.oneBattle end
			pcall(function() server:addUnitBonus(battle, u, d, false) end)
		end
	end
end
function X.syncAll(server, battle)
	if not server:describeChanges() then return end
	for _, u in ipairs(battle:getUnitsIf(function(o) return o:isAlive() end)) do X.syncIcon(server, battle, u) end
end

function X.name(unit) return unit:getCreature():getNameTextID(math.max(1, unit:getCount())) end

function X.log(server, battle, n, strings, numbers)
	if not server:describeChanges() then return end   -- no battle log during AI simulation
	server:appendLog(battle, {
		append = { "core.bonus." .. X.LOG .. ".description." .. n },
		replaceStrings = strings or {},
		replaceNumbers = numbers or {}
	})
end

--- Targets hit by this attack (non-self entries of payload.targets that took damage)
function X.hitTargets(unit, payload)
	local out = {}
	for _, e in ipairs(payload.targets or {}) do
		if e.unit ~= nil and e.unit:unitID() ~= unit:unitID() and (e.damage or 0) > 0 then table.insert(out, e) end
	end
	return out
end

return X
