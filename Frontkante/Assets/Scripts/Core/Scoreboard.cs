namespace Frontkante.Core
{
    public enum Team { Blau = 0, Rot = 1 }

    /// <summary>Teamwertung für das Gefecht auf der Testkarte: wer zuerst das Ziel erreicht, gewinnt.</summary>
    public sealed class Scoreboard
    {
        public readonly int Target;
        readonly int[] kills = new int[2];

        public Scoreboard(int target) { Target = target; }

        public int Kills(Team team) => kills[(int)team];

        public Team? Winner
        {
            get
            {
                if (kills[0] >= Target) return Team.Blau;
                if (kills[1] >= Target) return Team.Rot;
                return null;
            }
        }

        public void AddKill(Team killer)
        {
            if (Winner == null) kills[(int)killer]++;
        }

        public void Reset() { kills[0] = 0; kills[1] = 0; }
    }
}
