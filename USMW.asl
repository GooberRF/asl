/*
 * U.S. Most Wanted: Nowhere to Hide - LiveSplit Autosplitter
 *
 * The game runs as Engine.exe (launched by MostWanted.exe via "Bin\engine.exe +mod MW").
 * Game state is tracked through console variables in GameDll.dll and the loading
 * screen state in InterfaceDll.dll.
 *
 * Console variable layout (cConsoleVar type 4 - int):
 *   +0x00: vtable pointer
 *   +0x18: value (int, converted from float via ftol)
 *   +0x24: linked external variable pointer
 *
 * Key globals in GameDll.dll (.data section):
 *   0xB1688: cached pointer to "mw_gameEnd" console slot (mission outcome display)
 *            Values: 0=none, 1=Game End, 2=Mission Failed, 3=Mission Succeeded, 4=Game Completed
 *   0xB1584: cached pointer to "cfMapName" console slot (current map name string)
 *
 * Key global in InterfaceDll.dll (.data section):
 *   0x87658: loading screen active flag (1 = loading screen visible, 0 = not)
 */
state("engine")
{
	// mw_gameEnd: GameDll.dll+0xB1688 -> consoleSlot -> +0x18 (int value)
	// Controls the mission result text displayed on screen.
	// 0=none, 1=Game End, 2=Mission Failed, 3=Mission Succeeded, 4=Game Completed
	// Reset to 0 at the start of each new level.
	int gameEnd : "GameDll.dll", 0xB1688, 0x18;

	// Also read as float in case the engine stores it as a raw float
	// (0x3f800000=1.0, 0x40000000=2.0, 0x40400000=3.0, 0x40800000=4.0)
	float gameEndFloat : "GameDll.dll", 0xB1688, 0x18;

	// cfMapName: GameDll.dll+0xB1584 -> consoleSlot -> +0x18 (char*) -> string
	// The current map name. Empty/null when in the main menu.
	string255 mapName : "GameDll.dll", 0xB1584, 0x18, 0x0;

	// Loading screen active flag in InterfaceDll.dll.
	// 1 when the loading screen is being displayed, 0 otherwise.
	int isLoading : "InterfaceDll.dll", 0x87658;
}

startup
{
	Action<string> DebugOutput = (text) => {
		print("[USMW Autosplitter] " + text);
	};
	vars.DebugOutput = DebugOutput;
}

init
{
	vars.DebugOutput("Connected to engine.exe");
	vars.missionEnded = false;
	vars.tickCount = 0;
}

exit
{
	// Pause game time when the process exits (e.g. crash or alt-f4).
	timer.IsGameTimePaused = true;
}

update
{
	// Periodic debug output to verify values are being read
	vars.tickCount++;
	if (vars.tickCount % 300 == 1)
		vars.DebugOutput("Tick " + vars.tickCount +
			" | gameEnd=" + current.gameEnd +
			" | gameEndFloat=" + current.gameEndFloat +
			" | isLoading=" + current.isLoading +
			" | map=" + current.mapName);

	if (current.mapName != old.mapName)
		vars.DebugOutput("Map changed: \"" + old.mapName + "\" -> \"" + current.mapName + "\"");

	if (current.gameEnd != old.gameEnd)
		vars.DebugOutput("gameEnd: " + old.gameEnd + " -> " + current.gameEnd +
			" (float: " + old.gameEndFloat + " -> " + current.gameEndFloat + ")");

	if (current.isLoading != old.isLoading)
		vars.DebugOutput("isLoading: " + old.isLoading + " -> " + current.isLoading);

	// Detect mission end: check both int and float representations.
	// Int: value becomes 1-4. Float: value becomes 1.0-4.0.
	bool gameEndActive = current.gameEnd != 0 || current.gameEndFloat > 0.5f;
	bool gameEndWasActive = old.gameEnd != 0 || old.gameEndFloat > 0.5f;

	if (gameEndActive && !gameEndWasActive)
	{
		vars.missionEnded = true;
		vars.DebugOutput("Mission ended (gameEnd=" + current.gameEnd +
			", float=" + current.gameEndFloat + ")");
	}

	// Clear mission end when load screen disappears (next level starts)
	if (vars.missionEnded && old.isLoading == 1 && current.isLoading == 0)
	{
		vars.missionEnded = false;
		vars.DebugOutput("Mission end cleared (load complete)");
	}
}

start
{
	// Start the timer when the loading screen disappears (level has loaded)
	// and we have a valid, non-cutscene map name.
	if (old.isLoading == 1 && current.isLoading == 0
		&& !String.IsNullOrEmpty(current.mapName)
		&& !current.mapName.Contains("cutscene"))
	{
		vars.DebugOutput("Timer started on map: " + current.mapName);
		return true;
	}
}

split
{
	// Split when a mission result appears (gameEnd transitions from inactive to active).
	bool gameEndActive = current.gameEnd != 0 || current.gameEndFloat > 0.5f;
	bool gameEndWasActive = old.gameEnd != 0 || old.gameEndFloat > 0.5f;

	if (gameEndActive && !gameEndWasActive)
	{
		vars.DebugOutput("Split: gameEnd=" + current.gameEnd +
			" float=" + current.gameEndFloat + " on " + current.mapName);
		return true;
	}
}

isLoading
{
	// Pause game time during:
	// 1. Loading screens (isLoading flag set in InterfaceDll.dll)
	// 2. Any mission result screen (Game End / Mission Failed / Mission Succeeded /
	//    Game Completed) - stays paused through the subsequent loading screen until
	//    the next level actually starts.
	return current.isLoading == 1 || vars.missionEnded;
}
