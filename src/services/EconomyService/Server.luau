--!strict

--[[
	EconomyService
	--------------
	Server-side currency balances (stored on each player's data).

	Lifecycle (see docs/ARCHITECTURE.md):
		init(bag)   gets its dependency (PlayerDataService) and creates its own state
		start()     starts tracking players as they join, and everyone already in the server
		destroy()   disconnects everything and drops all cached player state

	All state lives on `self`, never in module-level variables, so each ServiceBag gets an independent instance.
]]

--// Services //

local Players = game:GetService("Players")

--// Packages //
local Promise = require("@game/ReplicatedStorage/Packages/Promise")
local Trove = require("@game/ReplicatedStorage/Packages/Trove")

--// Modules //
local EconomyRules = require("@game/ReplicatedStorage/Shared/Modules/EconomyRules")

--// Dependencies //

-- The definition (what that module returns). It is the key for bag:GetService() in init().
local PlayerDataService = require("../PlayerDataService/PlayerDataServiceServer")

--// Configuration //

local EconomyConfig = require("@game/ReplicatedStorage/Shared/Config/EconomyConfig")

type Currency = EconomyConfig.Currency
type CurrencyConfig = EconomyConfig.CurrencyConfig

--// Types //

-- Call with no args to read, call with a number to write.
type CurrencyValue = (() -> number) & ((number) -> ())

type PlayerCache = {
	Currencies: { [Currency]: CurrencyValue },
}

-- Everything this service owns. Set up in init(), released in destroy().
type Fields = {
	PlayerData: any, -- the PlayerDataService instance
	Trove: any,
	Cache: { [Player]: PlayerCache },
	-- Players whose data is still loading.
	Pending: { [Player]: any },
	Destroyed: boolean,
}

--// Internal //

local function GetConfig(currency: Currency): CurrencyConfig
	local config = EconomyConfig[currency]

	assert(config, `Invalid currency: {currency}`)

	return config
end

local _initPromise: any

--// Service //

local EconomyService = {}

type EconomyService = typeof(setmetatable({} :: Fields, { __index = EconomyService }))

function EconomyService.init(self: EconomyService, bag: any)
	if _initPromise then
		return _initPromise
	end

	_initPromise = Promise.new(function(resolve, _reject)
		local playerData = self.PlayerData
		if not playerData then
			playerData = bag:GetService(PlayerDataService)
		end

		self.PlayerData = playerData
		self.Trove = Trove.new()
		self.Cache = setmetatable({}, { __mode = "k" }) :: any
		self.Pending = setmetatable({}, { __mode = "k" }) :: any
		self.Destroyed = false

		resolve()
	end)

	return _initPromise
end

function EconomyService.start(self: EconomyService)
	self.Trove:Connect(Players.PlayerAdded, function(player: Player)
		self:_initializeAndWarn(player)
	end)

	self.Trove:Add(self.PlayerData:OnPlayerRemoving(function(player: Player)
		self:_cleanupPlayer(player)
	end))

	-- Players who joined before start(). Not awaited: one slow data load must not hold up other services.
	-- Use WaitForPlayer to wait for a specific player.
	for _, player in Players:GetPlayers() do
		self:_initializeAndWarn(player)
	end
end

function EconomyService.destroy(self: EconomyService)
	-- Written to be safe even if init() failed halfway, because the bag still calls destroy() in that case.
	self.Destroyed = true

	if self.Trove then
		self.Trove:Clean()
	end

	if self.Pending then
		for _, pending in self.Pending do
			pending:cancel()
		end

		table.clear(self.Pending)
	end

	if self.Cache then
		table.clear(self.Cache)
	end
end

--// Public API //

function EconomyService.IsReady(self: EconomyService, player: Player): boolean
	return self.Cache[player] ~= nil
end

-- Resolves once the player's economy data is loaded.
function EconomyService.WaitForPlayer(self: EconomyService, player: Player)
	if self.Cache[player] then
		return Promise.resolve()
	end

	local pending = self.Pending[player]

	if pending then
		return pending
	end

	return Promise.reject(`{player.Name} is not tracked by EconomyService.`)
end

function EconomyService.GetBalance(self: EconomyService, player: Player, currency: Currency): number
	return self:_getCurrencyValue(player, currency)()
end

function EconomyService.CanAfford(self: EconomyService, player: Player, currency: Currency, amount: number): boolean
	return EconomyRules.CanAfford(self:GetBalance(player, currency), amount)
end

-- Returns (success, errorMessage). Expected failures don't throw.
function EconomyService.AddBalance(
	self: EconomyService,
	player: Player,
	currency: Currency,
	amount: number
): (boolean, string?)
	local currencyValue = self:_getCurrencyValue(player, currency)
	local newBalance, reason = EconomyRules.Add(currencyValue(), amount, GetConfig(currency))

	if newBalance == nil then
		return false, reason
	end

	currencyValue(newBalance)

	return true, nil
end

-- Atomic check + subtract, so no separate CanAfford call is needed.
function EconomyService.SubtractBalance(
	self: EconomyService,
	player: Player,
	currency: Currency,
	amount: number
): (boolean, string?)
	local currencyValue = self:_getCurrencyValue(player, currency)
	local newBalance, reason = EconomyRules.Subtract(currencyValue(), amount, GetConfig(currency))

	if newBalance == nil then
		return false, reason
	end

	currencyValue(newBalance)

	return true, nil
end

function EconomyService.SetBalance(
	self: EconomyService,
	player: Player,
	currency: Currency,
	amount: number
): (boolean, string?)
	local currencyValue = self:_getCurrencyValue(player, currency)
	local newBalance, reason = EconomyRules.Set(amount, GetConfig(currency))

	if newBalance == nil then
		return false, reason
	end

	currencyValue(newBalance)

	return true, nil
end

--// Private //

function EconomyService._getCurrencyValue(self: EconomyService, player: Player, currency: Currency): CurrencyValue
	GetConfig(currency)

	local playerCache = self.Cache[player]

	assert(playerCache, `Economy data not ready for {player.Name}. Use WaitForPlayer first.`)

	local currencyValue = playerCache.Currencies[currency]

	assert(currencyValue, `Missing currency accessor for {currency}`)

	return currencyValue
end

function EconomyService._initializePlayer(self: EconomyService, player: Player)
	if self.Cache[player] then
		return Promise.resolve()
	end

	if self.Pending[player] then
		return self.Pending[player]
	end

	local promise = Promise.defer(function()
		local data = self.PlayerData:WaitForData(player)

		-- The player left, or the service was destroyed, while we were waiting: don't create a stale cache.
		if self.Destroyed or player.Parent == nil then
			return
		end

		assert(data ~= nil, `Data failed to load for {player.Name}`)

		local currencies: { [Currency]: CurrencyValue } = {}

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

		self.Cache[player] = { Currencies = currencies }
	end)

	self.Pending[player] = promise

	promise:finally(function()
		self.Pending[player] = nil
	end)

	return promise
end

function EconomyService._initializeAndWarn(self: EconomyService, player: Player)
	return self:_initializePlayer(player):catch(function(err)
		warn(`[EconomyService] {err}`)
	end)
end

function EconomyService._cleanupPlayer(self: EconomyService, player: Player)
	self.Cache[player] = nil
	self.Pending[player] = nil
end

return table.freeze(EconomyService)

--[[
	Usage (from another service, after getting it in init):
		self.Economy = bag:GetService(EconomyService)

		self.Economy:AddBalance(player, "coins", 500)
		self.Economy:SubtractBalance(player, "coins", 100)

		local balance = self.Economy:GetBalance(player, "coins")

		if self.Economy:CanAfford(player, "coins", 200) then
			self.Economy:SubtractBalance(player, "coins", 200)
		end
]]
