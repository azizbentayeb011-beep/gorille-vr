using BepInEx.Configuration;
using GorillaModPack.Game;
using UnityEngine;

namespace GorillaModPack.Mods
{
    internal sealed class Context
    {
        public readonly Rig Rig = new Rig();
        public readonly Pad Pad = new Pad();
        public Settings Settings;

        /// <summary>True on the frame a controller button or its keyboard key goes down.</summary>
        public bool Pressed(ConfigEntry<PadButton> button, ConfigEntry<KeyCode> key) =>
            Pad.Pressed(button.Value) || BepInEx.UnityInput.Current.GetKeyDown(key.Value);
    }

    internal abstract class Mod
    {
        protected Mod(string name, string hint) { Name = name; Hint = hint; }

        public readonly string Name, Hint;
        public ConfigEntry<KeyCode> Key;
        public bool Enabled { get; private set; }
        public virtual bool Available => true;

        public void Set(bool on)
        {
            if (on == Enabled || (on && !Available)) return;
            Enabled = on;
            Changed();
        }

        protected virtual void Changed() { }

        /// <summary>Every frame while enabled and the menu is closed. Read button presses here.</summary>
        public virtual void Tick(Context c) { }

        /// <summary>Every physics step while enabled.</summary>
        public virtual void Physics(Context c) { }
    }
}
