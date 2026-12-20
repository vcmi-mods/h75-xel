local Base = require("battleEvent/battleEvent")
local X = require("h75-xel:combat/h75XelLib")
local Script = setmetatable({}, {__index = Base})
Script.__index = Script

--- Heroes VII 7.5 Xel: refreshes the countdown displays at each round start (rounds left of Prey, Fear, Acid, Exhaustion), see X.tickShows

function Script:onRoundStart(server, battle, unit, other, payload)
	X.tickShows(server, battle)
	X.syncAll(server, battle)   -- status icons
end

function Script:onBattleStart(server, battle, unit, other, payload) X.syncAll(server, battle) end
function Script:onActionFinished(server, battle, unit, other, payload) X.syncAll(server, battle) end

return Script
