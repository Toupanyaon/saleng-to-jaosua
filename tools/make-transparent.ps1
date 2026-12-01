# Turns the white background of item pictures transparent, so they sit cleanly on the red UI tiles.
# Flood-fills from the image edges only, so white highlights inside the object stay white.
#
#   powershell -ExecutionPolicy Bypass -File tools/make-transparent.ps1 art/items/raw art/items
#
param(
	[Parameter(Mandatory = $true)][string]$InputDir,
	[Parameter(Mandatory = $true)][string]$OutputDir,
	[int]$Threshold = 232, # a pixel counts as background when R, G and B are all at least this
	[int]$MinRegion = 0    # also clear enclosed white areas at least this many pixels; 0 = 1% of the image
)

Add-Type -AssemblyName System.Drawing
New-Item -ItemType Directory -Force $OutputDir | Out-Null

Get-ChildItem -Path $InputDir -Filter *.png | ForEach-Object {
	$source = [System.Drawing.Bitmap]::FromFile($_.FullName)
	$bmp = New-Object System.Drawing.Bitmap($source.Width, $source.Height, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
	$g = [System.Drawing.Graphics]::FromImage($bmp)
	$g.DrawImage($source, 0, 0, $source.Width, $source.Height)
	$g.Dispose()
	$source.Dispose()

	$w = $bmp.Width
	$h = $bmp.Height
	if ($MinRegion -le 0) { $MinRegion = [math]::Max(1, [math]::Floor($w * $h / 100)) }
	$seen = New-Object 'bool[]' ($w * $h)
	$queue = New-Object System.Collections.Generic.Queue[int]

	# Seed with every edge pixel.
	for ($x = 0; $x -lt $w; $x++) { $queue.Enqueue($x); $queue.Enqueue(($h - 1) * $w + $x) }
	for ($y = 0; $y -lt $h; $y++) { $queue.Enqueue($y * $w); $queue.Enqueue($y * $w + $w - 1) }

	$cleared = 0
	while ($queue.Count -gt 0) {
		$i = $queue.Dequeue()
		if ($seen[$i]) { continue }
		$seen[$i] = $true
		$x = $i % $w
		$y = [math]::Floor($i / $w)
		$c = $bmp.GetPixel($x, $y)
		if ($c.R -lt $Threshold -or $c.G -lt $Threshold -or $c.B -lt $Threshold) { continue }
		$bmp.SetPixel($x, $y, [System.Drawing.Color]::FromArgb(0, 255, 255, 255))
		$cleared++
		if ($x -gt 0) { $queue.Enqueue($i - 1) }
		if ($x -lt $w - 1) { $queue.Enqueue($i + 1) }
		if ($y -gt 0) { $queue.Enqueue($i - $w) }
		if ($y -lt $h - 1) { $queue.Enqueue($i + $w) }
	}

	# Second pass: big white areas fully enclosed by the object (the hole in a necklace) are
	# background too. Small white areas are highlights and stay.
	for ($start = 0; $start -lt $w * $h; $start++) {
		if ($seen[$start]) { continue }
		$sx = $start % $w
		$sy = [math]::Floor($start / $w)
		$sc = $bmp.GetPixel($sx, $sy)
		if ($sc.A -eq 0 -or $sc.R -lt $Threshold -or $sc.G -lt $Threshold -or $sc.B -lt $Threshold) {
			$seen[$start] = $true
			continue
		}
		$region = New-Object System.Collections.Generic.List[int]
		$queue.Enqueue($start)
		while ($queue.Count -gt 0) {
			$i = $queue.Dequeue()
			if ($seen[$i]) { continue }
			$x = $i % $w
			$y = [math]::Floor($i / $w)
			$c = $bmp.GetPixel($x, $y)
			if ($c.R -lt $Threshold -or $c.G -lt $Threshold -or $c.B -lt $Threshold) { continue }
			$seen[$i] = $true
			$region.Add($i)
			if ($x -gt 0) { $queue.Enqueue($i - 1) }
			if ($x -lt $w - 1) { $queue.Enqueue($i + 1) }
			if ($y -gt 0) { $queue.Enqueue($i - $w) }
			if ($y -lt $h - 1) { $queue.Enqueue($i + $w) }
		}
		if ($region.Count -ge $MinRegion) {
			foreach ($i in $region) {
				$bmp.SetPixel($i % $w, [math]::Floor($i / $w), [System.Drawing.Color]::FromArgb(0, 255, 255, 255))
			}
			$cleared += $region.Count
		}
	}

	$out = Join-Path $OutputDir $_.Name
	$bmp.Save($out, [System.Drawing.Imaging.ImageFormat]::Png)
	$bmp.Dispose()
	"{0}: {1:P0} of pixels made transparent" -f $_.Name, ($cleared / ($w * $h))
}
