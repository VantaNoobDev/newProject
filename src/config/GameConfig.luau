--!strict
--!native

-- Per-game settings. Change these first when you start a new game from this template.
const Config = {
	Economy = table.freeze({
		StartingCoins = 0,
	}),

	Data = table.freeze({
		-- Bump the index when you change the Template in a way that needs a fresh store.
		ProfileStoreIndex = "PlayerData_v1",
		ProfileKeyPrefix = "Player_",
		-- Studio runs use mock data instead of touching the real DataStore.
		UseMockInStudio = true,
	}),
}

return table.freeze(Config)
