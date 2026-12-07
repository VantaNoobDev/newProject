--!strict
--!native

--[[
	EconomyRules
	------------
	The pure rules behind EconomyService: what counts as a valid amount, and whether a balance change is allowed.
	Nothing here touches players or data, so it can be tested with the plain `luau` CLI.

	Add / Subtract / Set return the new balance, or (nil, reason) when the change is not allowed. Invalid amounts are
	programmer errors, so they assert instead of returning a reason.
]]

export type CurrencyConfig = {
	MaxBalance: number,
	AllowNegative: boolean,
}

const EconomyRules = {}

function EconomyRules.ValidateAmount(Amount: number, AllowZero: boolean?)
	assert(
		type(Amount) == "number"
			and Amount == Amount -- not NaN
			and Amount < math.huge
			and Amount % 1 == 0
			and (if AllowZero then Amount >= 0 else Amount > 0),
		if AllowZero
			then "Amount must be a finite non-negative whole number."
			else "Amount must be a finite positive whole number."
	)
end

function EconomyRules.CanAfford(Balance: number, Amount: number): boolean
	EconomyRules.ValidateAmount(Amount)

	return Balance >= Amount
end

function EconomyRules.Add(Balance: number, Amount: number, Config: CurrencyConfig): (number?, string?)
	EconomyRules.ValidateAmount(Amount)

	const NewBalance = Balance + Amount

	if NewBalance > Config.MaxBalance then
		return nil, "Balance limit exceeded."
	end

	return NewBalance, nil
end

function EconomyRules.Subtract(Balance: number, Amount: number, Config: CurrencyConfig): (number?, string?)
	EconomyRules.ValidateAmount(Amount)

	const NewBalance = Balance - Amount

	if NewBalance < 0 and not Config.AllowNegative then
		return nil, "Insufficient funds."
	end

	return NewBalance, nil
end

function EconomyRules.Set(Amount: number, Config: CurrencyConfig): (number?, string?)
	EconomyRules.ValidateAmount(Amount, true)

	if Amount > Config.MaxBalance then
		return nil, "Balance limit exceeded."
	end

	return Amount, nil
end

return table.freeze(EconomyRules)
