local Base = require("battleEvent/battleEvent")
local Script = setmetatable({}, {__index = Base})
Script.__index = Script

--- Heroes VII 7.5 Xel: effect of Vital Regeneration (Swamp Demon)
--- The regeneration itself is the engine's HP_REGENERATION; here only the 7.5 FX_Wyvern.PS_WyvernRegeneration (h75Regen) is played at round start when the top creature is wounded.

function Script:onRoundStart(server, battle, unit, other, payload)
	if not unit:isAlive() or unit:isGhost() then return end
	if unit:getFirstHPleft() >= unit:getMaxHealth() then return end
	if server:describeChanges() then
		server:showBattleAnimation(battle, { { unit = unit } }, "h75/fx/h75Regen", "", 1.0, true)
		server:refreshBattleUnits(battle)
	end
end

return Script
