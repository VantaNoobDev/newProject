--!strict
--!native

export type MovementConfig = {
	MaxSpeed: number,
	Acceleration: number,

	MinFov: number,
	MaxFov: number,

	Hotkeys: {
		Sprint: Enum.KeyCode,
		Crouch: Enum.KeyCode,
		Dash: Enum.KeyCode,
	},
}

const Config: MovementConfig = {
	MaxSpeed = 100,
	Acceleration = 10,

	MinFov = 70,
	MaxFov = 90,

	Hotkeys = {
		Sprint = Enum.KeyCode.LeftShift,
		Crouch = Enum.KeyCode.LeftControl,
		Dash = Enum.KeyCode.Q,
	},
}

return table.freeze(Config)
