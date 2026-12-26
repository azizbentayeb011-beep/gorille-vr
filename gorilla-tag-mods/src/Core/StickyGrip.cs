namespace GorillaModPack.Core
{
    /// <summary>Decides which hand the player hangs from. 0 = left, 1 = right, -1 = none.</summary>
    public sealed class StickyGrip
    {
        private readonly bool[] _was = new bool[2];
        public int Active { get; private set; } = -1;

        /// <summary>Returns true when the holding hand changed, so a new anchor is needed.</summary>
        public bool Update(bool left, bool right)
        {
            int before = Active;
            bool newLeft = left && !_was[0], newRight = right && !_was[1];
            _was[0] = left;
            _was[1] = right;

            // The newest hand to touch wins: that is what makes hand-over-hand climbing work.
            if (newRight) Active = 1;
            else if (newLeft) Active = 0;
            else if (Active == 0 && !left) Active = right ? 1 : -1;
            else if (Active == 1 && !right) Active = left ? 0 : -1;
            return Active != before;
        }

        public void Reset()
        {
            _was[0] = _was[1] = false;
            Active = -1;
        }
    }
}
