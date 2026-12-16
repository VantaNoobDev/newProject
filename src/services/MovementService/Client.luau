--!strict
--!native

const ContextActionService = game:GetService("ContextActionService")

const Promise = require("@game/ReplicatedStorage/Packages/Promise")

const Config = require("@game/ReplicatedStorage/Shared/Config/MovementConfig")
const Network = require("@game/ReplicatedStorage/Network/MovementPackets")

local _initPromise: any = nil

const Client = {}

const function onSprintAction(_: string, InputState: Enum.UserInputState, _: InputObject)
	if InputState == Enum.UserInputState.Begin then
		Network.packets.AttemptSprint.send()
	end
end

const function onCrouchAction(_: string, InputState: Enum.UserInputState, _: InputObject)
	if InputState == Enum.UserInputState.Begin then
		Network.packets.AttemptCrouch.send()
	end
end

const function onDashAction(_: string, InputState: Enum.UserInputState, _: InputObject)
	if InputState == Enum.UserInputState.Begin then
		Network.packets.AttemptDash.send()
	end
end

function Client.init()
	if _initPromise then
		return _initPromise
	end

	_initPromise = Promise.try(function()
		ContextActionService:BindAction("Sprint", onSprintAction, true, Config.Hotkeys.Sprint)
		ContextActionService:BindAction("Crouch", onCrouchAction, true, Config.Hotkeys.Crouch)
		ContextActionService:BindAction("Dash", onDashAction, true, Config.Hotkeys.Dash)

		ContextActionService:SetPosition("Sprint", UDim2.fromScale(0.715, 0.445))
		ContextActionService:SetPosition("Crouch", UDim2.fromScale(0.715, 0.545))
		ContextActionService:SetPosition("Dash", UDim2.fromScale(0.715, 0.645))
	end)

	return _initPromise
end

return Client
