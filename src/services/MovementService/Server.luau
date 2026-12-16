--!strict
--!native

--// Services //
const Players = game:GetService("Players")

--// Packages //
const Promise = require("@game/ReplicatedStorage/Packages/Promise")
const Signal = require("@game/ReplicatedStorage/Packages/Signal")

--// Modules //
const StateMachine = require("@game/ReplicatedStorage/Shared/Modules/StateMachine")
const RateLimiter = require("@game/ReplicatedStorage/Shared/Modules/RateLimiter")
const Network = require("@game/ReplicatedStorage/Network/MovementPackets")
const Utils = require("@game/ReplicatedStorage/Shared/Services/MovementService/MovementServiceUtils")

--// Types //
type StateMachineLike = {
	Start: (self: any, ...any) -> (),
	Transition: (self: any, To: string, ...any) -> boolean,
	Is: (self: any, Target: string) -> boolean,
	Destroy: (self: any) -> (),
}

type PlayerRuntime = {
	SprintStates: StateMachineLike,
	CrouchStates: StateMachineLike,
	DashStates: StateMachineLike,
}

type SignalLike<T...> = {
	Connect: (self: SignalLike<T...>, Callback: (T...) -> ()) -> any,
	Once: (self: SignalLike<T...>, Callback: (T...) -> ()) -> any,
	Fire: (self: SignalLike<T...>, T...) -> (),
	Wait: (self: SignalLike<T...>) -> T...,
}

--// Service //
const Server = {
	SprintStarted = Signal.new() :: SignalLike<Player>,
	SprintEnded = Signal.new() :: SignalLike<Player>,

	CrouchStarted = Signal.new() :: SignalLike<Player>,
	CrouchEnded = Signal.new() :: SignalLike<Player>,

	-- A dash ends on its own after a timeout, so only a start signal is needed. --
	DashStarted = Signal.new() :: SignalLike<Player>,
}

-- One runtime per player. Cleaned up explicitly in removePlayer. --
const _runtimes = {} :: { [Player]: PlayerRuntime }

const _sprintLimiter = RateLimiter.new(Utils.SPRINT_RATE_LIMIT, Utils.SPRINT_RATE_REFILL)
const _crouchLimiter = RateLimiter.new(Utils.CROUCH_RATE_LIMIT, Utils.CROUCH_RATE_REFILL)
const _dashLimiter = RateLimiter.new(Utils.DASH_RATE_LIMIT, Utils.DASH_RATE_REFILL)

--// Private states //
local _initPromise: any = nil

const function createRuntime(Player: Player): PlayerRuntime
	const SprintStates = StateMachine.new({
		Initial = "NoSprint",

		States = {
			NoSprint = {
				Transitions = { "Sprinting" },

				OnEnter = function()
					Server.SprintEnded:Fire(Player)
				end,
			},

			Sprinting = {
				Transitions = { "NoSprint" },

				OnEnter = function()
					Server.SprintStarted:Fire(Player)
				end,
			},
		},
	})

	const CrouchStates = StateMachine.new({
		Initial = "NoCrouch",

		States = {
			NoCrouch = {
				Transitions = { "Crouching" },

				OnEnter = function()
					Server.CrouchEnded:Fire(Player)
				end,
			},

			Crouching = {
				Transitions = { "NoCrouch" },

				OnEnter = function()
					Server.CrouchStarted:Fire(Player)
				end,
			},
		},
	})

	const DashConfig: StateMachine.StateMachineConfig<string> = {
		Initial = "NoDash",

		States = {
			NoDash = {
				Transitions = { "Dashing" },
			},

			Dashing = {
				Transitions = { "NoDash" },

				OnEnter = function()
					Server.DashStarted:Fire(Player)
				end,

				Timeout = {
					Duration = Utils.DASH_DURATION,
					To = "NoDash",
				},
			},
		},
	}
	const DashStates = StateMachine.new(DashConfig)

	SprintStates:Start()
	CrouchStates:Start()
	DashStates:Start()

	return {
		SprintStates = SprintStates,
		CrouchStates = CrouchStates,
		DashStates = DashStates,
	}
end

const function addPlayer(Player: Player)
	if _runtimes[Player] then
		return
	end

	_runtimes[Player] = createRuntime(Player)
end

const function removePlayer(Player: Player)
	const Runtime = _runtimes[Player]

	if Runtime then
		_runtimes[Player] = nil
		Runtime.SprintStates:Destroy()
		Runtime.CrouchStates:Destroy()
		Runtime.DashStates:Destroy()
	end

	_sprintLimiter:Remove(Player)
	_crouchLimiter:Remove(Player)
	_dashLimiter:Remove(Player)
end

const function onSprint(_Data: any, Player: Player?)
	if not Player or not _sprintLimiter:Allow(Player) then
		return
	end

	const Runtime = _runtimes[Player]

	-- Can't sprint while crouching or dashing. --
	if not Runtime or not Runtime.CrouchStates:Is("NoCrouch") or not Runtime.DashStates:Is("NoDash") then
		return
	end

	-- Pressing sprint toggles it. --
	Runtime.SprintStates:Transition(if Runtime.SprintStates:Is("Sprinting") then "NoSprint" else "Sprinting")
end

const function onCrouch(_Data: any, Player: Player?)
	if not Player or not _crouchLimiter:Allow(Player) then
		return
	end

	const Runtime = _runtimes[Player]

	if not Runtime or not Runtime.DashStates:Is("NoDash") then
		return
	end

	-- Crouching cancels sprint and then proceeds. --
	if Runtime.SprintStates:Is("Sprinting") then
		Runtime.SprintStates:Transition("NoSprint")
	end

	Runtime.CrouchStates:Transition(if Runtime.CrouchStates:Is("Crouching") then "NoCrouch" else "Crouching")
end

const function onDash(_Data: any, Player: Player?)
	if not Player or not _dashLimiter:Allow(Player) then
		return
	end

	const Runtime = _runtimes[Player]

	if not Runtime or not Runtime.DashStates:Is("NoDash") then
		return
	end

	-- Dashing cancels sprint and crouch and then proceeds. --
	if Runtime.SprintStates:Is("Sprinting") then
		Runtime.SprintStates:Transition("NoSprint")
	end

	if Runtime.CrouchStates:Is("Crouching") then
		Runtime.CrouchStates:Transition("NoCrouch")
	end

	Runtime.DashStates:Transition("Dashing")
end

function Server.init()
	if _initPromise then
		return _initPromise
	end

	_initPromise = Promise.try(function()
		Network.packets.AttemptSprint.listen(onSprint)
		Network.packets.AttemptCrouch.listen(onCrouch)
		Network.packets.AttemptDash.listen(onDash)

		Players.PlayerAdded:Connect(addPlayer)
		Players.PlayerRemoving:Connect(removePlayer)

		for _, Player in Players:GetPlayers() do
			addPlayer(Player)
		end
	end)

	return _initPromise
end

return table.freeze(Server)
