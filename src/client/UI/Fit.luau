--!strict
-- Shrinks a panel that would not fit on a small screen. Panels are laid out in pixels, so a
-- phone gets the same panel, only smaller.

local Fit = {}

-- Calls `callback(width, height)` with the screen's usable size, now and whenever it changes.
function Fit.watch(gui: GuiObject, callback: (number, number) -> ())
	local screen = gui:FindFirstAncestorOfClass("ScreenGui")
	if not screen then
		return
	end
	local function update()
		local size = screen.AbsoluteSize
		if size.X > 0 and size.Y > 0 then
			callback(size.X, size.Y)
		end
	end
	screen:GetPropertyChangedSignal("AbsoluteSize"):Connect(update)
	update()
end

-- Keeps a `width` x `height` pixel panel inside the screen, leaving the margins free.
function Fit.inside(panel: GuiObject, width: number, height: number, marginX: number, marginY: number)
	local scale = Instance.new("UIScale")
	scale.Parent = panel
	Fit.watch(panel, function(screenX, screenY)
		scale.Scale = math.clamp(math.min((screenX - marginX) / width, (screenY - marginY) / height), 0.5, 1)
	end)
end

return Fit
