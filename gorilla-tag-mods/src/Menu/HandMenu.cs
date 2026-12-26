using System.Collections.Generic;
using GorillaModPack.Core;
using GorillaModPack.Game;
using GorillaModPack.Mods;
using UnityEngine;

namespace GorillaModPack.Menu
{
    /// <summary>Panel above the left hand. Poke a row with the right hand, or use the right stick and A.</summary>
    internal sealed class HandMenu
    {
        private const float Width = 0.3f, RowHeight = 0.028f, Spacing = 0.034f;
        private static readonly Color Off = new Color(0.22f, 0.22f, 0.26f), On = new Color(0.1f, 0.55f, 0.25f),
            Missing = new Color(0.45f, 0.12f, 0.12f), Panel = new Color(0.06f, 0.06f, 0.09f);

        private readonly IList<Mod> _mods;
        private readonly PokeTracker _poke;
        private readonly float _top;
        private GameObject _root;
        private Transform _tip;
        private TextMesh _title;
        private Material[] _rows;
        private TextMesh[] _labels;
        private int _selected;

        public bool Open { get; private set; }

        public HandMenu(IList<Mod> mods)
        {
            _mods = mods;
            _top = (mods.Count - 1) * Spacing * 0.5f;
            _poke = new PokeTracker(mods.Count, _top, Spacing, Width * 0.5f, RowHeight * 0.5f, 0.02f);
        }

        public void Toggle()
        {
            Open = !Open;
            if (Open && !_root) Build();
            if (Open) _poke.Arm();
            if (_root) _root.SetActive(Open);
            if (_tip) _tip.gameObject.SetActive(Open);
        }

        /// <summary>Index of the mod the player just pressed, or -1.</summary>
        public int Tick(Context c, bool allowed)
        {
            if (!Open) return -1;
            if (!_root) Build(); // destroyed by something else
            int step = c.Pad.StickStep;
            if (step != 0) _selected = (_selected - step + _mods.Count) % _mods.Count;

            int pressed = c.Pad.Pressed(PadButton.A) ? _selected : -1;
            if (_tip.gameObject.activeSelf)
            {
                Vector3 local = _root.transform.InverseTransformPoint(_tip.position);
                int row = _poke.Update(local.x, local.y, local.z);
                if (row >= 0) pressed = _selected = row;
            }
            Refresh(allowed);
            return pressed;
        }

        private void Refresh(bool allowed)
        {
            _title.text = allowed ? "GORILLA MOD PACK" : "JOIN A MODDED LOBBY";
            for (int i = 0; i < _mods.Count; i++)
            {
                Mod mod = _mods[i];
                Look.SetColor(_rows[i], !mod.Available ? Missing : mod.Enabled ? On : Off);
                _labels[i].text = (i == _selected ? "> " : "  ") + mod.Name + (mod.Available ? "  -  " + mod.Hint : "  (unavailable)");
            }
        }

        /// <summary>Called just before rendering, so the panel does not trail behind the hand.</summary>
        public void Place(Rig rig)
        {
            if (!Open || !_root || !rig.Ready()) return;
            Transform head = rig.Head;
            float scale = rig.Scale;
            Vector3 position = rig.TryHand(0, out Vector3 left, out _)
                ? left + Vector3.up * 0.24f * scale
                : head.position + head.forward * 0.5f * scale;
            Vector3 away = position - head.position;
            if (away.sqrMagnitude < 0.0001f) away = head.forward;
            _root.transform.SetPositionAndRotation(position, Quaternion.LookRotation(away, Vector3.up));
            _root.transform.localScale = Vector3.one * scale;

            bool tracked = rig.TryHand(1, out Vector3 right, out Quaternion rotation);
            _tip.gameObject.SetActive(tracked);
            if (!tracked) return;
            _tip.position = right + rotation * Vector3.forward * 0.08f * scale;
            _tip.localScale = Vector3.one * 0.015f * scale;
        }

        private void Build()
        {
            if (_tip) Object.Destroy(_tip.gameObject);
            _root = new GameObject("ModPack Menu");
            Object.DontDestroyOnLoad(_root);
            _tip = Look.Shape(PrimitiveType.Sphere, "ModPack Pointer", Look.Paint(Color.white), false).transform;
            Object.DontDestroyOnLoad(_tip.gameObject);

            float height = _mods.Count * Spacing + 0.05f;
            Block("Panel", new Vector3(0f, 0.018f, 0.008f), new Vector3(Width + 0.02f, height, 0.004f), Look.Paint(Panel));
            Font font = LoadFont();
            _title = Label(font, new Vector3(0f, _top + Spacing, -0.002f), TextAnchor.MiddleCenter);
            _rows = new Material[_mods.Count];
            _labels = new TextMesh[_mods.Count];
            for (int i = 0; i < _mods.Count; i++)
            {
                float y = _top - i * Spacing;
                _rows[i] = Look.Paint(Off);
                Block("Row", new Vector3(0f, y, 0f), new Vector3(Width, RowHeight, 0.008f), _rows[i]);
                _labels[i] = Label(font, new Vector3(-Width * 0.5f + 0.006f, y, -0.006f), TextAnchor.MiddleLeft);
            }
        }

        private void Block(string name, Vector3 position, Vector3 size, Material material)
        {
            Transform block = Look.Shape(PrimitiveType.Cube, name, material, false).transform;
            block.SetParent(_root.transform, false);
            block.localPosition = position;
            block.localScale = size;
        }

        private TextMesh Label(Font font, Vector3 position, TextAnchor anchor)
        {
            var holder = new GameObject("Label");
            holder.transform.SetParent(_root.transform, false);
            holder.transform.localPosition = position;
            TextMesh text = holder.AddComponent<TextMesh>();
            text.anchor = anchor;
            text.fontSize = 64;
            text.characterSize = 0.0022f;
            text.color = Color.white;
            if (font)
            {
                text.font = font;
                holder.GetComponent<MeshRenderer>().sharedMaterial = font.material;
            }
            return text;
        }

        private static Font LoadFont()
        {
            // The built-in font was renamed between Unity versions, and asking for the wrong one can throw.
            foreach (string name in new[] { "LegacyRuntime.ttf", "Arial.ttf" })
            {
                try
                {
                    Font font = Resources.GetBuiltinResource<Font>(name);
                    if (font) return font;
                }
                catch (System.Exception) { /* try the next name */ }
            }
            return Font.CreateDynamicFontFromOSFont("Arial", 64);
        }

        public void Dispose()
        {
            if (_root) Object.Destroy(_root);
            if (_tip) Object.Destroy(_tip.gameObject);
        }
    }
}
