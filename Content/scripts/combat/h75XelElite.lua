local Base = require("battleEvent/battleEvent")
local X = require("h75-xel:combat/h75XelLib")
local Script = setmetatable({}, {__index = Base})
Script.__index = Script

--- Heroes VII 7.5 Xel: passive abilities of elites and champions, addInfo.kind selects one:
---   xenostorm  Xenostorm (Aethermancer, Aether Archon): at the start of each round chance% (default 20, raised by Fortune-telling, see X.roll) all enemies take min-max x count air damage
---   acid       Acid (Aether Archon): on hit, chance% (default 20) target Defense -val for 2 rounds
---   walker     Dimension Walker (Embalmed, Xel Pharaoh): having moved this round, attack damage taken -val% (default 50) until the next round starts
---   voidheart  Heart of the Void (Embalmed, Xel Pharaoh): in melee against an enemy already hit by another own stack this round, chance% (default 50)
---              extra min-max x count Force damage (VCMI has no facing; done like the Memorial "Backstab")
---   cloak      Absorbing Cloak (Xel Pharaoh): shield at battle start absorbing val damage for 3 rounds
---   enrage     Enrage (Mutant Beetle, Alpha Beetle): when hurt, chance% (default 30) Attack +atk, damage +dmg, Speed +spd for 3 rounds, up to 5 stacks
---   bioplasma  Bioplasma (Swamp Demon): when its attack is a lucky strike, all enemies take min-max x count Force damage; then not again for 3 rounds
---   poisonskin Poisonous Skin (Swamp Demon): after being hit in melee, the attacker takes val% (default 10) of that damage as earth damage
---   putrid     Putrid Proliferation (Xel Abomination): when wiped out, each Xel ally has chance% (default 30) to grow by val% (default 10)

local K = "h75Elite"

local function src(unit) return unit:getCreature():getJsonKey() end

local function addB(server, battle, unit, d, turns, key)
	d.stacking = key or K; d.sourceType = ENUM.BonusSource.other; d.sourceID = d.sourceID or src(unit)
	if turns then d.duration = d.duration or ENUM.BonusDuration.nTurns; d.turns = turns else d.duration = ENUM.BonusDuration.oneBattle end
	server:addUnitBonus(battle, unit, d, false)
end

local function enemies(battle, unit)
	return battle:getUnitsIf(function(o) return X.S.canHit(battle, unit, o) end)
end

local function xenostorm(self, server, battle, unit)
	if not X.roll(server, battle, unit, self.chance or 20) then return end
	-- Announce "raises a storm" first, then report the damage of each target before resolving it, so "perished" no longer appears before the storm in the battle log and the damage is shown
	local n, any = unit:getCount(), false
	for _, t in ipairs(enemies(battle, unit)) do
		local dmg = server:rngInt(self.min or 3, self.max or 3) * n
		local v = X.resists(server, t) and 0 or X.schoolDamage(t, dmg, "air")
		if v > 0 and X.A.damageable(t) then
			if not any then X.log(server, battle, 6, { X.name(unit) }, {}) end
			any = true
			X.log(server, battle, 21, { X.name(t) }, { v })
			local _, killed = X.A.hit(server, battle, t, v, server:describeChanges() and "h75/fx/h75Xenostorm" or nil)
			if (killed or 0) > 0 then X.A.perish(server, battle, t, killed) end
		end
	end
	if any then server:refreshBattleUnits(battle) end
end

function Script:onBattleStart(server, battle, unit, other, payload)
	if self.kind == "xenostorm" and unit:isAlive() then
		xenostorm(self, server, battle, unit)
	elseif self.kind == "cloak" and unit:isAlive() then
		X.A.setMark(server, battle, unit, "h75Cloak", self.val or 145, 3)
		X.S.setShow(server, battle, unit, "H75_CLOAK_H75C", self.val or 145, 3, "h75CloakShow")
		if server:describeChanges() then   -- 7.5 A_RiftCloak_Buff: xel_t6.PS_RiftCloak
			server:showBattleAnimation(battle, { { unit = unit } }, "h75/fx/h75Cloak", "", 1.0, true)
			server:refreshBattleUnits(battle)
		end
	elseif self.kind == "voidheart" then
		X.S.ensureTracker(server, battle, unit)
	elseif self.kind == "support" and unit:isAlive() then
		-- Military Support: own war machines deal +val% damage (several Aethermancer stacks do not add up)
		local side = unit:getSide()
		for _, m in ipairs(battle:getUnitsIf(function(o)
			return o:isAlive() and o:getSide() == side and o:hasBonuses({ type = "SIEGE_WEAPON" })
		end)) do
			X.A.removeByStacking(server, battle, m, "GENERAL_DAMAGE_PREMY", "h75Support")
			addB(server, battle, m, { type = "GENERAL_DAMAGE_PREMY", val = self.val or 10, hidden = true }, nil, "h75Support")
			X.S.setShow(server, battle, m, "H75_SUPPORT_H75C", self.val or 10, nil, "h75SupportShow", src(unit))
		end
	end
end

function Script:onRoundStart(server, battle, unit, other, payload)
	if not unit:isAlive() then return end
	if self.kind == "walker" then
		X.A.removeByStacking(server, battle, unit, "GENERAL_DAMAGE_REDUCTION", K .. "Walk")
		X.A.removeByStacking(server, battle, unit, "H75_WALKER_H75C", K .. "Walk")
	elseif self.kind == "xenostorm" then
		xenostorm(self, server, battle, unit)
	end
end

function Script:onAfterMove(server, battle, unit, other, payload)
	if self.kind ~= "walker" or not unit:isAlive() then return end
	local v = self.val or 50
	addB(server, battle, unit, { type = "GENERAL_DAMAGE_REDUCTION", subtype = "damageTypeAll", val = v, hidden = true }, 1, K .. "Walk")
	addB(server, battle, unit, { type = "H75_WALKER_H75C", val = v }, 1, K .. "Walk")
end

function Script:onAfterAttack(server, battle, unit, other, payload)
	if not unit:isAlive() then return end
	local kind = self.kind
	if kind == "acid" then
		local shown = {}
		for _, e in ipairs(X.hitTargets(unit, payload)) do
			local t = e.unit
			if t:isAlive() and battle:isHostile(unit, t) and not X.negImmune(t) and X.roll(server, battle, unit, self.chance or 20) then
				addB(server, battle, t, { type = "PRIMARY_SKILL", subtype = "primarySkill.defence", val = -(self.val or 3), hidden = true, sourceID = src(unit) }, 2, "h75Acid")
				X.S.setShow(server, battle, t, "H75_ACID_H75C", 2, 2, "h75AcidShow", src(unit))   -- val = rounds left
				X.log(server, battle, 23, { X.name(t) }, { self.val or 3 })
				table.insert(shown, { unit = t })
			end
		end
		if #shown > 0 and server:describeChanges() then   -- 7.5 A_ChemicalBurns_Buff: WPU.PS_WildFire_Burns
			server:showBattleAnimation(battle, shown, "h75/fx/h75Acid", "", 1.0, true)
			server:refreshBattleUnits(battle)
		end
	elseif kind == "voidheart" and not payload.ranged and not payload.isCounter and other ~= nil and other:isAlive() then
		local by = X.S.markValue(other, X.S.hitKey(unit))
		if by == nil or by == unit:unitID() + 1 then return end
		if not X.roll(server, battle, unit, self.chance or 50) then return end
		local dmg = server:rngInt(self.min or 4, self.max or 8) * unit:getCount()
		local v, killed = X.magicHit(server, battle, other, dmg, "prime", "h75/fx/h75VoidHeart")
		if (v or 0) > 0 then
			X.log(server, battle, 7, { X.name(unit), X.name(other) }, { v })
			if (killed or 0) > 0 then X.A.perish(server, battle, other, killed) end
			server:refreshBattleUnits(battle)
		end
	elseif kind == "bioplasma" and not payload.isCounter then
		if X.A.markValue(unit, "h75Exhausted") ~= nil or not X.S.crit(server, battle, unit) then return end
		local n = unit:getCount()
		for _, t in ipairs(enemies(battle, unit)) do
			local _, killed = X.magicHit(server, battle, t, server:rngInt(self.min or 3, self.max or 6) * n, "prime", "h75/fx/h75Bioplasma")
			if (killed or 0) > 0 then X.A.perish(server, battle, t, killed) end
		end
		X.A.setMark(server, battle, unit, "h75Exhausted", 1, 3)
		X.S.setShow(server, battle, unit, "H75_EXHAUSTED_H75C", 3, 3, "h75ExhaustedShow")
		X.log(server, battle, 8, { X.name(unit) }, {})
		server:refreshBattleUnits(battle)
	end
end

local function layers(unit)
	local n, free = 0, nil
	for i = 1, 5 do
		if X.A.hasTurnBuff(unit, "h75Enrage" .. i, "H75_ENRAGE_H75C") then n = n + 1 elseif free == nil then free = i end
	end
	return n, free
end

function Script:onAfterAttacked(server, battle, unit, other, payload)
	local entry = self:ownEntry(unit, payload)
	local dealt = entry and entry.damage or 0
	if dealt <= 0 then return end
	local kind = self.kind
	if kind == "cloak" then
		if not unit:isAlive() then return end
		local left = X.A.markValue(unit, "h75Cloak")
		if left == nil or left <= 0 then return end
		local back = math.min(left, dealt)
		server:healUnit(battle, unit, back, X.healLevel(unit), ENUM.HealPower.permanent)
		left = left - back
		if left > 0 then
			X.A.setMark(server, battle, unit, "h75Cloak", left, 3)
			X.S.setShow(server, battle, unit, "H75_CLOAK_H75C", left, 3, "h75CloakShow")
		else
			X.A.clearMark(server, battle, unit, "h75Cloak")
			X.A.removeByStacking(server, battle, unit, "H75_CLOAK_H75C", "h75CloakShow")
		end
		X.log(server, battle, 9, { X.name(unit) }, { back })
		server:refreshBattleUnits(battle)
	elseif kind == "enrage" and unit:isAlive() then
		local n, free = layers(unit)
		if n >= 5 or free == nil or not X.roll(server, battle, unit, self.chance or 30) then return end
		local key = "h75Enrage" .. free
		for _, d in ipairs({
			{ type = "PRIMARY_SKILL", subtype = "primarySkill.attack", val = self.atk or 6, hidden = true },
			{ type = "CREATURE_DAMAGE", subtype = "creatureDamageBoth", val = self.dmg or 3, hidden = true },
			{ type = "STACKS_SPEED", val = self.spd or 1, hidden = true },
			{ type = "H75_ENRAGE_H75C", val = 1 } }) do
			addB(server, battle, unit, d, 3, key)
		end
		if server:describeChanges() then server:showBattleAnimation(battle, { { unit = unit } }, "h75/fx/h75Enrage", "", 1.0, true) end
		X.log(server, battle, 10, { X.name(unit) }, { n + 1 })
		server:refreshBattleUnits(battle)
	elseif kind == "poisonskin" and other ~= nil and other:isAlive() and not payload.ranged then
		local v, killed = X.magicHit(server, battle, other, math.floor(dealt * (self.val or 10) / 100), "earth", "h75/fx/h75PoisonSkin")
		if (killed or 0) > 0 then X.A.perish(server, battle, other, killed) end
		if (v or 0) > 0 then X.log(server, battle, 11, { X.name(other) }, { v }); server:refreshBattleUnits(battle) end
	end
end

function Script:onDeath(server, battle, unit, other, payload)
	if self.kind ~= "putrid" then return end
	if not X.realDeath(unit) then return end
	local side = unit:getSide()
	for _, u in ipairs(battle:getUnitsIf(function(o) return o:isAlive() and o:getSide() == side and X.isXel(o) and not o:copy():isSummoned()
			and not o:hasBonuses({ type = "SIEGE_WEAPON" }) end)) do
		if X.roll(server, battle, unit, self.chance or 30) then
			local add = math.max(1, math.floor(u:getCount() * (self.val or 10) / 100))
			server:healUnit(battle, u, add * u:getMaxHealth(), ENUM.HealLevel.overheal, ENUM.HealPower.oneBattle)
			X.log(server, battle, 12, { X.name(u) }, { add })
		end
	end
	server:refreshBattleUnits(battle)
end

return Script
