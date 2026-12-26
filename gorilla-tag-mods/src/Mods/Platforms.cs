using System.Collections.Generic;
using GorillaModPack.Core;
using GorillaModPack.Game;
using UnityEngine;

namespace GorillaModPack.Mods
{
    /// <summary>One of the three platform toggles. PlatformSpawner does the work and reads which are on.</summary>
    internal sealed class PlatformMod : Mod
    {
        public PlatformMod(string name, string hint) : base(name, hint) { }
    }

    internal sealed class PlatformSpawner
    {
        private const float TouchRange = 0.12f, HoldRange = 0.5f, MaxPull = 8f;

        private sealed class Platform { public GameObject Object; public BoxCollider Collider; public bool Sticky; }

        public readonly PlatformMod Solid = new PlatformMod("Platforms", "B spawn, X clear");
        public readonly PlatformMod Invisible = new PlatformMod("Invisible Platforms", "B spawn, X clear");
        public readonly PlatformMod Sticky = new PlatformMod("Sticky Platforms", "grip = let go");

        private readonly List<Platform> _platforms = new List<Platform>();
        private readonly StickyGrip _grip = new StickyGrip();
        private readonly bool[] _hold = new bool[2];
        private readonly Vector3[] _hands = new Vector3[2];
        private Material _solidPaint, _stickyPaint;
        private Vector3 _anchor;

        public void Tick(Context c)
        {
            bool any = Solid.Enabled || Invisible.Enabled || Sticky.Enabled;
            if (!any)
            {
                Clear();
                return;
            }
            if (c.Pressed(c.Settings.Spawn, c.Settings.SpawnKey)) Spawn(c);
            if (c.Pressed(c.Settings.Clear, c.Settings.ClearKey)) Clear();
        }

        private void Spawn(Context c)
        {
            _platforms.RemoveAll(p => !p.Object); // lost in a scene change
            while (_platforms.Count >= c.Settings.MaxPlatforms.Value)
            {
                Object.Destroy(_platforms[0].Object);
                _platforms.RemoveAt(0);
            }

            bool sticky = Sticky.Enabled;
            if (!_solidPaint) _solidPaint = Look.Paint(new Color(0.25f, 0.6f, 1f));
            if (!_stickyPaint) _stickyPaint = Look.Paint(new Color(0.45f, 1f, 0.3f));

            GameObject platform = Look.Shape(PrimitiveType.Cube, "ModPack Platform", sticky ? _stickyPaint : _solidPaint, true);
            Transform head = c.Rig.Head;
            float scale = c.Rig.Scale, size = c.Settings.PlatformSize.Value * scale;
            // Follows your gaze: look up to build a ladder, look down to catch yourself.
            float distance = 0.6f * scale + size * 0.5f;
            platform.transform.position = head.position + head.forward * distance + Vector3.down * 0.3f * scale;
            platform.transform.rotation = Quaternion.Euler(0f, head.eulerAngles.y, 0f);
            platform.transform.localScale = new Vector3(size, 0.08f * scale, size);
            platform.layer = c.Rig.PlatformLayer;
            platform.GetComponent<Renderer>().enabled = !Invisible.Enabled;
            Object.DontDestroyOnLoad(platform);

            _platforms.Add(new Platform { Object = platform, Collider = platform.GetComponent<BoxCollider>(), Sticky = sticky });
        }

        public void Clear()
        {
            foreach (Platform platform in _platforms)
                if (platform.Object) Object.Destroy(platform.Object);
            _platforms.Clear();
            _grip.Reset();
        }

        /// <summary>Holds the player in place by the hand that is stuck. Runs after the movement mods.</summary>
        public void Physics(Context c)
        {
            if (!Sticky.Enabled)
            {
                _grip.Reset();
                return;
            }
            for (int hand = 0; hand < 2; hand++)
            {
                bool letGo = c.Pad.Held(hand == 0 ? PadButton.LeftGrip : PadButton.RightGrip);
                float range = (_grip.Active == hand ? HoldRange : TouchRange) * c.Rig.Scale;
                _hold[hand] = c.Rig.TryHand(hand, out _hands[hand], out _) && !letGo && NearSticky(_hands[hand], range);
            }
            if (_grip.Update(_hold[0], _hold[1]) && _grip.Active >= 0) _anchor = _hands[_grip.Active];
            if (_grip.Active < 0) return;

            Vector3 pull = (_anchor - _hands[_grip.Active]) / Time.fixedDeltaTime * 0.5f;
            c.Rig.Velocity = Vector3.ClampMagnitude(pull, MaxPull * c.Rig.Scale);
        }

        private bool NearSticky(Vector3 point, float range)
        {
            foreach (Platform platform in _platforms)
                if (platform.Sticky && platform.Collider &&
                    (platform.Collider.ClosestPoint(point) - point).sqrMagnitude <= range * range) return true;
            return false;
        }
    }
}
