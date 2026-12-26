using System;
using System.Collections.Generic;
using BepInEx;
using GorillaModPack.Game;
using GorillaModPack.Menu;
using GorillaModPack.Mods;
using HarmonyLib;
using UnityEngine;

namespace GorillaModPack
{
    [BepInPlugin(PluginInfo.GUID, PluginInfo.Name, PluginInfo.Version)]
    public class Plugin : BaseUnityPlugin
    {
        private readonly List<Mod> _mods = new List<Mod>();
        private Context _context;
        private PlatformSpawner _platforms;
        private HandMenu _menu;
        private RoomGate _gate;
        private Harmony _harmony;
        private float _nextGateCheck;
        private bool _allowed;

        private void Awake()
        {
            _harmony = new Harmony(PluginInfo.GUID);
            bool speedPatched = false;
            try { speedPatched = SpeedPatch.Install(_harmony, Rig.PlayerType); }
            catch (Exception e) { Logger.LogError(e); }
            if (!speedPatched) Logger.LogWarning("Speed Boost is unavailable: this game version is different.");
            if (Rig.PlayerType == null) Logger.LogError("Player class not found: the mods cannot run on this game version.");

            _context = new Context { Settings = new Settings(Config) };
            _gate = RoomGate.FromGame();
            _platforms = new PlatformSpawner();
            _mods.AddRange(new Mod[]
            {
                _platforms.Solid, _platforms.Invisible, _platforms.Sticky,
                new Fly(), new SpeedBoost(speedPatched), new LowGravity(), new AirJump(), new Glide(), new Dash(),
            });
            for (int i = 0; i < _mods.Count; i++)
                _mods[i].Key = Config.Bind("Toggle keys", _mods[i].Name, KeyCode.Alpha1 + i);

            _menu = new HandMenu(_mods);
            Application.onBeforeRender += BeforeRender;
            Logger.LogInfo(_mods.Count + " mods loaded. Y or M opens the menu.");
        }

        private void Update()
        {
            if (!_context.Rig.Ready()) return;
            _context.Pad.Poll();

            if (Time.unscaledTime >= _nextGateCheck)
            {
                _nextGateCheck = Time.unscaledTime + 0.25f;
                _allowed = _gate.Allowed();
            }
            if (!_allowed) TurnAllOff();

            bool menuWasOpen = _menu.Open;
            Guard(null, () =>
            {
                if (_context.Pressed(_context.Settings.Menu, _context.Settings.MenuKey)) _menu.Toggle();
                int pressed = _menu.Tick(_context, _allowed);
                for (int i = 0; i < _mods.Count; i++)
                    if (i == pressed || UnityInput.Current.GetKeyDown(_mods[i].Key.Value)) Flip(_mods[i]);
            });

            // While the menu is open its buttons must not also trigger mods.
            if (menuWasOpen || _menu.Open) return;
            foreach (Mod mod in _mods)
                if (mod.Enabled) Guard(mod, () => mod.Tick(_context));
            Guard(_platforms.Solid, () => _platforms.Tick(_context));
        }

        private void FixedUpdate()
        {
            if (!_allowed || !_context.Rig.Ready()) return;
            foreach (Mod mod in _mods)
                if (mod.Enabled && !(_menu.Open && mod is Fly)) Guard(mod, () => mod.Physics(_context));
            Guard(_platforms.Sticky, () => _platforms.Physics(_context));
        }

        private void BeforeRender() => Guard(null, () => _menu.Place(_context.Rig));

        private void Flip(Mod mod)
        {
            if (!_allowed)
            {
                Logger.LogInfo("Mods only work offline or in a modded lobby.");
                return;
            }
            mod.Set(!mod.Enabled);
            Logger.LogInfo(mod.Name + (mod.Enabled ? " ON" : " OFF"));
        }

        private void TurnAllOff()
        {
            foreach (Mod mod in _mods) mod.Set(false);
            _platforms.Clear();
        }

        /// <summary>An error in one mod is logged and turns that mod off. It never reaches the game.</summary>
        private void Guard(Mod mod, Action action)
        {
            try { action(); }
            catch (Exception e)
            {
                Logger.LogError(e);
                if (mod != null) mod.Set(false);
                else if (_menu.Open) _menu.Toggle();
            }
        }

        private void OnDestroy()
        {
            Application.onBeforeRender -= BeforeRender;
            if (_context == null) return;
            TurnAllOff();
            _menu.Dispose();
            _harmony.UnpatchSelf();
        }
    }
}
