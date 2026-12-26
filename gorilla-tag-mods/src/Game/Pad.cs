using System;
using System.Collections.Generic;
using System.Reflection;
using UnityEngine;
using UnityEngine.XR;

namespace GorillaModPack.Game
{
    public enum PadButton { None, A, B, X, Y, LeftTrigger, RightTrigger, LeftGrip, RightGrip }

    /// <summary>Controller buttons, read from Unity XR and from the game's own input poller.</summary>
    internal sealed class Pad
    {
        private const float Threshold = 0.6f;
        private static readonly int Count = Enum.GetValues(typeof(PadButton)).Length;
        private static readonly Dictionary<PadButton, string> PollerFields = new Dictionary<PadButton, string>
        {
            { PadButton.A, "rightControllerPrimaryButton" }, { PadButton.B, "rightControllerSecondaryButton" },
            { PadButton.X, "leftControllerPrimaryButton" }, { PadButton.Y, "leftControllerSecondaryButton" },
            { PadButton.LeftTrigger, "leftControllerIndexFloat" }, { PadButton.RightTrigger, "rightControllerIndexFloat" },
            { PadButton.LeftGrip, "leftControllerGripFloat" }, { PadButton.RightGrip, "rightControllerGripFloat" },
        };

        private readonly Type _pollerType = Type.GetType("ControllerInputPoller, Assembly-CSharp");
        private readonly FieldInfo[] _fields = new FieldInfo[Count];
        private bool[] _now = new bool[Count], _before = new bool[Count];
        private int _stick, _lastStick;

        public Pad()
        {
            foreach (KeyValuePair<PadButton, string> pair in PollerFields)
                _fields[(int)pair.Key] = _pollerType?.GetField(pair.Value,
                    BindingFlags.Public | BindingFlags.NonPublic | BindingFlags.Instance);
        }

        public bool Held(PadButton button) => _now[(int)button];
        public bool Pressed(PadButton button) => _now[(int)button] && !_before[(int)button];

        /// <summary>+1 or -1 on the frame the right stick is pushed up or down.</summary>
        public int StickStep => _stick != _lastStick ? _stick : 0;

        public void Poll()
        {
            bool[] swap = _before;
            _before = _now;
            _now = swap;

            var poller = _pollerType == null ? null : RoomGate.Read(_pollerType, null, "instance") as UnityEngine.Object;
            InputDevice left = InputDevices.GetDeviceAtXRNode(XRNode.LeftHand);
            InputDevice right = InputDevices.GetDeviceAtXRNode(XRNode.RightHand);
            Set(PadButton.A, Bool(right, CommonUsages.primaryButton), poller);
            Set(PadButton.B, Bool(right, CommonUsages.secondaryButton), poller);
            Set(PadButton.X, Bool(left, CommonUsages.primaryButton), poller);
            Set(PadButton.Y, Bool(left, CommonUsages.secondaryButton), poller);
            Set(PadButton.LeftTrigger, Axis(left, CommonUsages.trigger), poller);
            Set(PadButton.RightTrigger, Axis(right, CommonUsages.trigger), poller);
            Set(PadButton.LeftGrip, Axis(left, CommonUsages.grip), poller);
            Set(PadButton.RightGrip, Axis(right, CommonUsages.grip), poller);

            _lastStick = _stick;
            right.TryGetFeatureValue(CommonUsages.primary2DAxis, out Vector2 stick);
            _stick = stick.y > 0.7f ? 1 : stick.y < -0.7f ? -1 : 0;
        }

        private void Set(PadButton button, bool xr, UnityEngine.Object poller)
        {
            object value = poller ? _fields[(int)button]?.GetValue(poller) : null;
            _now[(int)button] = xr || (value is bool b && b) || (value is float f && f > Threshold);
        }

        private static bool Bool(InputDevice device, InputFeatureUsage<bool> usage) =>
            device.TryGetFeatureValue(usage, out bool value) && value;

        private static bool Axis(InputDevice device, InputFeatureUsage<float> usage) =>
            device.TryGetFeatureValue(usage, out float value) && value > Threshold;
    }
}
