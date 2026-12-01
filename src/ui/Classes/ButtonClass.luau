--!strict
--!native

const ReplicatedStorage = game:GetService("ReplicatedStorage")

const Packages = ReplicatedStorage:WaitForChild("Packages")

const Signal = require(Packages:WaitForChild("Signal"))

-- Types

type SignalLike<T...> = {
	Connect: (self: SignalLike<T...>, Callback: (T...) -> ()) -> any,
	Once: (self: SignalLike<T...>, Callback: (T...) -> ()) -> any,
	Fire: (self: SignalLike<T...>, T...) -> (),
	Wait: (self: SignalLike<T...>) -> T...,
	Destroy: (self: SignalLike<T...>) -> (),
}

type ButtonEvent = "Activated" | "MouseButton1Click" | "MouseButton2Click" | "MouseEnter" | "MouseLeave"

type ButtonSignals = {
	[string]: SignalLike<...any>,
}

type ButtonConnections = {
	[string]: RBXScriptConnection,
}

type ButtonData = {
	Button: GuiButton,
	Signals: ButtonSignals,
	Connections: ButtonConnections,
	-- Removes the registration automatically when the button Instance is destroyed.
	DestroyingConnection: RBXScriptConnection,
}

type NewButton = {
	Id: string,
	FunctionNames: { [ButtonEvent]: (...any) -> () },
}

-- Private states --

const VALID_EVENTS: { [string]: boolean } = {
	Activated = true,
	MouseButton1Click = true,
	MouseButton2Click = true,
	MouseEnter = true,
	MouseLeave = true,
}

const _buttons: { [string]: ButtonData } = {}

-- Button Class --

const ButtonClass = {}

function ButtonClass.NewButton(button: GuiButton, buttonInformation: NewButton): ButtonSignals
	assert(not _buttons[buttonInformation.Id], `Button already registered: {buttonInformation.Id}`)
	assert(button:IsA("GuiButton"), "Expected a GuiButton")

	-- Validate everything before connecting anything, so a typo can't leave half a button registered.
	for eventName in buttonInformation.FunctionNames do
		assert(VALID_EVENTS[eventName], `Unsupported button event "{eventName}"`)
	end

	const buttonSignals: ButtonSignals = {}
	const buttonConnections: ButtonConnections = {}

	for eventName, callback in buttonInformation.FunctionNames do
		const customSignal = Signal.new() :: SignalLike<...any>
		customSignal:Connect(callback)
		buttonSignals[eventName] = customSignal

		const robloxSignal = (button :: any)[eventName] :: RBXScriptSignal

		buttonConnections[eventName] = robloxSignal:Connect(function(...)
			customSignal:Fire(...)
		end)
	end

	const id = buttonInformation.Id

	_buttons[id] = {
		Button = button,
		Signals = buttonSignals,
		Connections = buttonConnections,
		DestroyingConnection = button.Destroying:Once(function()
			ButtonClass.RemoveButton(id)
		end),
	}

	return buttonSignals
end

function ButtonClass.GetButton(id: string): ButtonData?
	return _buttons[id]
end

function ButtonClass.RemoveButton(id: string): ()
	const buttonData = _buttons[id]

	if not buttonData then
		return
	end

	_buttons[id] = nil

	buttonData.DestroyingConnection:Disconnect()

	for _, connection in buttonData.Connections do
		connection:Disconnect()
	end

	for _, signal in buttonData.Signals do
		signal:Destroy()
	end
end

function ButtonClass.DestroyAll(): ()
	for id in _buttons do
		ButtonClass.RemoveButton(id)
	end
end

return table.freeze(ButtonClass)
