using System;
using System.Collections;
using System.Runtime.CompilerServices;
using GorillaModPack.Core;
using GorillaModPack.Game;
using GorillaModPack.Mods;
using HarmonyLib;

// Runs without the game: dotnet run --project tests
int failed = 0;
void Check(string name, bool ok) { Console.WriteLine((ok ? "ok    " : "FAIL  ") + name); if (!ok) failed++; }

// Speed patch, against a stand-in for the game's player class
var player = new FakePlayer();
Check("patch installs", SpeedPatch.Install(new Harmony("test"), typeof(FakePlayer)));
player.Run();
Check("off: game sees normal speed", player.SeenMax == 6.5f);
SpeedPatch.Active = true; SpeedPatch.Multiplier = 2f;
player.Run(); player.Run();
Check("on: game sees boosted speed, no build-up", player.SeenMax == 13f);
Check("on: value restored after", player.maxJumpSpeed == 6.5f && player.jumpMultiplier == 1.1f);
player.Throw = true;
try { player.Run(); } catch (InvalidOperationException) { }
Check("value restored even if the game throws", player.maxJumpSpeed == 6.5f);
Check("unknown game version is refused", !SpeedPatch.Install(new Harmony("t2"), typeof(string)) && !SpeedPatch.Install(new Harmony("t3"), null));

// Room gate
bool Net(object net) { FakeNet.Instance = net; return new RoomGate(typeof(FakeNet), null).Allowed(); }
Check("offline allowed", Net(new FakeNet { InRoom = false }));
Check("modded lobby allowed", Net(new FakeNet { InRoom = true, GameModeString = "forestDEFAULTMODDED_CASUAL" }));
Check("public lobby blocked", !Net(new FakeNet { InRoom = true, GameModeString = "forestDEFAULTINFECTION" }));
Check("unreadable state blocked", !new RoomGate(null, null).Allowed() && !Net(new FakeNet { InRoom = true }));
FakePhoton.InRoom = true;
FakePhoton.CurrentRoom = new FakeRoom { CustomProperties = { ["gameMode"] = "MODDED_X" } };
Check("photon fallback modded", new RoomGate(null, typeof(FakePhoton)).Allowed());
FakePhoton.CurrentRoom = new FakeRoom();
Check("photon fallback unknown blocked", !new RoomGate(null, typeof(FakePhoton)).Allowed());

// Sticky hands
var grip = new StickyGrip();
Check("sticks on touch", grip.Update(true, false) && grip.Active == 0);
Check("keeps anchor", !grip.Update(true, false));
Check("newest hand takes over", grip.Update(true, true) && grip.Active == 1);
Check("old hand does not steal back", !grip.Update(true, true) && grip.Active == 1);
Check("falls back to other hand", grip.Update(true, false) && grip.Active == 0);
Check("lets go", grip.Update(false, false) && grip.Active == -1);

// Menu poke: 9 rows
var poke = new PokeTracker(9, 0.136f, 0.034f, 0.15f, 0.014f, 0.02f);
Check("each row is hit once", Array.TrueForAll(new[] { 0, 1, 2, 3, 4, 5, 6, 7, 8 }, i =>
    poke.Update(0, 0.136f - i * 0.034f, 0) == i && poke.Update(0, 0.136f - i * 0.034f, 0) == -1 && poke.Update(0, 0, 0.1f) == -1));
Check("sliding does not press another row", poke.Update(0, 0.136f, 0) == 0 && poke.Update(0, 0.102f, 0) == -1);
poke.Update(0, 0, 1);
Check("outside misses", poke.Update(0.2f, 0, 0) == -1 && poke.Update(0, 0.3f, 0) == -1);
poke.Arm();
Check("finger already inside on open does nothing", poke.Update(0, 0.136f, 0) == -1);

Console.WriteLine(failed == 0 ? "All passed" : failed + " failed");
return failed;

class FakePlayer
{
    public float maxJumpSpeed = 6.5f, jumpMultiplier = 1.1f, SeenMax;
    public bool Throw;
    [MethodImpl(MethodImplOptions.NoInlining)] public void Run() => LateUpdate();
    [MethodImpl(MethodImplOptions.NoInlining)]
    private void LateUpdate() { SeenMax = maxJumpSpeed; if (Throw) throw new InvalidOperationException(); }
}
class FakeNet { public static object Instance; public bool InRoom { get; set; } public string GameModeString { get; set; } }
static class FakePhoton { public static bool InRoom { get; set; } public static FakeRoom CurrentRoom { get; set; } }
class FakeRoom { public Hashtable CustomProperties { get; } = new Hashtable(); }
