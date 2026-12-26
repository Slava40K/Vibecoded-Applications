using System.Collections.Generic;
using System.Linq;
using UnityEngine;
using Frontline64.Core;

namespace Frontline64.Game
{
    public sealed class Hud : MonoBehaviour
    {
        GUIStyle text;
        List<Match.SpawnOption> spawns = new List<Match.SpawnOption>();
        int chosenSpawn;
        ClassKind chosenClass = ClassKind.Sturm;
        float refreshIn;
        float w, h, scale;

        static readonly Color Ally = new Color(0.45f, 0.75f, 1f);
        static readonly Color Enemy = new Color(1f, 0.35f, 0.25f);
        static readonly Color Mate = new Color(0.45f, 1f, 0.45f);

        Match Game => Match.Instance;

        void Update()
        {
            var soldier = Game.Player.Soldier;
            if (soldier.Deployed) return;
            refreshIn -= Time.unscaledDeltaTime;
            if (refreshIn > 0f) return;
            refreshIn = 0.5f;
            var selected = chosenSpawn < spawns.Count ? spawns[chosenSpawn].Name : null;
            spawns = Game.SpawnOptions(soldier);
            chosenSpawn = Mathf.Max(0, spawns.FindIndex(o => o.Name == selected));
        }

        void OnGUI()
        {
            if (text == null) text = new GUIStyle(GUI.skin.label) { fontStyle = FontStyle.Bold };
            scale = Screen.height / 720f;
            GUI.matrix = Matrix4x4.Scale(new Vector3(scale, scale, 1f));
            w = Screen.width / scale;
            h = 720f;
            var player = Game.Player;
            var soldier = player.Soldier;

            TopBar();
            KillFeed();
            if (Game.Paused) { Menu(); return; }

            if (!soldier.Deployed) { DeployScreen(); return; }
            WorldMarkers();
            MiniMap(new Rect(14, 14, 200, 200));
            if (soldier.Downed)
            {
                Label(new Rect(0, h * 0.4f, w, 40), "Ausgeschaltet von " + Game.KilledBy, 26, Color.white);
                Label(new Rect(0, h * 0.4f + 45, w, 30), "Ein Sturmsoldat kann dich noch wiederbeleben (" + Mathf.CeilToInt(soldier.DownedLeft) + ")", 18, Color.white);
                Label(new Rect(0, h * 0.4f + 75, w, 30), "Leertaste: aufgeben", 16, Color.white);
            }
            else if (soldier.Vehicle != null) VehicleHud(soldier.Vehicle);
            else SoldierHud(player, soldier);
            DamageBars(soldier);
            CaptureBar(soldier);
            if (Input.GetKey(KeyCode.Tab)) ScoreTable();
        }

        void TopBar()
        {
            float cx = w * 0.5f;
            Label(new Rect(cx - 260, 8, 100, 34), Game.Tickets.Left(Team.Blau).ToString(), 26, Ally, TextAnchor.MiddleRight);
            Label(new Rect(cx + 160, 8, 100, 34), Game.Tickets.Left(Team.Rot).ToString(), 26, Enemy, TextAnchor.MiddleLeft);
            for (int i = 0; i < Game.Map.Flags.Count; i++)
            {
                var flag = Game.Map.Flags[i];
                var rect = new Rect(cx - 147 + i * 60, 10, 46, 30);
                Fill(rect, OwnerColor(flag, 0.8f));
                Label(rect, flag.Letter, 18, Color.white);
                Fill(new Rect(rect.x, rect.yMax + 1, rect.width * Mathf.Abs(flag.State.Control), 3), flag.State.Control > 0 ? Ally : Enemy);
            }
        }

        static Color OwnerColor(Flag flag, float alpha)
        {
            var color = flag.State.Owner == null ? new Color(0.45f, 0.45f, 0.45f) : Soldier.TeamColor(flag.State.Owner.Value);
            color.a = alpha;
            return color;
        }

        void KillFeed()
        {
            float y = 12;
            foreach (var entry in Game.Feed)
            {
                if (Time.time - entry.Time > 6f) continue;
                Label(new Rect(w - 320, y, 300, 20), entry.Killer + (entry.Headshot ? "  ◎  " : "  ▸  ") + entry.Victim, 13,
                    entry.KillerTeam == Team.Blau ? Ally : Enemy, TextAnchor.MiddleRight);
                y += 20;
            }
        }

        void CaptureBar(Soldier soldier)
        {
            if (!soldier.Alive) return;
            foreach (var flag in Game.Map.Flags)
            {
                var delta = soldier.transform.position - flag.Position;
                delta.y = 0;
                if (delta.magnitude > BattleMap.CaptureRadius) continue;
                float cx = w * 0.5f;
                Label(new Rect(cx - 150, 62, 300, 22), flag.Letter + " " + flag.Name + "   " + flag.BlueInside + " : " + flag.RedInside, 16, Color.white);
                Fill(new Rect(cx - 100, 88, 200, 8), new Color(0, 0, 0, 0.6f));
                float control = flag.State.Control;
                Fill(new Rect(control > 0 ? cx : cx + control * 100, 88, Mathf.Abs(control) * 100, 8), control > 0 ? Ally : Enemy);
                Fill(new Rect(cx - 1, 85, 2, 14), Color.white);
            }
        }

        bool Project(Vector3 world, out Vector2 point)
        {
            var p = Game.Player.View.WorldToScreenPoint(world);
            point = new Vector2(p.x / scale, (Screen.height - p.y) / scale);
            return p.z > 0;
        }

        void Marker(Vector3 world, string symbol, int size, Color color)
        {
            if (Project(world, out var p)) Label(new Rect(p.x - 40, p.y - 12, 80, 24), symbol, size, color);
        }

        void WorldMarkers()
        {
            var me = Game.Player.Soldier;
            foreach (var flag in Game.Map.Flags)
            {
                int distance = Mathf.RoundToInt(Vector3.Distance(me.transform.position, flag.Position));
                var color = flag.State.Owner == null ? Color.white : flag.State.Owner == Team.Blau ? Ally : Enemy;
                Marker(flag.Position + Vector3.up * 10f, flag.Letter + "  " + distance + " m", 14, color);
            }
            foreach (var other in Game.Soldiers)
            {
                if (other == me || !other.Deployed || other.Vehicle != null) continue;
                float distance = Vector3.Distance(me.transform.position, other.transform.position);
                if (other.Team == me.Team)
                {
                    if (other.Downed)
                    {
                        if (me.Kit.Kind == ClassKind.Sturm && distance < 40f) Marker(other.transform.position + Vector3.up, "✚", 22, Color.white);
                    }
                    else if (other.Squad == me.Squad) Marker(other.transform.position + Vector3.up * 2.2f, "▼ " + other.Callsign, 12, Mate);
                    else if (distance < 60f) Marker(other.transform.position + Vector3.up * 2.15f, "▼", 12, Ally);
                }
                else if (other.Alive && other.Spotted)
                    Marker(other.transform.position + Vector3.up * 2.2f, "▼", 16, Enemy);
            }
        }

        void SoldierHud(PlayerController player, Soldier soldier)
        {
            float cx = w * 0.5f, cy = h * 0.5f;
            var kit = soldier.Kit;
            Label(new Rect(30, h - 70, 300, 40), "✚ " + Mathf.CeilToInt(soldier.Health.Current), 34,
                soldier.Health.Current > 35 ? Color.white : Enemy, TextAnchor.MiddleLeft);

            var slots = new[]
            {
                kit.Primary.Name, kit.Sidearm.Name, ClassKit.GadgetName(kit.GadgetA) + Count(soldier, kit.GadgetA),
                ClassKit.GadgetName(kit.GadgetB) + Count(soldier, kit.GadgetB)
            };
            for (int i = 0; i < 4; i++)
                Label(new Rect(w - 360, h - 172 + i * 20, 330, 20), slots[i] + "  [" + (i + 1) + "]", 14,
                    soldier.Slot == i ? Color.white : new Color(1, 1, 1, 0.45f), TextAnchor.MiddleRight);
            Label(new Rect(w - 360, h - 90, 330, 20), kit.Name.ToUpperInvariant() + "  ·  Granaten " + soldier.Grenades + "  [G]", 14, Color.white, TextAnchor.MiddleRight);
            if (soldier.Slot < 2)
                Label(new Rect(w - 330, h - 68, 300, 40),
                    soldier.Weapon.Reloading ? "Nachladen …" : soldier.Weapon.InMagazine + " / " + soldier.Weapon.Reserve, 34, Color.white, TextAnchor.MiddleRight);

            if (player.Aiming && soldier.Weapon.Stats.AimFieldOfView < 30f)
            {
                // Zielfernrohr
                float side = (w - h) * 0.5f;
                Fill(new Rect(0, 0, side, h), Color.black);
                Fill(new Rect(w - side, 0, side, h), Color.black);
                Fill(new Rect(cx - 0.75f, 0, 1.5f, h), Color.black);
                Fill(new Rect(side, cy - 0.75f, h, 1.5f), Color.black);
            }
            else if (!player.Aiming)
            {
                Fill(new Rect(cx - 12, cy - 1, 7, 2), Color.white);
                Fill(new Rect(cx + 5, cy - 1, 7, 2), Color.white);
                Fill(new Rect(cx - 1, cy - 12, 2, 7), Color.white);
                Fill(new Rect(cx - 1, cy + 5, 2, 7), Color.white);
            }
            else Fill(new Rect(cx - 1.5f, cy - 1.5f, 3, 3), Enemy);
            HitMarker(player, cx, cy);

            string prompt = null;
            if (player.Nearby != null) prompt = "E: in " + player.Nearby.Stats.Name + " einsteigen";
            else if (kit.Kind == ClassKind.Sturm && Gadgets.DownedAlly(soldier, 2.8f) != null) prompt = "4, dann linke Maus: wiederbeleben";
            else if (soldier.Slot >= 2 && (soldier.Slot == 2 ? kit.GadgetA : kit.GadgetB) == GadgetKind.Sprengladung)
                prompt = "Linke Maus: legen · Rechte Maus: zünden";
            if (prompt != null) Label(new Rect(0, cy + 60, w, 24), prompt, 16, Color.white);
        }

        static string Count(Soldier soldier, GadgetKind gadget) =>
            gadget == GadgetKind.Raketenwerfer ? " (" + soldier.Rockets + ")"
            : gadget == GadgetKind.Sprengladung ? " (" + soldier.Charges + ")" : "";

        void HitMarker(PlayerController player, float cx, float cy)
        {
            if (Time.time - player.HitMarkerTime < 0.15f)
                Label(new Rect(cx - 20, cy - 20, 40, 40), "✕", 28, player.HitMarkerKill ? Enemy : Color.white);
        }

        void VehicleHud(Vehicle vehicle)
        {
            Label(new Rect(30, h - 70, 500, 40), vehicle.Stats.Name + "  " + Mathf.CeilToInt(vehicle.Health), 30, Color.white, TextAnchor.MiddleLeft);
            Label(new Rect(w - 430, h - 70, 400, 40), vehicle.Stats.GunName + "  ·  E: aussteigen", 18, Color.white, TextAnchor.MiddleRight);
            if (Project(vehicle.AimPoint, out var p))
            {
                Fill(new Rect(p.x - 8, p.y - 1, 16, 2), Color.white);
                Fill(new Rect(p.x - 1, p.y - 8, 2, 16), Color.white);
                HitMarker(Game.Player, p.x, p.y);
            }
        }

        void DamageBars(Soldier soldier)
        {
            float hurt = 1f - (Time.time - soldier.LastHitTime) / 0.8f;
            if (hurt <= 0f || !soldier.Alive) return;
            var red = new Color(0.8f, 0.05f, 0.02f, 0.45f * hurt);
            var local = Game.Player.View.transform.InverseTransformPoint(soldier.LastHitFrom);
            if (Mathf.Abs(local.x) > Mathf.Abs(local.z)) Fill(new Rect(local.x > 0 ? w - 36 : 0, 0, 36, h), red);
            else Fill(new Rect(0, local.z > 0 ? 0 : h - 36, w, 36), red);
        }

        static Vector2 ToMap(Rect rect, Vector3 world) =>
            new Vector2(rect.x + (world.x / BattleMap.Half * 0.5f + 0.5f) * rect.width,
                rect.y + (0.5f - world.z / BattleMap.Half * 0.5f) * rect.height);

        static void Dot(Rect rect, Vector3 world, float size, Color color)
        {
            var p = ToMap(rect, world);
            Fill(new Rect(p.x - size * 0.5f, p.y - size * 0.5f, size, size), color);
        }

        void MiniMap(Rect rect)
        {
            var me = Game.Player.Soldier;
            Fill(rect, new Color(0.12f, 0.18f, 0.10f, 0.75f));
            foreach (var node in Game.Map.Nodes) Dot(rect, node, 5, new Color(0.6f, 0.55f, 0.45f));
            foreach (var flag in Game.Map.Flags)
            {
                Dot(rect, flag.Position, 16, OwnerColor(flag, 0.9f));
                var p = ToMap(rect, flag.Position);
                Label(new Rect(p.x - 10, p.y - 10, 20, 20), flag.Letter, 11, Color.white);
            }
            foreach (var vehicle in Game.Vehicles)
                if (!vehicle.Destroyed && (vehicle.Team == me.Team || !vehicle.Occupied))
                    Dot(rect, vehicle.transform.position, 7, vehicle.Occupied ? Ally : new Color(0.8f, 0.8f, 0.8f));
            foreach (var other in Game.Soldiers)
            {
                if (other == me || !other.Alive) continue;
                if (other.Team == me.Team) Dot(rect, other.transform.position, 3, other.Squad == me.Squad ? Mate : Ally);
                else if (other.Spotted) Dot(rect, other.transform.position, 4, Enemy);
            }
            if (me.Deployed)
            {
                Dot(rect, me.transform.position, 6, Color.white);
                var forward = Game.Player.View.transform.forward;
                forward.y = 0;
                Dot(rect, me.transform.position + forward.normalized * 9f, 3, Color.white);
            }
        }

        void DeployScreen()
        {
            var soldier = Game.Player.Soldier;
            Fill(new Rect(0, 56, w, h - 56), new Color(0, 0, 0, 0.45f));
            var map = new Rect(w * 0.5f - 260, 110, 520, 520);
            MiniMap(map);
            Label(new Rect(0, 66, w, 32), "EINSTIEG  ·  Klasse und Einstiegspunkt wählen", 22, Color.white);

            float left = map.x - 290;
            var kit = ClassKit.Of(chosenClass);
            for (int i = 0; i < 4; i++)
            {
                var entry = ClassKit.All[i];
                if (GUI.Button(new Rect(left, 120 + i * 44, 260, 38), (entry.Kind == chosenClass ? "▶ " : "") + entry.Name))
                    chosenClass = entry.Kind;
            }
            Label(new Rect(left - 10, 305, 280, 150),
                kit.Primary.Name + "\n" + kit.Sidearm.Name + "\n" + ClassKit.GadgetName(kit.GadgetA) + "\n" + ClassKit.GadgetName(kit.GadgetB)
                + "\n" + kit.Grenades + "× Granate", 15, Color.white, TextAnchor.UpperLeft);
            Label(new Rect(left - 10, 420, 280, 60), kit.Ability, 14, Mate, TextAnchor.UpperLeft);

            for (int i = 0; i < spawns.Count && i < 11; i++)
            {
                if (GUI.Button(new Rect(map.xMax + 24, 120 + i * 40, 250, 34), (i == chosenSpawn ? "▶ " : "") + spawns[i].Name))
                    chosenSpawn = i;
            }
            if (chosenSpawn < spawns.Count) Dot(map, spawns[chosenSpawn].Position, 9, Color.yellow);

            var button = new Rect(w * 0.5f - 140, 645, 280, 48);
            if (soldier.RespawnIn > 0f)
                Label(button, "Bereit in " + Mathf.CeilToInt(soldier.RespawnIn), 22, Color.white);
            else if (spawns.Count > 0 && (GUI.Button(button, "INS GEFECHT  (Enter)")
                     || (Event.current.type == EventType.KeyDown && Event.current.keyCode == KeyCode.Return)))
                Game.Deploy(spawns[Mathf.Min(chosenSpawn, spawns.Count - 1)], chosenClass);
        }

        void ScoreTable()
        {
            Fill(new Rect(w * 0.5f - 330, 110, 660, 500), new Color(0, 0, 0, 0.8f));
            foreach (Team team in new[] { Team.Blau, Team.Rot })
            {
                float x = w * 0.5f + (team == Team.Blau ? -310 : 20);
                Label(new Rect(x, 120, 290, 24), (team == Team.Blau ? "BLAU" : "ROT") + "   Abschüsse / Tode", 16, team == Team.Blau ? Ally : Enemy);
                var best = Game.Soldiers.Where(s => s.Team == team).OrderByDescending(s => s.Kills).ThenBy(s => s.Deaths).ToList();
                for (int i = 0; i < best.Count && i < 20; i++)
                    Label(new Rect(x, 150 + i * 22, 290, 22), best[i].Callsign + "   " + best[i].Kills + " / " + best[i].Deaths, 14,
                        best[i].IsPlayer ? Mate : Color.white);
            }
        }

        void Menu()
        {
            float cx = w * 0.5f;
            Fill(new Rect(0, 0, w, h), new Color(0, 0, 0, 0.65f));
            var winner = Game.Tickets.Winner;
            string title = winner == null ? "FRONTLINE 64" : winner == Team.Blau ? "SIEG" : "NIEDERLAGE";
            Label(new Rect(0, 100, w, 60), title, 46, Color.white);
            Label(new Rect(0, 170, w, 150),
                "WASD laufen · Shift sprinten · Leertaste springen · Strg/C ducken\n"
                + "Linke Maus schießen · Rechte Maus zielen · R nachladen\n"
                + "1 bis 4 oder Mausrad: Waffen und Gadgets · G Granate · Q Gegner markieren\n"
                + "E Fahrzeug · Tab Wertung · Esc Pause", 17, Color.white);
            if (winner == null && GUI.Button(new Rect(cx - 110, 350, 220, 40), "Weiter")) Game.SetPaused(false);
            if (GUI.Button(new Rect(cx - 110, 400, 220, 40), "Neues Gefecht")) Game.Restart();
            if (GUI.Button(new Rect(cx - 110, 450, 220, 40), "Beenden")) Application.Quit();
        }

        void Label(Rect rect, string content, int size, Color color, TextAnchor anchor = TextAnchor.MiddleCenter)
        {
            text.fontSize = size;
            text.alignment = anchor;
            text.normal.textColor = new Color(0, 0, 0, 0.7f * color.a);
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
