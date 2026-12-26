using BepInEx.Configuration;
using GorillaModPack.Game;
using UnityEngine;

namespace GorillaModPack
{
    /// <summary>Saved in BepInEx/config/com.gorillamodpack.mods.cfg.</summary>
    internal sealed class Settings
    {
        public readonly ConfigEntry<PadButton> Menu, Spawn, Clear, Fly, AirJump, Dash;
        public readonly ConfigEntry<KeyCode> MenuKey, SpawnKey, ClearKey, FlyKey, AirJumpKey, DashKey;
        public readonly ConfigEntry<int> MaxPlatforms;
        public readonly ConfigEntry<float> PlatformSize, FlySpeed, SpeedMultiplier, GravityCut, AirJumpSpeed, GlideSpeed, DashSpeed;

        public Settings(ConfigFile file)
        {
            Menu = file.Bind("Controller", "Menu", PadButton.Y);
            Spawn = file.Bind("Controller", "SpawnPlatform", PadButton.B);
            Clear = file.Bind("Controller", "ClearPlatforms", PadButton.X);
            Fly = file.Bind("Controller", "Fly", PadButton.A, "Hold to fly.");
            AirJump = file.Bind("Controller", "AirJump", PadButton.RightTrigger);
            Dash = file.Bind("Controller", "Dash", PadButton.LeftTrigger);

            MenuKey = file.Bind("Keyboard", "Menu", KeyCode.M);
            SpawnKey = file.Bind("Keyboard", "SpawnPlatform", KeyCode.P);
            ClearKey = file.Bind("Keyboard", "ClearPlatforms", KeyCode.C);
            FlyKey = file.Bind("Keyboard", "Fly", KeyCode.F, "Hold to fly.");
            AirJumpKey = file.Bind("Keyboard", "AirJump", KeyCode.J);
            DashKey = file.Bind("Keyboard", "Dash", KeyCode.G);

            MaxPlatforms = file.Bind("Values", "MaxPlatforms", 30,
                new ConfigDescription("The oldest platform is removed beyond this.", new AcceptableValueRange<int>(1, 200)));
            PlatformSize = Range(file, "PlatformSize", 0.6f, 0.2f, 3f);
            FlySpeed = Range(file, "FlySpeed", 8f, 1f, 30f);
            SpeedMultiplier = Range(file, "SpeedMultiplier", 1.4f, 1f, 3f);
            GravityCut = Range(file, "GravityCut", 0.6f, 0f, 1f);
            AirJumpSpeed = Range(file, "AirJumpSpeed", 5.5f, 1f, 20f);
            GlideSpeed = Range(file, "GlideSpeed", 1.5f, 0.1f, 10f);
            DashSpeed = Range(file, "DashSpeed", 9f, 1f, 30f);
        }

        private static ConfigEntry<float> Range(ConfigFile file, string name, float value, float min, float max) =>
            file.Bind("Values", name, value, new ConfigDescription("", new AcceptableValueRange<float>(min, max)));
    }
}
