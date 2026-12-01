--!strict

--// Services //

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--// Packages //

local Packages = ReplicatedStorage:WaitForChild("Packages")

local Promise = require(Packages:WaitForChild("Promise"))
local Trove = require(Packages:WaitForChild("Trove"))

--// Modules //

local Shared = ReplicatedStorage:WaitForChild("Shared")

--// Dependencies //

local Data = require(Shared:WaitForChild("Data"):WaitForChild("Data")).server

--// Configuration //

local EconomyConfig = require(Shared:WaitForChild("Config"):WaitForChild("EconomyConfig"))

type Currency = EconomyConfig.Currency
type CurrencyConfig = EconomyConfig.CurrencyConfig

--// Types //

-- Call with no args to read, call with a number to write.
type CurrencyValue = (() -> number) & ((number) -> ())

type PlayerCache = {
	Currencies: { [Currency]: CurrencyValue },
}

--// Constants //

const ServiceTrove = Trove.new()

const Cache: { [Player]: PlayerCache } = setmetatable({}, { __mode = "k" }) :: any

-- Players whose data is still loading.
const Pending: { [Player]: any } = setmetatable({}, { __mode = "k" }) :: any

--// State //

local Initialized = false

--// Internal //

-- Invalid arguments are programmer errors, so these assert.
local function ValidateAmount(amount: number, allowZero: boolean?)
	assert(
		typeof(amount) == "number"
			and amount == amount
			and amount < math.huge
			and amount % 1 == 0
			and (if allowZero then amount >= 0 else amount > 0),
		if allowZero
			then "Amount must be a finite non-negative whole number."
			else "Amount must be a finite positive whole number."
	)
end

local function GetConfig(currency: Currency): CurrencyConfig
	const config = EconomyConfig[currency]

	assert(config, `Invalid currency: {currency}`)

	return config
end

local function GetCurrencyValue(player: Player, currency: Currency): CurrencyValue
	GetConfig(currency)

	const playerCache = Cache[player]

	assert(playerCache, `Economy data not ready for {player.Name}. Use WaitForPlayer first.`)

	const currencyValue = playerCache.Currencies[currency]

	assert(currencyValue, `Missing currency accessor for {currency}`)

	return currencyValue
end

local function InitializePlayer(player: Player)
	if Cache[player] then
		return Promise.resolve()
	end

	if Pending[player] then
		return Pending[player]
	end

	const promise = Promise.defer(function()
		const data = Data.Service:waitForData(player)

		-- Player left while we were waiting, so don't create a stale cache.
		if player.Parent == nil then
			return
		end

		assert(data ~= nil, `Data failed to load for {player.Name}`)

		const currencies: { [Currency]: CurrencyValue } = {}

		-- Each currency is a field on the player's data, so read/write that field directly.
		for currency in EconomyConfig do
			currencies[currency] = function(newValue: number?): any
				if newValue == nil then
					return data[currency]
				end

				data[currency] = newValue
				return nil
			end :: any
		end

		Cache[player] = { Currencies = currencies }
	end)

	Pending[player] = promise

	promise:finally(function()
		Pending[player] = nil
	end)

	return promise
end

local function InitializeAndWarn(player: Player)
	return InitializePlayer(player):catch(function(err)
		warn(`[EconomyService] {err}`)
	end)
end

local function CleanupPlayer(player: Player)
	Cache[player] = nil
	Pending[player] = nil
end

--// Service //

local EconomyService = {}

function EconomyService:IsReady(player: Player): boolean
	return Cache[player] ~= nil
end

-- Resolves once the player's economy data is loaded.
function EconomyService:WaitForPlayer(player: Player)
	if Cache[player] then
		return Promise.resolve()
	end

	const pending = Pending[player]

	if pending then
		return pending
	end

	return Promise.reject(`{player.Name} is not tracked by EconomyService.`)
end

function EconomyService:GetBalance(player: Player, currency: Currency): number
	return GetCurrencyValue(player, currency)()
end

function EconomyService:CanAfford(player: Player, currency: Currency, amount: number): boolean
	ValidateAmount(amount)

	return self:GetBalance(player, currency) >= amount
end

-- Returns (success, errorMessage). Expected failures don't throw.
function EconomyService:AddBalance(player: Player, currency: Currency, amount: number): (boolean, string?)
	ValidateAmount(amount)

	const config = GetConfig(currency)
	const currencyValue = GetCurrencyValue(player, currency)
	const newBalance = currencyValue() + amount

	if newBalance > config.MaxBalance then
		return false, "Balance limit exceeded."
	end

	currencyValue(newBalance)

	return true, nil
end

-- Atomic check + subtract, so no separate CanAfford call is needed.
function EconomyService:SubtractBalance(player: Player, currency: Currency, amount: number): (boolean, string?)
	ValidateAmount(amount)

	const config = GetConfig(currency)
	const currencyValue = GetCurrencyValue(player, currency)
	const newBalance = currencyValue() - amount

	if newBalance < 0 and not config.AllowNegative then
		return false, "Insufficient funds."
	end

	currencyValue(newBalance)

	return true, nil
end

function EconomyService:SetBalance(player: Player, currency: Currency, amount: number): (boolean, string?)
	ValidateAmount(amount, true)

	const config = GetConfig(currency)

	if amount > config.MaxBalance then
		return false, "Balance limit exceeded."
	end

	GetCurrencyValue(player, currency)(amount)

	return true, nil
end

function EconomyService:init()
	assert(not Initialized, "EconomyService already initialized.")

	Initialized = true

	const promises: { any } = {}

	for _, player in Players:GetPlayers() do
		table.insert(promises, InitializeAndWarn(player))
	end

	ServiceTrove:Connect(Players.PlayerAdded, function(player)
		InitializeAndWarn(player)
	end)

	const disconnect = Data.Service:addPlayerRemovingCallback(CleanupPlayer)

	ServiceTrove:Add(disconnect)

	-- Resolves once everyone already in the server is loaded.
	return Promise.all(promises)
end

function EconomyService:CleanUp()
	ServiceTrove:Clean()

	for player in Cache do
		CleanupPlayer(player)
	end

	Initialized = false
end

return table.freeze(EconomyService)

--[[
	Usage:
		EconomyService:AddBalance(player, "coins", 500)
		EconomyService:SubtractBalance(player, "coins", 100)

		local balance = EconomyService:GetBalance(player, "coins")

		if EconomyService:CanAfford(player, "coins", 200) then
			EconomyService:SubtractBalance(player, "coins", 200)
		end
]]
