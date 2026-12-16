--!strict
--!native

const Promise = require("@game/ReplicatedStorage/Packages/Promise")

const ObjectPool = require("@game/ReplicatedStorage/Shared/Modules/ObjectPool")

const MovementService = require("@game/ServerScriptService/Services/MovementService/MovementServiceServer")
const Utils = require("@game/ReplicatedStorage/Shared/Services/MovementService/MovementServiceUtils")

const _template = Instance.new("LinearVelocity")
_template.Name = "DashVelocity"
_template.ForceLimitMode = Enum.ForceLimitMode.Magnitude
_template.ForceLimitsEnabled = true
_template.MaxForce = math.huge
_template.RelativeTo = Enum.ActuatorRelativeTo.World
_template.VelocityConstraintMode = Enum.VelocityConstraintMode.Vector
_template.VectorVelocity = Vector3.zero
_template.Attachment0 = nil
_template.Enabled = false
_template.Visible = false
_template.Parent = nil

const NORMAL_SPEED: number = 16
const SPRINT_SPEED: number = 24
const CROUCH_SPEED: number = 8

local _pool: any = nil

const function createPool()
	if _pool then
		return _pool
	end

	return ObjectPool.new(function()
		return _template:Clone()
	end, function(Instance: LinearVelocity)
		Instance.Enabled = false
		Instance.Parent = nil
	end, function(Instance: LinearVelocity)
		Instance:Destroy()
	end, Utils.CLIENT_POOL_WARM_COUNT)
end

MovementService.SprintStarted:Connect(function(Player)
	local Character = Player.Character
	if not Character then
		return
	end

	local Humanoid = Character:FindFirstChildOfClass("Humanoid")
	if not Humanoid then
		return
	end

	Humanoid.WalkSpeed = SPRINT_SPEED
end)

MovementService.SprintEnded:Connect(function(Player)
	local Character = Player.Character
	if not Character then
		return
	end

	local Humanoid = Character:FindFirstChildOfClass("Humanoid")
	if not Humanoid then
		return
	end

	Humanoid.WalkSpeed = NORMAL_SPEED
end)

MovementService.CrouchStarted:Connect(function(Player)
	local Character = Player.Character
	if not Character then
		return
	end

	local Humanoid = Character:FindFirstChildOfClass("Humanoid")
	if not Humanoid then
		return
	end

	Humanoid.WalkSpeed = CROUCH_SPEED
end)

MovementService.CrouchEnded:Connect(function(Player)
	local Character = Player.Character
	if not Character then
		return
	end

	local Humanoid = Character:FindFirstChildOfClass("Humanoid")
	if not Humanoid then
		return
	end

	Humanoid.WalkSpeed = NORMAL_SPEED
end)

MovementService.DashStarted:Connect(function(Player)
	local Character = Player.Character
	if not Character then
		return
	end

	local Humanoid = Character:FindFirstChildOfClass("Humanoid")
	if not Humanoid then
		return
	end

	local RootPart = Character:FindFirstChild("HumanoidRootPart")
	if not RootPart then
		return
	end

	if not RootPart:FindFirstChild("DashAttachment") then
		local DashAttachment = Instance.new("Attachment")
		DashAttachment.Name = "DashAttachment"
		DashAttachment.Parent = RootPart
	end

	local DashVelocity = _pool:Acquire()
	DashVelocity.Attachment0 = RootPart:FindFirstChild("DashAttachment") :: Attachment
	DashVelocity.Parent = RootPart:FindFirstChild("DashAttachment") :: Attachment
	DashVelocity.VectorVelocity = (RootPart :: BasePart).CFrame.LookVector * 70
	DashVelocity.Enabled = true

	local AlignOrientation = Instance.new("AlignOrientation")
	AlignOrientation.Name = "DashAlignOrientation"
	AlignOrientation.Attachment0 = RootPart:FindFirstChild("DashAttachment") :: Attachment
	AlignOrientation.Attachment1 = RootPart:FindFirstChild("RootRigAttachment") :: Attachment
	AlignOrientation.RigidityEnabled = true
	AlignOrientation.Parent = RootPart:FindFirstChild("DashAttachment") :: Attachment

	task.delay(0.15, function()
		DashVelocity.Enabled = false
		DashVelocity.Parent = nil
		AlignOrientation:Destroy()
		_pool:Release(DashVelocity)
	end)
end)

local _initPromise: any = nil

const Controller = {}

function Controller.init()
	if _initPromise then
		return _initPromise
	end

	_initPromise = Promise.try(function()
		_pool = createPool()
	end)

	return _initPromise
end

return table.freeze(Controller)
