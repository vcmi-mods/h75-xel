local Base = require("battleEvent/battleEvent")
local X = require("h75-xel:combat/h75XelLib")
local Script = setmetatable({}, {__index = Base})
Script.__index = Script

--- Heroes VII 7.5 Xel: hero specialties, the faction skill Parasitism, the Mutagenesis ultimate Gene Link and the faction spell Pathology, addInfo.kind selects one:
---   fanatic   Fanatic / Light Archery (Grey Ones, Kern): after a ranged hit, val% (default 100) chance to dispel one random positive spell on the target
---             (checked like Dispel: source is a spell effect, not permanent, not an adventure spell, and a positive spell; all bonuses of that spell are removed together)
---   survivor  Survivalist (Jubi): when an allied stack is wiped out, the other allies get +val% health (default 15) until the end of the next round (2 engine rounds, not stacking)
---   parasite  Parasitism (faction skill, the hero gives it to the army): synced at the end of actions and at round start; living prey record their "total health" (count x health per creature);
---             when a recorded enemy dies, summon an own cocoon stack next to where it was, count = total health x H75_PARASITE_H75C% / 10 (at least 1);
---             when the hero has H75_BURST_H75C (expert) the cocoon gets the same mark and also explodes when killed early (h75XelCocoon.lua).
---             summons are done in onActionFinished / onRoundStart, never in the middle of resolving an attack.
---   genelink  Gene Link (Mutagenesis expert, hero level 20+, H75_GENELINK_H75C = hero level): when the hero's mutagen hits a stack,
---             applies the same mutagen again at expert level to one adjacent Xel ally (4 rounds); the copy does not chain further.
---   riftcape  Rift Gate; totem Protective Totem; kettle Plague Cauldron; reactor Nuclear Power Plant (buildings, see below)
---   plague    damage over time of Pathology (on enemies with Pathology): H75_PLAGUE_H75C earth damage at the start of each round;
---             with the spell at expert (H75_PLAGUE_SPREAD mark) it passes Pathology to one adjacent enemy when it dies.

local COCOON = "h75-xel:h75XelCocoon"
local PARN, LINKED, SPREAD = "h75ParN", "h75GeneLinked", "h75PlagueSpread"

local function positiveGroups(unit)
	local groups, order = {}, {}
	local list = unit:getBonuses({ sourceType = ENUM.BonusSource.spellEffect })
	for i = 1, list:size() do
		local b = list:getBonus(i)
		local id = b:getSourceID()
		local spell = LIBRARY:getSpellByName(id)
		if spell and not tostring(id):find("h75XelSt", 1, true) and not spell:isPersistent() and not spell:isAdventure() and spell:isPositive() then
			if groups[id] == nil then groups[id] = true; table.insert(order, id) end
		end
	end
	return list, order
end

local function fanatic(self, server, battle, unit, payload)
	if not payload.ranged or payload.isCounter or not unit:isAlive() then return end
	local any = false
	for _, e in ipairs(X.hitTargets(unit, payload)) do
		local t = e.unit
		if t:isAlive() and X.roll(server, battle, unit, self.val or 100) then
			local list, order = positiveGroups(t)
			if #order > 0 then
				local pick = order[server:rngInt(1, #order)]
				server:removeUnitBonuses(battle, t, list:filter(function(b) return b:getSourceID() == pick end))
				if server:describeChanges() then server:showBattleAnimation(battle, { { unit = t } }, "C05SPW", "DISPELL", 0.5, true) end
				any = true
			end
		end
	end
	if any and server:describeChanges() then server:refreshBattleUnits(battle) end
end

local function survivor(self, server, battle, unit)
	if not X.realDeath(unit) then return end
	local side, v = unit:getSide(), self.val or 15
	for _, u in ipairs(battle:getUnitsIf(function(o) return o:isAlive() and not o:isGhost() and not o:isTurret() and o:getSide() == side end)) do
		if not u:hasBonuses({ type = "SIEGE_WEAPON" }) then
			X.A.removeByStacking(server, battle, u, "STACK_HEALTH", "h75Survivor")
			server:addUnitBonus(battle, u, { type = "STACK_HEALTH", val = v, valueType = ENUM.BonusValueType.percentToAll, hidden = true,
				stacking = "h75Survivor", sourceType = ENUM.BonusSource.other, sourceID = u:getCreature():getJsonKey(),
				duration = ENUM.BonusDuration.nTurns, turns = 2 }, false)
			X.S.setShow(server, battle, u, "H75_SURVIVOR_H75C", v, 2, "h75SurvivorShow")
		end
	end
	X.log(server, battle, 30, { X.name(unit) }, { v })
	X.syncAll(server, battle)
	if server:describeChanges() then server:refreshBattleUnits(battle) end
end

local function parasiteSync(server, battle, unit)
	local side = unit:getSide()
	local pct = unit:getBonusesValue({ type = "H75_PARASITE_H75C" })
	if pct <= 0 then return end
	local burst = unit:hasBonuses({ type = "H75_BURST_H75C" })
	local creature = LIBRARY:getCreatureByName(COCOON)
	local spawned = false
	for _, e in ipairs(battle:getUnitsIf(function(o) return o:getSide() ~= side and not o:isTurret() and not o:isGhost() end)) do
		if e:isAlive() then
			if X.isPrey(e) then
				X.A.setMark(server, battle, e, PARN, e:getCount() * e:getMaxHealth(), nil)
			elseif X.A.markValue(e, PARN) then
				X.A.clearMark(server, battle, e, PARN)
			end
		else
			local hp = X.A.markValue(e, PARN)
			if hp and hp > 0 and not X.realDeath(e) then X.A.clearMark(server, battle, e, PARN); hp = nil end   -- clones, summons and war machines grow no cocoons
			if hp and hp > 0 and creature ~= nil then
				X.A.clearMark(server, battle, e, PARN)
				local n = math.max(1, math.floor(hp * pct / 100 / 10 + 0.5))
				local hex = battle:getAvailableHex(creature, side, e:getPosition())
				if hex ~= nil and hex:isValid() then
					local before = {}   -- only cocoons grown by this Parasitism get the explosion mark, not those from Xel Scorpion Proliferation
					for _, c in ipairs(battle:getUnitsIf(function(o) return o:getSide() == side and o:getCreature():getJsonKey() == COCOON end)) do before[c:unitID()] = true end
					server:addUnit(battle, { count = n, type = creature, side = side, position = hex, summoned = true })
					spawned = true
					X.log(server, battle, 18, { X.name(e) }, { n })
					for _, c in ipairs(battle:getUnitsIf(function(o) return o:isAlive() and o:getSide() == side
						and o:getCreature():getJsonKey() == COCOON and not before[o:unitID()] end)) do
						if burst and not c:hasBonuses({ type = "H75_BURST_H75C" }) then
							server:addUnitBonus(battle, c, { type = "H75_BURST_H75C", val = 1, hidden = true, sourceType = ENUM.BonusSource.other,
								sourceID = COCOON, duration = ENUM.BonusDuration.oneBattle }, false)
							X.A.setMark(server, battle, c, "h75CocoonN", c:getCount(), nil)
						end
						X.S.setShow(server, battle, c, "H75_COCOON_H75C", 3, nil, "h75CocoonShow")   -- explosion countdown: on every cocoon grown by Parasitism
					end
				end
			end
		end
	end
	if spawned and server:describeChanges() then server:refreshBattleUnits(battle) end
end

local function isMutagen(spell)
	local ok, key = pcall(function() return spell:getJsonKey() end)
	return ok and type(key) == "string" and key:find("h75XelMutagen", 1, true) ~= nil, key
end

local function geneLink(self, server, battle, unit, payload)
	local spell = payload.spell
	if spell == nil or not unit:isAlive() then return end
	if unit:getBonusesValue({ type = "H75_GENELINK_H75C" }) < (self.val or 20) then return end
	local ok = isMutagen(spell)
	if not ok then return end
	if X.A.markValue(unit, LINKED) then return end          -- this copy was itself created by the link
	local pick
	for _, o in ipairs(X.A.adjacentUnits(battle, unit, function(o)
		return o:getSide() == unit:getSide() and X.isXel(o) and not o:isTurret() and X.living(o) end)) do
		if pick == nil then pick = o end
	end
	if pick == nil then return end
	X.A.setMark(server, battle, pick, LINKED, 1, 1)
	server:applySpellEffects(battle, pick, spell, { pick }, 3, 4, false)
	X.log(server, battle, 31, { X.name(pick) }, {})
	if server:describeChanges() then
		server:showBattleAnimation(battle, { { unit = pick } }, "C01SPE0", "BLOODLUS", 0.5, true)
		server:refreshBattleUnits(battle)
	end
end

local function plagueTick(self, server, battle, unit)
	X.tickShows(server, battle)   -- Pathology cast by non-Xel heroes must also run the prey countdown (once per round, see X.tickShows)
	if not unit:isAlive() then return end
	local dmg = unit:getBonusesValue({ type = "H75_PLAGUE_H75C" })
	if dmg <= 0 then return end
	local v, killed = X.magicHit(server, battle, unit, dmg, "earth", "h75/fx/h75Prey", nil, "h75XelPathology", true)   -- units immune to Pathology take no damage; no new resistance roll each round
	X.log(server, battle, 19, { X.name(unit) }, { v or dmg })
	if (killed or 0) > 0 then X.A.perish(server, battle, unit, killed) end
	if server:describeChanges() then server:refreshBattleUnits(battle) end
end

local function plagueSpread(self, server, battle, unit)
	if unit:isAlive() or not X.A.markValue(unit, SPREAD) then return end
	local okG, ghost = pcall(function() return unit:isGhost() end)
	if okG and ghost then return end
	X.A.clearMark(server, battle, unit, SPREAD)
	local spell = LIBRARY:getSpellByName("h75-xel:h75XelPathology")
	if spell == nil then return end
	local dmg = unit:getBonusesValue({ type = "H75_PLAGUE_H75C" })
	for _, o in ipairs(X.A.adjacentUnits(battle, unit, function(o) return o:getSide() == unit:getSide() and not o:isTurret()
		and not o:hasBonuses({ type = "SIEGE_WEAPON" }) and not o:hasBonuses({ type = "H75_PLAGUE_H75C" })
		and not X.negImmune(o) and not X.spellImmune(o, "h75XelPathology") end)) do
		if X.resists(server, o, 3) then return end   -- contagion also checks magic resistance and level immunity; no spread if resisted
		X.A.setMark(server, battle, o, "h75PlagueCarry", math.max(1, dmg), 1)
		server:applySpellEffects(battle, o, spell, { o }, 3, 2, false)
		return
	end
end

--- Rift Gate (building): at battle start every stack gets a Rift Cloak absorbing damage equal to val% (default 15) of its total health at battle start, for 3 rounds.
--- The h75RiftCape mark is kept apart from the level 6 Absorbing Cloak (h75Cloak); each counts on its own.
local function riftCapeStart(self, server, battle, unit)
	if not unit:isAlive() or unit:isTurret() or unit:hasBonuses({ type = "SIEGE_WEAPON" }) then return end
	local v = math.max(1, math.floor(unit:getTotalHealth() * (self.val or 15) / 100))
	X.A.setMark(server, battle, unit, "h75RiftCape", v, 3)
	X.S.setShow(server, battle, unit, "H75_RIFTCAPE_H75C", v, 3, "h75RiftCapeShow")
	X.log(server, battle, 27, { X.name(unit) }, { v })
	if server:describeChanges() then X.syncIcon(server, battle, unit) end
	if server:describeChanges() then
		server:showBattleAnimation(battle, { { unit = unit } }, "h75/fx/h75Cloak", "", 1.0, true)
		server:refreshBattleUnits(battle)
	end
end

local function riftCapeHit(self, server, battle, unit, payload)
	if not unit:isAlive() then return end
	local dealt = 0
	for _, e in ipairs(payload.targets or {}) do
		if e.unit ~= nil and e.unit:unitID() == unit:unitID() then dealt = dealt + (e.damage or 0) end
	end
	local left = X.A.markValue(unit, "h75RiftCape")
	if dealt <= 0 or left == nil or left <= 0 then return end
	local back = math.min(left, dealt)
	server:healUnit(battle, unit, back, X.healLevel(unit), ENUM.HealPower.permanent)
	left = left - back
	if left > 0 then
		X.A.setMark(server, battle, unit, "h75RiftCape", left, 3)
		X.S.setShow(server, battle, unit, "H75_RIFTCAPE_H75C", left, 3, "h75RiftCapeShow")
	else
		X.A.clearMark(server, battle, unit, "h75RiftCape")
		X.A.removeByStacking(server, battle, unit, "H75_RIFTCAPE_H75C", "h75RiftCapeShow")
	end
	X.log(server, battle, 26, { X.name(unit) }, { back })
	server:refreshBattleUnits(battle)
end

--- Protective Totem (building): at battle start 2 random allies (not war machines or arrow towers) get +val Defense (default 5) for 3 rounds.
--- Every stack has this trigger; the first one to fire chooses for the whole army and marks it h75TotemDone, the others skip.
local function totemStart(self, server, battle, unit)
	if unit:isTurret() or unit:hasBonuses({ type = "SIEGE_WEAPON" }) or X.A.markValue(unit, "h75TotemDone") then return end
	local side = unit:getSide()
	for _, o in ipairs(battle:getUnitsIf(function(o) return o:getSide() == side end)) do X.A.setMark(server, battle, o, "h75TotemDone", 1, nil) end
	local list = battle:getUnitsIf(function(o) return o:isAlive() and not o:isGhost() and not o:isTurret() and o:getSide() == side
		and not o:hasBonuses({ type = "SIEGE_WEAPON" }) end)
	local v = self.val or 5
	for i = 1, math.min(2, #list) do
		local k = server:rngInt(i, #list)
		list[i], list[k] = list[k], list[i]
		local u = list[i]
		X.A.removeByStacking(server, battle, u, "PRIMARY_SKILL", "h75Totem")
		server:addUnitBonus(battle, u, { type = "PRIMARY_SKILL", subtype = "primarySkill.defence", val = v, hidden = true, stacking = "h75Totem",
			sourceType = ENUM.BonusSource.other, sourceID = u:getCreature():getJsonKey(), duration = ENUM.BonusDuration.nTurns, turns = 3 }, false)
		X.S.setShow(server, battle, u, "H75_TOTEM_H75C", v, 3, "h75TotemShow")
		X.log(server, battle, 28, { X.name(u) }, { v })
		if server:describeChanges() then X.syncIcon(server, battle, u) end
		if server:describeChanges() then server:showBattleAnimation(battle, { { unit = u } }, "C13SPE0", "PROTECTA", 0.5, true) end
	end
	if server:describeChanges() then server:refreshBattleUnits(battle) end
end

--- Plague Cauldron (building): in a town defense, all attacking stacks get -val Attack and Defense (default 3) for the whole battle.
--- Every defending stack has this trigger; the first one to fire resolves it for the whole army and marks the enemies with h75KettleDone.
local function kettleStart(self, server, battle, unit)
	if unit:isTurret() or unit:hasBonuses({ type = "SIEGE_WEAPON" }) then return end
	local side, v, shown = unit:getSide(), self.val or 3, {}
	for _, o in ipairs(battle:getUnitsIf(function(o) return o:isAlive() and o:getSide() ~= side and not o:isTurret() end)) do
		if not X.A.markValue(o, "h75KettleDone") then
			X.A.setMark(server, battle, o, "h75KettleDone", 1, nil)
			for _, sk in ipairs({ "primarySkill.attack", "primarySkill.defence" }) do
				server:addUnitBonus(battle, o, { type = "PRIMARY_SKILL", subtype = sk, val = -v, hidden = true, stacking = "h75Kettle",
					sourceType = ENUM.BonusSource.other, sourceID = o:getCreature():getJsonKey(), duration = ENUM.BonusDuration.oneBattle }, false)
			end
			X.S.setShow(server, battle, o, "H75_KETTLE_H75C", v, nil, "h75KettleShow")
			table.insert(shown, { unit = o })
		end
	end
	if #shown > 0 then X.log(server, battle, 29, {}, { #shown, v }); X.syncAll(server, battle) end
	if #shown > 0 and server:describeChanges() then
		server:showBattleAnimation(battle, shown, "h75/fx/h75Prey", "", 1.0, true)
		server:refreshBattleUnits(battle)
	end
end

--- Nuclear Power Plant (building): if the kingdom has one, when a Xel stack is really wiped out (clones, summons and war machines do not count),
--- Xel Colossi are summoned nearby, count = H75_REACTOR_H75C (hero level) / 10, at least 1, once per battle.
--- Every own stack has this trigger (one per Nuclear Power Plant): before the first summon the whole army is marked h75ReactorDone, the others skip.
local COLOSSUS = "h75-xel:h75XelColossus"
--- Stacks usually die while the enemy's attack is being resolved, and stacks cannot be added then (mobile clients crash).
--- onDeath only marks the own army with h75ReactorPending (= id of the dead stack + 1) and h75ReactorN (summon count),
--- Summon in onActionFinished / onRoundStart; if there is no free hex nearby, keep it pending and try again at the end of the next action.
local function reactorDeath(self, server, battle, unit)
	if not X.realDeath(unit) or not X.isXel(unit) or X.A.markValue(unit, "h75ReactorDone") or X.A.markValue(unit, "h75ReactorPending") then return end
	local side = unit:getSide()
	local n = math.max(1, math.floor(unit:getBonusesValue({ type = "H75_REACTOR_H75C" }) / 10))
	for _, o in ipairs(battle:getUnitsIf(function(o) return o:getSide() == side end)) do
		X.A.setMark(server, battle, o, "h75ReactorPending", unit:unitID() + 1, nil)
		X.A.setMark(server, battle, o, "h75ReactorN", n, nil)
	end
end

local function reactorFlush(self, server, battle, unit)
	local pend = X.A.markValue(unit, "h75ReactorPending")
	if pend == nil or X.A.markValue(unit, "h75ReactorDone") or not unit:isAlive() then return end
	local side = unit:getSide()
	local creature = LIBRARY:getCreatureByName(COLOSSUS)
	if creature == nil then return end
	local pos, dead = unit:getPosition(), unit
	for _, d in ipairs(battle:getUnitsIf(function(o) return o:unitID() == pend - 1 end)) do pos = d:getPosition(); dead = d end
	local hex = battle:getAvailableHex(creature, side, pos)
	if hex == nil or not hex:isValid() then return end
	local n = X.A.markValue(unit, "h75ReactorN") or 1
	for _, o in ipairs(battle:getUnitsIf(function(o) return o:getSide() == side end)) do
		X.A.setMark(server, battle, o, "h75ReactorDone", 1, nil)
		X.A.clearMark(server, battle, o, "h75ReactorPending")
	end
	local before = {}
	for _, c in ipairs(battle:getUnitsIf(function(o) return o:getCreature():getJsonKey() == COLOSSUS end)) do before[c:unitID()] = true end
	server:addUnit(battle, { count = n, type = creature, side = side, position = hex, summoned = true })
	X.log(server, battle, 20, { X.name(dead) }, { n })
	if server:describeChanges() then
		local fx = {}
		for _, c in ipairs(battle:getUnitsIf(function(o) return o:isAlive() and o:getCreature():getJsonKey() == COLOSSUS and not before[o:unitID()] end)) do
			table.insert(fx, { unit = c })
		end
		if #fx > 0 then server:showBattleAnimation(battle, fx, "h75/fx/h75Fallout", "", 1.0, true) end
		server:refreshBattleUnits(battle)
	end
end

function Script:onBattleStart(server, battle, unit, other, payload)
	if self.kind == "riftcape" then riftCapeStart(self, server, battle, unit)
	elseif self.kind == "totem" then totemStart(self, server, battle, unit)
	elseif self.kind == "kettle" then kettleStart(self, server, battle, unit) end
end

function Script:onAfterAttacked(server, battle, unit, other, payload)
	if self.kind == "riftcape" then riftCapeHit(self, server, battle, unit, payload) end
end

function Script:onAfterAttack(server, battle, unit, other, payload)
	if self.kind == "fanatic" then fanatic(self, server, battle, unit, payload) end
end

function Script:onDeath(server, battle, unit, other, payload)
	if self.kind == "survivor" then survivor(self, server, battle, unit)
	elseif self.kind == "plague" then plagueSpread(self, server, battle, unit)
	elseif self.kind == "reactor" then reactorDeath(self, server, battle, unit) end
end

function Script:onActionFinished(server, battle, unit, other, payload)
	if self.kind == "parasite" then parasiteSync(server, battle, unit)
	elseif self.kind == "reactor" then reactorFlush(self, server, battle, unit) end
end

function Script:onRoundStart(server, battle, unit, other, payload)
	if self.kind == "parasite" then parasiteSync(server, battle, unit)
	elseif self.kind == "plague" then plagueTick(self, server, battle, unit)
	elseif self.kind == "reactor" then reactorFlush(self, server, battle, unit) end
end

function Script:onSpellHit(server, battle, unit, other, payload)
	if self.kind == "genelink" then geneLink(self, server, battle, unit, payload) end
end

return Script
