# Gorilla Mod Pack

BepInEx 5 + Harmony mods for Gorilla Tag on PC. Nine toggles on a menu above your left hand.

The mods work **offline or in modded lobbies only**. In any other lobby they switch off by themselves.

## Install

1. Install BepInEx 5 in Gorilla Tag and start the game once.
2. Build with your game folder:

   ```
   dotnet build -c Release -p:GamePath="C:\Program Files (x86)\Steam\steamapps\common\Gorilla Tag"
   ```

   The DLL is copied to `BepInEx/plugins/GorillaModPack`. If the folder is elsewhere, copy
   `bin/Release/netstandard2.1/GorillaModPack.dll` there yourself.

**Using your own template:** copy `src/` into it. If it already has a `PluginInfo` class, delete `src/PluginInfo.cs`.
If it already has a plugin class, replace it with `src/Plugin.cs`.

## Menu

Press **Y** (keyboard **M**) to open or close it. Poke a row with your right hand, or move with the right
stick and press **A**. Keys **1** to **9** toggle mods without the menu. Other mod buttons are paused while it is open.

| Key | Mod | How to use it |
|---|---|---|
| 1 | Platforms | **B** / **P** spawns one where you look, **X** / **C** clears all |
| 2 | Invisible Platforms | Same buttons. Solid but not drawn |
| 3 | Sticky Platforms | Same buttons. Your hand sticks on touch; squeeze that hand's grip to let go |
| 4 | Fly | Hold **A** / **F** |
| 5 | Speed Boost | Always on while enabled |
| 6 | Low Gravity | Always on while enabled |
| 7 | Air Jump | Right trigger / **J** |
| 8 | Glide | Limits falling speed while enabled |
| 9 | Dash | Left trigger / **G** |

Turn on Invisible and Sticky together for platforms that are both. Turning off all three platform mods clears the platforms.
Platforms exist only for you; other players do not see them.

Every button, key and value can be changed in `BepInEx/config/com.gorillamodpack.mods.cfg`.

## Tests

`dotnet run --project tests` checks the logic that does not need the game.
