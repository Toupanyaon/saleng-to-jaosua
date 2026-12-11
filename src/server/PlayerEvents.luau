--!strict
-- Things players do that several services care about ("sell", "load"...), so the service where it
-- happens doesn't have to require everyone who listens.

local listeners: { [string]: { (Player, ...any) -> () } } = {}

local PlayerEvents = {}

function PlayerEvents.on(kind: string, callback: (Player, ...any) -> ())
	listeners[kind] = listeners[kind] or {}
	table.insert(listeners[kind], callback)
end

function PlayerEvents.fire(kind: string, player: Player, ...: any)
	for _, callback in listeners[kind] or {} do
		task.spawn(callback, player, ...)
	end
end

return PlayerEvents
