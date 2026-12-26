using System;

namespace GorillaModPack.Core
{
    /// <summary>Turns a fingertip position (menu-local) into single button presses.</summary>
    public sealed class PokeTracker
    {
        private readonly int _rows;
        private readonly float _top, _spacing, _halfWidth, _halfHeight, _depth;
        private bool _inside;

        public PokeTracker(int rows, float top, float spacing, float halfWidth, float halfHeight, float depth)
        {
            _rows = rows; _top = top; _spacing = spacing;
            _halfWidth = halfWidth; _halfHeight = halfHeight; _depth = depth;
        }

        /// <summary>Row pressed this frame, or -1. The finger must leave the panel before it can press again.</summary>
        public int Update(float x, float y, float z)
        {
            if (Math.Abs(z) > _depth * (_inside ? 1.5f : 1f) || Math.Abs(x) > _halfWidth)
            {
                _inside = false;
                return -1;
            }
            if (_inside) return -1;
            int row = (int)Math.Round((_top - y) / _spacing);
            if (row < 0 || row >= _rows || Math.Abs(_top - row * _spacing - y) > _halfHeight) return -1;
            _inside = true;
            return row;
        }

        /// <summary>Call when the menu opens, so a finger already in the panel does not press anything.</summary>
        public void Arm() { _inside = true; }
    }
}
