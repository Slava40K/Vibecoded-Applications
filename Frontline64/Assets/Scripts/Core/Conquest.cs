using System;

namespace Frontline64.Core
{
    public enum Team { Blau = 0, Rot = 1 }

    /// <summary>Eine Flagge. Control läuft von -1 (ganz Rot) bis +1 (ganz Blau).</summary>
    public sealed class FlagState
    {
        public const float RatePerSoldier = 0.045f;
        public const int MaxAdvantage = 4;

        public float Control { get; private set; }
        public Team? Owner { get; private set; }

        public FlagState(Team? owner = null)
        {
            Owner = owner;
            Control = Rest;
        }

        float Rest => Owner == null ? 0f : Owner == Team.Blau ? 1f : -1f;

        public void Tick(int blue, int red, float dt)
        {
            int advantage = Math.Max(-MaxAdvantage, Math.Min(MaxAdvantage, blue - red));
            if (advantage != 0)
            {
                Control = Math.Max(-1f, Math.Min(1f, Control + advantage * RatePerSoldier * dt));
            }
            else if (blue == 0 && red == 0)
            {
                // Ohne Besetzung kehrt die Flagge langsam in den Ruhezustand zurück
                float step = RatePerSoldier * dt;
                Control += Math.Max(-step, Math.Min(step, Rest - Control));
            }

            // Erst neutralisieren, dann erobern
            if (Owner == Team.Blau && Control <= 0f) Owner = null;
            if (Owner == Team.Rot && Control >= 0f) Owner = null;
            if (Control >= 1f) Owner = Team.Blau;
            if (Control <= -1f) Owner = Team.Rot;
        }
    }

    /// <summary>Tickets: jeder Tod kostet eins, wer weniger Flaggen hält, verliert zusätzlich laufend.</summary>
    public sealed class Tickets
    {
        public const float BleedPerFlag = 0.35f;
        readonly float[] left = new float[2];

        public Tickets(int start) { Reset(start); }

        public void Reset(int start) { left[0] = start; left[1] = start; }

        public int Left(Team team) => (int)Math.Ceiling(left[(int)team]);

        public Team? Winner => left[0] <= 0f ? Team.Rot : left[1] <= 0f ? Team.Blau : (Team?)null;

        void Take(Team team, float amount)
        {
            if (Winner == null) left[(int)team] = Math.Max(0f, left[(int)team] - amount);
        }

        public void Death(Team team) => Take(team, 1f);

        /// <summary>Wiederbelebung gibt das Ticket zurück.</summary>
        public void Revive(Team team)
        {
            if (Winner == null) left[(int)team] += 1f;
        }

        public void Bleed(int blueFlags, int redFlags, float dt)
        {
            int difference = blueFlags - redFlags;
            if (difference > 0) Take(Team.Rot, difference * BleedPerFlag * dt);
            if (difference < 0) Take(Team.Blau, -difference * BleedPerFlag * dt);
        }
    }
}
