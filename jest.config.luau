-- Config for jest-roblox (https://github.com/christopher-buss/jest-roblox-cli).
-- Keep this file to plain values only, so it loads without extra tools.
return {
	rojoProject = "test.project.json",
	placeFile = "build/test.rbxl",
	jestPath = "ReplicatedStorage/DevPackages/Jest",
	-- One Open Cloud task runs every test. Roblox stops a task after 5 minutes.
	timeout = 240000,
	-- How long the specs may take inside that task, loading them included. The default, 60 s, is too short (docs/CI.md).
	test = {
		projectTimeout = 180000,
		-- Runs before every spec file: makes most expect() calls about seven times faster (docs/CI.md).
		setupFilesAfterEnv = { "./tests/setup/FastExpect.luau" },
	},
}
