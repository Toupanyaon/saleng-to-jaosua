--!strict
-- Sends game events to Roblox's Creator Analytics (Creator Hub > Analytics). Nothing here may
-- ever break the game, so every call is wrapped.

local AnalyticsService = game:GetService("AnalyticsService")

local CURRENCY = "Cash"

export type Transaction = "Shop" | "Gameplay" | "TimedReward" | "Onboarding" | "IAP"

local Analytics = {}

local function send(callback: () -> ())
	task.spawn(function()
		local ok, err = pcall(callback)
		if not ok then
			warn("[Analytics]", err)
		end
	end)
end

local function economy(
	player: Player,
	flow: Enum.AnalyticsEconomyFlowType,
	amount: number,
	balance: number,
	kind: Transaction,
	sku: string
)
	if amount <= 0 then
		return
	end
	send(function()
		AnalyticsService:LogEconomyEvent(player, flow, CURRENCY, amount, balance, kind, sku)
	end)
end

function Analytics.earned(player: Player, amount: number, balance: number, kind: Transaction, sku: string)
	economy(player, Enum.AnalyticsEconomyFlowType.Source, amount, balance, kind, sku)
end

function Analytics.spent(player: Player, amount: number, balance: number, sku: string)
	economy(player, Enum.AnalyticsEconomyFlowType.Sink, amount, balance, "Shop", sku)
end

-- A tutorial step was finished.
function Analytics.tutorial(player: Player, step: number, name: string)
	send(function()
		AnalyticsService:LogOnboardingFunnelStepEvent(player, step, name)
	end)
end

-- Reached a zone or an empire level.
function Analytics.progress(player: Player, path: string, level: number, name: string)
	send(function()
		AnalyticsService:LogProgressionCompleteEvent(player, path, level, name)
	end)
end

-- One step of a named funnel (the story, R3 S4).
function Analytics.funnel(player: Player, funnel: string, step: number, name: string)
	send(function()
		AnalyticsService:LogFunnelStepEvent(player, funnel, nil, step, name)
	end)
end

function Analytics.custom(player: Player, name: string, value: number?)
	send(function()
		AnalyticsService:LogCustomEvent(player, name, value or 1)
	end)
end

return Analytics
