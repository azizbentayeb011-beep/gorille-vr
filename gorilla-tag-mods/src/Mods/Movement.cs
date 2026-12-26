using GorillaModPack.Game;
using UnityEngine;

namespace GorillaModPack.Mods
{
    internal sealed class Fly : Mod
    {
        public Fly() : base("Fly", "hold A") { }

        public override void Physics(Context c)
        {
            if (c.Pad.Held(c.Settings.Fly.Value) || BepInEx.UnityInput.Current.GetKey(c.Settings.FlyKey.Value))
                c.Rig.Velocity = c.Rig.Head.forward * c.Settings.FlySpeed.Value * c.Rig.Scale;
        }
    }

    internal sealed class SpeedBoost : Mod
    {
        private readonly bool _patched;
        public SpeedBoost(bool patched) : base("Speed Boost", "always on") { _patched = patched; }
        public override bool Available => _patched;
        protected override void Changed() => SpeedPatch.Active = Enabled;
        public override void Tick(Context c) => SpeedPatch.Multiplier = c.Settings.SpeedMultiplier.Value;
    }

    internal sealed class LowGravity : Mod
    {
        public LowGravity() : base("Low Gravity", "always on") { }

        public override void Physics(Context c) =>
            c.Rig.Body.AddForce(-UnityEngine.Physics.gravity * c.Settings.GravityCut.Value, ForceMode.Acceleration);
    }

    internal sealed class AirJump : Mod
    {
        private float _ready;
        public AirJump() : base("Air Jump", "right trigger") { }

        public override void Tick(Context c)
        {
            if (Time.time < _ready || !c.Pressed(c.Settings.AirJump, c.Settings.AirJumpKey)) return;
            _ready = Time.time + 0.4f;
            Vector3 velocity = c.Rig.Velocity;
            velocity.y = Mathf.Max(velocity.y, c.Settings.AirJumpSpeed.Value * c.Rig.Scale);
            c.Rig.Velocity = velocity;
        }
    }

    internal sealed class Glide : Mod
    {
        public Glide() : base("Glide", "slow falling") { }

        public override void Physics(Context c)
        {
            Vector3 velocity = c.Rig.Velocity;
            float limit = -c.Settings.GlideSpeed.Value * c.Rig.Scale;
            if (velocity.y >= limit) return;
            velocity.y = limit;
            c.Rig.Velocity = velocity;
        }
    }

    internal sealed class Dash : Mod
    {
        private float _ready;
        public Dash() : base("Dash", "left trigger") { }

        public override void Tick(Context c)
        {
            if (Time.time < _ready || !c.Pressed(c.Settings.Dash, c.Settings.DashKey)) return;
            _ready = Time.time + 1f;
            c.Rig.Velocity = c.Rig.Head.forward * c.Settings.DashSpeed.Value * c.Rig.Scale;
        }
    }
}
