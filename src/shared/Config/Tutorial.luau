--!strict
-- New-player tutorial (phase 5). ENABLED stays false until the tutorial is built, so systems that
-- must wait for it (the daily login popup) know they can show right away.

return {
	ENABLED = false,
	DONE_STEP = 99,
}
