--!strict
--!native

-- UI half of the example: press P to ping the server and show the result as a notification.
-- Lives under UI/Controllers, so Bootstrapper init()s it last, after the client services.

const ReplicatedStorage = game:GetService("ReplicatedStorage")
const UserInputService = game:GetService("UserInputService")

const UI = ReplicatedStorage:WaitForChild("UI")
const Shared = ReplicatedStorage:WaitForChild("Shared")

const Notification = require(UI:WaitForChild("Classes"):WaitForChild("NotificationClass"))
const PingExampleClient =
	require(Shared:WaitForChild("Services"):WaitForChild("PingExample"):WaitForChild("PingExampleClient"))

const PingController = {}

function PingController.init()
	const notifications = Notification.new()

	UserInputService.InputBegan:Connect(function(input, processedByGame)
		if processedByGame or input.KeyCode ~= Enum.KeyCode.P then
			return
		end

		PingExampleClient.Ping()
			:andThen(function(count: number)
				notifications:Show({
					Title = "Pong!",
					Message = `The server has answered {count} ping(s) from you.`,
					Type = "Success",
				})
			end)
			:catch(function()
				notifications:Show({
					Title = "Ping failed",
					Message = "No reply from the server.",
					Type = "Error",
				})
			end)
	end)
end

return table.freeze(PingController)
