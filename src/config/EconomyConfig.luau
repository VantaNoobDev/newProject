--!strict
--!native

-- Keys are the field names in PlayerData (see data/Data.luau). To add a currency:
-- add the field to the Data template, add it to this type, and add an entry below.
export type Currency = "coins"

export type CurrencyConfig = {
	MaxBalance: number,
	AllowNegative: boolean,
}

const Config: { [Currency]: CurrencyConfig } = {
	coins = {
		MaxBalance = 1_000_000_000,
		AllowNegative = false,
	},
}

return table.freeze(Config)
