local Base = require("battleEvent/battleEvent")
local X = require("h75-xel:combat/h75XelLib")
local Script = setmetatable({}, {__index = Base})
Script.__index = Script

--- Heroes VII 7.5 Xel: Pathogenic Field (Alpha Beetle)
--- adjacent Xel allies get +val Attack and Defense (default 7); adjacent enemies (not undead or constructs) get -addInfo.debuff (default 3).
--- Done like h7AuraLib: recalculated for the whole field at battle start, at each round start, after any action and when a field unit dies; several beetles do not add up.
--- Shown as H75_PATHOGEN_H75C (ally) / H75_PATHOGEN_BAD_H75C (enemy).

local KEY = "h75Pathogen"
local TYPES = { "PRIMARY_SKILL", "H75_PATHOGEN_H75C", "H75_PATHOGEN_BAD_H75C" }

local function bearers(battle)
	return battle:getUnitsIf(function(u)
		return u:isAlive() and not u:isGhost() and u:hasBonuses({ type = "H75_PATHOGEN_SRC_H75C" })
	end)
end

local function refresh(server, battle, self)
	local want, gain, lose = {}, {}, {}
	for _, b in ipairs(bearers(battle)) do
		for _, o in ipairs(X.A.adjacentUnits(battle, b, function(o) return o:isAlive() and not o:isTurret() end)) do
			local id = o:unitID()
			if not battle:isHostile(b, o) and X.isXel(o) then
				want[id] = { u = o, v = self.val or 7 }
			elseif battle:isHostile(b, o) and X.living(o) and not X.negImmune(o) and (want[id] == nil) then
				want[id] = { u = o, v = -(self.debuff or 3) }
			end
		end
	end
	for _, u in ipairs(battle:getUnitsIf(function(o) return o:isAlive() end)) do
		local w = want[u:unitID()]
		local cur = X.A.byStacking(u, "H75_PATHOGEN_H75C", KEY):size() > 0 and 1 or (X.A.byStacking(u, "H75_PATHOGEN_BAD_H75C", KEY):size() > 0 and -1 or 0)
		local need = w == nil and 0 or (w.v > 0 and 1 or -1)
		if cur ~= need then
			for _, t in ipairs(TYPES) do X.A.removeByStacking(server, battle, u, t, KEY) end
			if w ~= nil then
				local function add(d)
					d.stacking = KEY; d.duration = ENUM.BonusDuration.oneBattle
					d.sourceType = ENUM.BonusSource.other; d.sourceID = "h75XelAlphaBeetle"
					server:addUnitBonus(battle, u, d, false)
				end
				add({ type = "PRIMARY_SKILL", subtype = "primarySkill.attack", val = w.v, hidden = true })
				add({ type = "PRIMARY_SKILL", subtype = "primarySkill.defence", val = w.v, hidden = true })
				add({ type = w.v > 0 and "H75_PATHOGEN_H75C" or "H75_PATHOGEN_BAD_H75C", val = math.abs(w.v) })
				table.insert(w.v > 0 and gain or lose, { unit = u })
			end
		end
	end
	-- Effect of the 7.5 Pathogen (buff/debuff): PS_PathogenicFieldTick / _debuff, played once when first gained
	if (#gain > 0 or #lose > 0) and server:describeChanges() then
		if #gain > 0 then server:showBattleAnimation(battle, gain, "h75/fx/h75PathogenBuff", "", 1.0, true) end
		if #lose > 0 then server:showBattleAnimation(battle, lose, "h75/fx/h75PathogenDebuff", "", 1.0, true) end
		server:refreshBattleUnits(battle)
	end
end

function Script:onBattleStart(server, battle, unit, other, payload) refresh(server, battle, self) end
function Script:onRoundStart(server, battle, unit, other, payload) refresh(server, battle, self) end
function Script:onActionFinished(server, battle, unit, other, payload) refresh(server, battle, self) end
function Script:onDeath(server, battle, unit, other, payload) refresh(server, battle, self) end

return Script
