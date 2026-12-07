--!strict
--!native

--// Dependencies
const RunService = game:GetService("RunService")
const ReplicatedStorage = game:GetService("ReplicatedStorage")

const DataServiceTyped = require(ReplicatedStorage.Packages.DataServiceTyped)
const GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
const Migrations = require(script.Parent.Migrations)

--// Saved-data types
export type PlayerData = {
	schemaVersion: number,
	coins: number,
	inventory: { number },
	statistics: {
		kills: number,
		deaths: number,
	},
}

--// Schema migrations
-- One function per schema change: Steps[1] upgrades saved data from v1 to v2, Steps[2] from v2 to v3, and so on.
-- The current version is #Steps + 1 and is stamped into new profiles through the Template below.
-- To change the saved shape: update PlayerData and Template, then append a step here. Example (v1 -> v2):
--     Steps[1] = function(Data)
--         Data.gold = Data.coins
--         Data.coins = nil
--     end
const Steps: { Migrations.Step } = {}

--// Default profile
const Template: PlayerData = {
	schemaVersion = Migrations.CurrentVersion(Steps),
	coins = GameConfig.Economy.StartingCoins,
	inventory = { 1 }, -- Id 1 is the default box item.
	statistics = {
		kills = 0,
		deaths = 0,
	},
}

const Data = DataServiceTyped({
	template = Template,
	profileStoreIndex = GameConfig.Data.ProfileStoreIndex,
	profileStoreDataPrefix = GameConfig.Data.ProfileKeyPrefix,
	useMock = RunService:IsStudio() and GameConfig.Data.UseMockInStudio,
})

--// Profile migration
if RunService:IsServer() then
	function Data.server.Service:onPlayerInit(Player: Player, PlayerData: PlayerData)
		-- schemaVersion must never be reset here: it is how old saves are told apart from new ones.
		const Ok, Reason = Migrations.Migrate(PlayerData :: any, Steps)

		if not Ok then
			-- Migrate leaves the data untouched on failure. Don't let the player play on (and save over) data
			-- this game version can't read safely.
			warn(`[Data] {Player.Name} ({Player.UserId}): {Reason}`)
			Player:Kick("Your saved data could not be loaded safely. Please rejoin, and contact support if this keeps happening.")
			return
		end

		PlayerData.coins = math.max(0, PlayerData.coins)
		PlayerData.inventory = PlayerData.inventory or {}
		PlayerData.statistics = PlayerData.statistics or table.clone(Template.statistics)
	end
end

return Data
