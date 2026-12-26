using System;
using System.Reflection;
using UnityEngine;
using UnityEngine.XR;

namespace GorillaModPack.Game
{
    /// <summary>The local player: rigidbody, head and tracked hands, without a compile-time link to the game.</summary>
    internal sealed class Rig
    {
        public static readonly Type PlayerType =
            Type.GetType("GorillaLocomotion.GTPlayer, Assembly-CSharp") ??
            Type.GetType("GorillaLocomotion.Player, Assembly-CSharp");

        // Unity 6 renamed velocity to linearVelocity; support both.
        private static readonly PropertyInfo VelocityProperty =
            typeof(Rigidbody).GetProperty("linearVelocity") ?? typeof(Rigidbody).GetProperty("velocity");

        private Component _player;
        private Camera _camera;
        private float _nextSearch;

        public Rigidbody Body { get; private set; }
        public Transform Head => _camera.transform;
        public float Scale => Mathf.Max(0.01f, _camera.transform.lossyScale.y);
        public int PlatformLayer { get; private set; }

        public Vector3 Velocity
        {
            get => (Vector3)VelocityProperty.GetValue(Body);
            set => VelocityProperty.SetValue(Body, value);
        }

        /// <summary>False while the player does not exist (loading screens, scene changes).</summary>
        public bool Ready()
        {
            if (_player && Body && _camera) return true;
            if (PlayerType == null || Time.unscaledTime < _nextSearch) return false;
            _nextSearch = Time.unscaledTime + 1f;

            _player = RoomGate.Read(PlayerType, null, "Instance") as Component;
            if (!_player) return false;
            Body = _player.GetComponent<Rigidbody>();
            _camera = _player.GetComponentInChildren<Camera>();
            if (!_camera) _camera = Camera.main;
            PlatformLayer = PickLayer();
            return Body && _camera;
        }

        // Hands only collide with layers in the game's locomotion mask.
        private int PickLayer()
        {
            if (!(RoomGate.Read(PlayerType, _player, "locomotionEnabledLayers") is LayerMask mask)) return 0;
            if (mask.value == 0 || (mask.value & 1) != 0) return 0;
            for (int i = 1; i < 32; i++)
                if ((mask.value & (1 << i)) != 0) return i;
            return 0;
        }

        /// <summary>World pose of a controller, derived from its offset to the headset.</summary>
        public bool TryHand(int hand, out Vector3 position, out Quaternion rotation)
        {
            position = default;
            rotation = Quaternion.identity;
            InputDevice eye = InputDevices.GetDeviceAtXRNode(XRNode.CenterEye);
            InputDevice device = InputDevices.GetDeviceAtXRNode(hand == 0 ? XRNode.LeftHand : XRNode.RightHand);
            if (!eye.TryGetFeatureValue(CommonUsages.centerEyePosition, out Vector3 eyePosition) ||
                !eye.TryGetFeatureValue(CommonUsages.centerEyeRotation, out Quaternion eyeRotation) ||
                !device.TryGetFeatureValue(CommonUsages.devicePosition, out Vector3 handPosition) ||
                !device.TryGetFeatureValue(CommonUsages.deviceRotation, out Quaternion handRotation))
                return false;

            Quaternion toWorld = Head.rotation * Quaternion.Inverse(eyeRotation);
            position = Head.position + toWorld * (handPosition - eyePosition) * Scale;
            rotation = toWorld * handRotation;
            return true;
        }
    }
}
