--!strict
--!native

--[[
	PlayerDataService
	-----------------
	The one place the rest of the server talks to the Data library. Other services depend on this service
	(`bag:GetService(PlayerDataService)` in init) instead of requiring Data directly, so the bag can order them
	and a test or a different data backend only has to replace this one service.
]]

const ReplicatedStorage = game:GetService("ReplicatedStorage")

const Shared = ReplicatedStorage:WaitForChild("Shared")

-- Requiring Data registers its profile callbacks (see Data.luau). That must happen before players join, which it does:
-- the Bootstrapper requires every service module before it calls init on any of them.
const Data = require(Shared:WaitForChild("Data"):WaitForChild("Data")).server

const PlayerDataService = {}

-- Yields until the player's saved data has loaded, then returns it.
function PlayerDataService:WaitForData(Player: Player): any
	return Data.Service:waitForData(Player)
end

-- Calls Callback(player) when a player's data is about to be released. Returns something a Trove can clean up.
function PlayerDataService:OnPlayerRemoving(Callback: (Player: Player) -> ()): any
	return Data.Service:addPlayerRemovingCallback(Callback)
end

return table.freeze(PlayerDataService)
