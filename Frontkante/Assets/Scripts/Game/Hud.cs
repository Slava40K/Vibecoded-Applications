using UnityEngine;
using Frontkante.Core;

namespace Frontkante.Game
{
    public sealed class Hud : MonoBehaviour
    {
        GUIStyle text;

        void OnGUI()
        {
            var game = Match.Instance;
            var player = game.Player;
            var soldier = player.Soldier;
            float scale = Screen.height / 720f;
            GUI.matrix = Matrix4x4.Scale(new Vector3(scale, scale, 1f));
            float w = Screen.width / scale, h = 720f, cx = w * 0.5f, cy = h * 0.5f;
            if (text == null) text = new GUIStyle(GUI.skin.label) { fontStyle = FontStyle.Bold };

            // Wertung
            Label(new Rect(cx - 220, 10, 160, 34), "BLAU  " + game.Score.Kills(Team.Blau), 24, Soldier.TeamColor(Team.Blau), TextAnchor.MiddleRight);
            Label(new Rect(cx - 50, 10, 100, 34), "bis " + game.Score.Target, 16, Color.white, TextAnchor.MiddleCenter);
            Label(new Rect(cx + 60, 10, 160, 34), game.Score.Kills(Team.Rot) + "  ROT", 24, Soldier.TeamColor(Team.Rot), TextAnchor.MiddleLeft);

            float y = 12;
            foreach (var entry in game.Feed)
            {
                if (Time.time - entry.Time > 6f) continue;
                var line = entry.Killer + (entry.Headshot ? "  ◎  " : "  ▸  ") + entry.Victim;
                Label(new Rect(w - 320, y, 300, 22), line, 15, Soldier.TeamColor(entry.KillerTeam), TextAnchor.MiddleRight);
                y += 22;
            }

            // Verbündete markieren
            var camera = Camera.main;
            foreach (var other in game.Soldiers)
            {
                if (other == soldier || other.Team != soldier.Team || !other.Alive) continue;
                var p = camera.WorldToScreenPoint(other.transform.position + Vector3.up * 2.15f);
                if (p.z <= 0 || p.z > 90) continue;
                Label(new Rect(p.x / scale - 20, (Screen.height - p.y) / scale - 10, 40, 20), "▼", 14,
                    new Color(0.45f, 0.75f, 1f), TextAnchor.MiddleCenter);
            }

            if (soldier.Alive)
            {
                var weapon = soldier.Weapon;
                Label(new Rect(30, h - 70, 300, 40), "✚ " + Mathf.CeilToInt(soldier.Health.Current), 34,
                    soldier.Health.Current > 35 ? Color.white : new Color(1f, 0.4f, 0.3f), TextAnchor.MiddleLeft);
                Label(new Rect(w - 330, h - 92, 300, 22), "STURM  ·  " + weapon.Stats.Name, 15, Color.white, TextAnchor.MiddleRight);
                Label(new Rect(w - 330, h - 70, 300, 40),
                    weapon.Reloading ? "Nachladen …" : weapon.InMagazine + " / " + weapon.Reserve, 34, Color.white, TextAnchor.MiddleRight);

                if (!player.Aiming)
                {
                    Fill(new Rect(cx - 12, cy - 1, 7, 2), Color.white);
                    Fill(new Rect(cx + 5, cy - 1, 7, 2), Color.white);
                    Fill(new Rect(cx - 1, cy - 12, 2, 7), Color.white);
                    Fill(new Rect(cx - 1, cy + 5, 2, 7), Color.white);
                }
                else Fill(new Rect(cx - 1.5f, cy - 1.5f, 3, 3), new Color(1f, 0.3f, 0.2f));

                if (Time.time - player.HitMarkerTime < 0.15f)
                    Label(new Rect(cx - 20, cy - 20, 40, 40), "✕", 28,
                        player.HitMarkerKill ? new Color(1f, 0.3f, 0.2f) : Color.white, TextAnchor.MiddleCenter);

                float hurt = 1f - (Time.time - soldier.LastHitTime) / 0.8f;
                if (hurt > 0f)
                {
                    var red = new Color(0.8f, 0.05f, 0.02f, 0.45f * hurt);
                    // Balken auf der Seite, aus der der Treffer kam
                    var local = soldier.transform.InverseTransformPoint(soldier.LastHitFrom);
                    if (Mathf.Abs(local.x) > Mathf.Abs(local.z))
                        Fill(new Rect(local.x > 0 ? w - 40 : 0, 0, 40, h), red);
                    else
                        Fill(new Rect(0, local.z > 0 ? 0 : h - 40, w, 40), red);
                }
            }
            else if (game.Score.Winner == null)
            {
                Label(new Rect(0, cy - 60, w, 40), "Ausgeschaltet von " + game.KilledBy, 26, Color.white, TextAnchor.MiddleCenter);
                Label(new Rect(0, cy - 15, w, 30), "Wiedereinstieg in " + Mathf.CeilToInt(soldier.RespawnIn), 20, Color.white, TextAnchor.MiddleCenter);
            }

            if (game.Paused) Menu(w, h);
        }

        void Menu(float w, float h)
        {
            var game = Match.Instance;
            float cx = w * 0.5f;
            Fill(new Rect(0, 0, w, h), new Color(0, 0, 0, 0.6f));
            var winner = game.Score.Winner;
            string title = winner == null ? "FRONTKANTE" : winner == Team.Blau ? "SIEG" : "NIEDERLAGE";
            Label(new Rect(0, 150, w, 60), title, 46, Color.white, TextAnchor.MiddleCenter);
            Label(new Rect(0, 220, w, 80),
                "WASD laufen · Shift sprinten · Leertaste springen · Strg/C ducken\nLinke Maus schießen · Rechte Maus zielen · R nachladen · Esc Pause",
                17, Color.white, TextAnchor.MiddleCenter);
            if (winner == null && GUI.Button(new Rect(cx - 110, 330, 220, 40), "Weiter")) game.SetPaused(false);
            if (GUI.Button(new Rect(cx - 110, 380, 220, 40), "Neues Gefecht")) game.Restart();
            if (GUI.Button(new Rect(cx - 110, 430, 220, 40), "Beenden")) Application.Quit();
        }

        void Label(Rect rect, string content, int size, Color color, TextAnchor anchor)
        {
            text.fontSize = size;
            text.alignment = anchor;
            text.normal.textColor = new Color(0, 0, 0, 0.7f);
            GUI.Label(new Rect(rect.x + 1.5f, rect.y + 1.5f, rect.width, rect.height), content, text);
            text.normal.textColor = color;
            GUI.Label(rect, content, text);
        }

        static void Fill(Rect rect, Color color)
        {
            var previous = GUI.color;
            GUI.color = color;
            GUI.DrawTexture(rect, Texture2D.whiteTexture);
            GUI.color = previous;
        }
    }
}
