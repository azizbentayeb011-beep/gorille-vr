using System;
using System.Collections;
using System.Reflection;

namespace GorillaModPack.Game
{
    /// <summary>
    /// Mods run offline or in modded gamemodes only. In normal public lobbies they stay off.
    /// If the room state cannot be read, the answer is "not allowed".
    /// </summary>
    public sealed class RoomGate
    {
        private const BindingFlags Any =
            BindingFlags.Public | BindingFlags.NonPublic | BindingFlags.Static | BindingFlags.Instance | BindingFlags.FlattenHierarchy;
        private readonly Type _network, _photon;

        public RoomGate(Type networkSystem, Type photonNetwork)
        {
            _network = networkSystem;
            _photon = photonNetwork;
        }

        public static RoomGate FromGame() => new RoomGate(
            Type.GetType("NetworkSystem, Assembly-CSharp"),
            Type.GetType("Photon.Pun.PhotonNetwork, PhotonUnityNetworking"));

        public bool Allowed()
        {
            try
            {
                object net = _network == null ? null : Read(_network, null, "Instance");
                if (net != null && Read(net.GetType(), net, "InRoom") is bool inRoom)
                {
                    if (!inRoom) return true;
                    if (Read(net.GetType(), net, "GameModeString") is string mode) return IsModded(mode);
                }
                if (_photon != null && Read(_photon, null, "InRoom") is bool inPhotonRoom)
                {
                    if (!inPhotonRoom) return true;
                    object room = Read(_photon, null, "CurrentRoom");
                    var props = room == null ? null : Read(room.GetType(), room, "CustomProperties") as IDictionary;
                    return IsModded(props?["gameMode"] as string);
                }
            }
            catch (Exception) { /* unreadable room state counts as not allowed */ }
            return false;
        }

        public static bool IsModded(string gameMode) =>
            gameMode != null && gameMode.IndexOf("MODDED", StringComparison.OrdinalIgnoreCase) >= 0;

        internal static object Read(Type type, object target, string name)
        {
            PropertyInfo property = type.GetProperty(name, Any);
            if (property != null) return property.GetValue(target);
            return type.GetField(name, Any)?.GetValue(target);
        }
    }
}
