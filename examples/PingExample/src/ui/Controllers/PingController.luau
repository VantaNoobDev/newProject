--!strict
--!native

-- UI half of the example: press P to ping the server and show the result as a notification.
-- Shows the whole pattern: get a dependency in init(), start behaviour in start(), release it in destroy().

const ReplicatedStorage = game:GetService("ReplicatedStorage")
const UserInputService = game:GetService("UserInputService")

const UI = ReplicatedStorage:WaitForChild("UI")
const Shared = ReplicatedStorage:WaitForChild("Shared")

const Notification = require(UI:WaitForChild("Classes"):WaitForChild("NotificationClass"))

-- The definition (what the module returns). It is the key for bag:GetService().
const PingExampleClient =
	require(Shared:WaitForChild("Services"):WaitForChild("PingExample"):WaitForChild("PingExampleClient"))

type Fields = {
	Pings: any, -- the PingExampleClient instance
	Notifications: any,
	InputConnection: any,
}

const PingController = {}

type PingController = typeof(setmetatable({} :: Fields, { __index = PingController }))

function PingController.init(self: PingController, bag: any)
	-- The bag initialises PingExampleClient first if it hasn't been yet, whatever folder each one is in.
	self.Pings = bag:GetService(PingExampleClient)
	self.Notifications = Notification.new()
end

function PingController.start(self: PingController)
	self.InputConnection = UserInputService.InputBegan:Connect(function(input, processedByGame)
		if processedByGame or input.KeyCode ~= Enum.KeyCode.P then
			return
		end

		self.Pings
			:Ping()
			:andThen(function(count: number)
				self.Notifications:Show({
					Title = "Pong!",
					Message = `The server has answered {count} ping(s) from you.`,
					Type = "Success",
				})
			end)
			:catch(function()
				self.Notifications:Show({
					Title = "Ping failed",
					Message = "No reply from the server.",
					Type = "Error",
				})
			end)
	end)
end

function PingController.destroy(self: PingController)
	-- Safe even if init() or start() never finished: the bag still calls destroy() on a service that failed.
	if self.InputConnection then
		self.InputConnection:Disconnect()
	end

	if self.Notifications then
		self.Notifications:Destroy()
	end
end

return table.freeze(PingController)
