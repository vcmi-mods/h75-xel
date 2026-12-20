local Base = require("battleEvent/battleEvent")
local X = require("h75-xel:combat/h75XelLib")
local Script = setmetatable({}, {__index = Base})
Script.__index = Script

--- Heroes VII 7.5 Xel: Researcher's Mark (Creeping Tracker, Screamer) and the marking part of Toxic Shot (Toxic Gargoyle, Contaminated Gargoyle)
--- Enemies hit by an attack (including retaliation) become "prey" for 3 rounds. Parameters: val = chance (default 100), addInfo.ranged = only when shooting.

function Script:onAfterAttack(server, battle, unit, other, payload)
	if not unit:isAlive() then return end
	if self.ranged and not payload.ranged then return end
	local any = false
	for _, e in ipairs(X.hitTargets(unit, payload)) do
		if battle:isHostile(unit, e.unit) and X.roll(server, battle, unit, self.val or 100) then
			X.markPrey(server, battle, unit, e.unit, 3)
			any = true
		end
	end
	if any and server:describeChanges() then server:refreshBattleUnits(battle) end   -- refresh after deferred animations
end

return Script
