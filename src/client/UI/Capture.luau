--!strict
-- Takes a screenshot with Roblox's own capture system and offers to save it. The game never sees
-- or keeps the picture.

local CaptureService = game:GetService("CaptureService")

local Capture = {}

-- `onDone(ok)` runs once, after Roblox's window closes or if no picture could be taken.
function Capture.take(onDone: (boolean) -> ())
	local service = CaptureService :: any
	local ok = pcall(function()
		service:TakeScreenshotCaptureAsync(function(result, capture)
			if result ~= Enum.ScreenshotCaptureResult.Success then
				onDone(false)
				return
			end
			local prompted = pcall(function()
				service:PromptSaveCapturesToGallery({ capture }, function()
					onDone(true)
				end)
			end)
			if not prompted then
				onDone(false)
			end
		end, { UICaptureMode = Enum.UICaptureMode.All })
	end)
	if not ok then
		onDone(false)
	end
end

return Capture
