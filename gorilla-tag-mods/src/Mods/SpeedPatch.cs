using System;
using System.Reflection;
using HarmonyLib;

namespace GorillaModPack.Mods
{
    /// <summary>
    /// Harmony patch on the game's locomotion update. It raises the two speed values just before the
    /// game reads them and puts them back right after, so nothing leaks when the mod is turned off.
    /// </summary>
    public static class SpeedPatch
    {
        public static bool Active;
        public static float Multiplier = 1.4f;
        private static FieldInfo _maxSpeed, _jump;

        public struct Saved { public bool Changed; public float Max, Jump; }

        /// <summary>Returns false when this game version has no matching method or fields.</summary>
        public static bool Install(Harmony harmony, Type player)
        {
            const BindingFlags flags = BindingFlags.Instance | BindingFlags.Public | BindingFlags.NonPublic;
            MethodInfo update = player?.GetMethod("LateUpdate", flags, null, Type.EmptyTypes, null);
            _maxSpeed = player?.GetField("maxJumpSpeed", flags);
            _jump = player?.GetField("jumpMultiplier", flags);
            if (update == null || _maxSpeed?.FieldType != typeof(float) || _jump?.FieldType != typeof(float)) return false;

            harmony.Patch(update,
                prefix: new HarmonyMethod(typeof(SpeedPatch), nameof(Before)),
                finalizer: new HarmonyMethod(typeof(SpeedPatch), nameof(After)));
            return true;
        }

        private static void Before(object __instance, out Saved __state)
        {
            __state = default;
            if (!Active) return;
            __state.Max = (float)_maxSpeed.GetValue(__instance);
            __state.Jump = (float)_jump.GetValue(__instance);
            __state.Changed = true;
            _maxSpeed.SetValue(__instance, __state.Max * Multiplier);
            _jump.SetValue(__instance, __state.Jump * Multiplier);
        }

        // A finalizer runs even if the game's method throws.
        private static void After(object __instance, Saved __state)
        {
            if (!__state.Changed) return;
            _maxSpeed.SetValue(__instance, __state.Max);
            _jump.SetValue(__instance, __state.Jump);
        }
    }
}
