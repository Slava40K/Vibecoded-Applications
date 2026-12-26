using System.Collections.Generic;
using UnityEngine;
using UnityEngine.AI;
using Frontline64.Core;

namespace Frontline64.Game
{
    /// <summary>Startet sich selbst in jeder Szene und führt das Conquest-Gefecht, es braucht keine Szenendatei.</summary>
    public sealed class Match : MonoBehaviour
    {
        public const int TeamSize = 32;
        public const int SquadSize = 4;
        public const int StartTickets = 500;
        const float RespawnSeconds = 5f;

        public static Match Instance { get; private set; }
        public readonly List<Soldier> Soldiers = new List<Soldier>();
        public readonly List<Vehicle> Vehicles = new List<Vehicle>();
        public readonly Tickets Tickets = new Tickets(StartTickets);
        public readonly List<KillEntry> Feed = new List<KillEntry>();
        public BattleMap Map { get; private set; }
        public PlayerController Player { get; private set; }
        public bool Paused { get; private set; }
        public string KilledBy { get; private set; }

        public struct KillEntry
        {
            public string Killer, Victim;
            public Team KillerTeam;
            public bool Headshot;
            public float Time;
        }

        public struct SpawnOption
        {
            public string Name;
            public Vector3 Position;
        }

        readonly Dictionary<Soldier, BotController> bots = new Dictionary<Soldier, BotController>();
        readonly int[,] squadOrders = new int[2, TeamSize / SquadSize];
        float flagTimer, orderTimer;

        [RuntimeInitializeOnLoadMethod(RuntimeInitializeLoadType.AfterSceneLoad)]
        static void Boot()
        {
            if (Instance == null) new GameObject("Frontline 64").AddComponent<Match>();
        }

        void Awake()
        {
            Instance = this;
            Application.targetFrameRate = 144;
            QualitySettings.shadows = ShadowQuality.Disable;

            var camera = Camera.main;
            if (camera == null)
            {
                camera = new GameObject("Kamera").AddComponent<Camera>();
                camera.tag = "MainCamera";
            }
            if (camera.GetComponent<AudioListener>() == null) camera.gameObject.AddComponent<AudioListener>();
            var sky = new Color(0.62f, 0.72f, 0.82f);
            camera.clearFlags = CameraClearFlags.SolidColor;
            camera.backgroundColor = sky;
            RenderSettings.fog = true;
            RenderSettings.fogMode = FogMode.Linear;
            RenderSettings.fogColor = sky;
            RenderSettings.fogStartDistance = 90f;
            RenderSettings.fogEndDistance = 420f;

            Map = new BattleMap();
            Map.Create();

            foreach (Team team in new[] { Team.Blau, Team.Rot })
            {
                float s = team == Team.Blau ? 1f : -1f;
                var home = Map.Bases[(int)team];
                float yaw = team == Team.Blau ? 0f : 180f;
                Vehicles.Add(Vehicle.Create(VehicleStats.Tank, team, home + new Vector3(-10 * s, 0.1f, 10 * s), yaw));
                Vehicles.Add(Vehicle.Create(VehicleStats.Jeep, team, home + new Vector3(8 * s, 0.1f, 10 * s), yaw));
                Vehicles.Add(Vehicle.Create(VehicleStats.Jeep, team, home + new Vector3(14 * s, 0.1f, 10 * s), yaw));
            }

            var playerObject = new GameObject("Spieler");
            var soldier = playerObject.AddComponent<Soldier>();
            soldier.Init(Team.Blau, "Du", 0, true);
            Player = playerObject.AddComponent<PlayerController>();
            Player.Init(soldier, camera);
            Soldiers.Add(soldier);

            for (int i = 1; i < TeamSize; i++) AddBot(Team.Blau, i);
            for (int i = 0; i < TeamSize; i++) AddBot(Team.Rot, i);
            gameObject.AddComponent<Hud>();
            Restart();
        }

        void AddBot(Team team, int index)
        {
            var bot = new GameObject();
            var soldier = bot.AddComponent<Soldier>();
            soldier.Init(team, team + " " + (index + 1), index / SquadSize, false);
            bot.name = soldier.Callsign;
            soldier.SetClass((ClassKind)(index % 4));
            var controller = bot.AddComponent<BotController>();
            controller.Init(soldier);
            Soldiers.Add(soldier);
            bots.Add(soldier, controller);
        }

        public void Restart()
        {
            Tickets.Reset(StartTickets);
            Feed.Clear();
            foreach (var item in Deployable.All.ToArray()) item.Remove();
            foreach (var projectile in Projectile.Active) Destroy(projectile.gameObject);
            foreach (var soldier in Soldiers)
            {
                if (soldier.Vehicle != null) soldier.Vehicle.Exit();
                soldier.Undeploy();
                soldier.Kills = soldier.Deaths = 0;
                soldier.RespawnIn = soldier.IsPlayer ? 0f : Random.Range(0f, 1.5f);
            }
            foreach (var vehicle in Vehicles) vehicle.ResetToBase();
            foreach (var flag in Map.Flags) flag.State = new FlagState();
            Player.Overview();
            orderTimer = 0f;
            SetPaused(false);
        }

        public void SetPaused(bool paused)
        {
            Paused = paused;
            Time.timeScale = paused ? 0f : 1f;
            UpdateCursor();
        }

        void UpdateCursor()
        {
            bool free = Paused || !Player.Soldier.Deployed;
            Cursor.lockState = free ? CursorLockMode.None : CursorLockMode.Locked;
            Cursor.visible = free;
        }

        // ---------- Einstieg ----------

        public Vector3 BaseSpawn(Team team)
        {
            var home = Map.Bases[(int)team];
            float s = team == Team.Blau ? 1f : -1f;
            return home + new Vector3(Random.Range(-14f, 14f), 0.1f, Random.Range(-6f, 4f) * s);
        }

        static Vector3 Near(Vector3 position, float inner, float outer)
        {
            for (int i = 0; i < 8; i++)
            {
                var direction = Random.insideUnitCircle.normalized * Random.Range(inner, outer);
                var candidate = position + new Vector3(direction.x, 0, direction.y);
                if (NavMesh.SamplePosition(candidate, out var hit, 2f, NavMesh.AllAreas) && hit.position.y < 1f) return hit.position;
            }
            return NavMesh.SamplePosition(position, out var fallback, 8f, NavMesh.AllAreas) ? fallback.position : position;
        }

        /// <summary>Hauptquartier, eigene Flaggen, Einstiegsfunk und Truppmitglieder, die gerade nicht beschossen werden.</summary>
        public List<SpawnOption> SpawnOptions(Soldier soldier)
        {
            var options = new List<SpawnOption> { new SpawnOption { Name = "Hauptquartier", Position = BaseSpawn(soldier.Team) } };
            foreach (var flag in Map.Flags)
                if (flag.State.Owner == soldier.Team)
                    options.Add(new SpawnOption { Name = flag.Letter + " " + flag.Name, Position = flag.Position });
            foreach (var item in Deployable.All)
                if (item.Kind == GadgetKind.Einstiegsfunk && item.Team == soldier.Team && item.Owner.Squad == soldier.Squad)
                    options.Add(new SpawnOption { Name = "Einstiegsfunk", Position = item.transform.position });
            foreach (var mate in Soldiers)
                if (mate != soldier && mate.Team == soldier.Team && mate.Squad == soldier.Squad && mate.OnFoot && Time.time - mate.LastHitTime > 4f)
                    options.Add(new SpawnOption { Name = "Trupp: " + mate.Callsign, Position = mate.transform.position });
            return options;
        }

        public void Deploy(SpawnOption option, ClassKind kind)
        {
            var soldier = Player.Soldier;
            if (soldier.Deployed || soldier.RespawnIn > 0f) return;
            soldier.NextClass = kind;
            Vector3 position = option.Name == "Hauptquartier" ? BaseSpawn(soldier.Team)
                : option.Name.StartsWith("Trupp:") || option.Name == "Einstiegsfunk" ? Near(option.Position, 0.8f, 2f)
                : Near(option.Position, 8f, 14f);
            Player.Spawned(position);
            UpdateCursor();
        }

        void SpawnBot(Soldier soldier)
        {
            var options = SpawnOptions(soldier);
            // Am liebsten möglichst nah am Truppziel
            var order = Order(soldier);
            var best = options[0];
            foreach (var option in options)
                if (Vector3.Distance(option.Position, order) + Random.Range(0f, 30f) < Vector3.Distance(best.Position, order)) best = option;
            var position = best.Name == "Hauptquartier" ? BaseSpawn(soldier.Team) : Near(best.Position, 1f, 10f);
            bots[soldier].Spawned(position);
        }

        // ---------- Tod und Wiederbelebung ----------

        public void OnKill(Soldier killer, Soldier victim, bool headshot)
        {
            if (victim.Vehicle != null) victim.Vehicle.Exit();
            victim.Deaths++;
            if (killer != null && killer != victim) killer.Kills++;
            Tickets.Death(victim.Team);
            var name = killer != null ? killer.Callsign : "—";
            Feed.Add(new KillEntry
            {
                Killer = name, Victim = victim.Callsign, KillerTeam = killer != null ? killer.Team : victim.Team,
                Headshot = headshot, Time = Time.time
            });
            if (Feed.Count > 6) Feed.RemoveAt(0);
            victim.GoDown();
            if (victim.IsPlayer) KilledBy = name;
            else bots[victim].Downed();
        }

        public void Revive(Soldier patient)
        {
            if (!patient.Downed) return;
            patient.Revive();
            patient.Deaths = Mathf.Max(0, patient.Deaths - 1);
            Tickets.Revive(patient.Team);
        }

        public void GiveUp()
        {
            if (Player.Soldier.Downed) Player.Soldier.DownedLeft = 0f;
        }

        // ---------- Truppziele ----------

        /// <summary>Wohin der Trupp dieses Soldaten gerade will.</summary>
        public Vector3 Order(Soldier soldier)
        {
            var player = Player.Soldier;
            if (soldier.Team == player.Team && soldier.Squad == player.Squad && player.Alive) return player.transform.position;
            return Map.Flags[squadOrders[(int)soldier.Team, soldier.Squad]].Position;
        }

        void UpdateOrders()
        {
            for (int t = 0; t < 2; t++)
                for (int squad = 0; squad < TeamSize / SquadSize; squad++)
                {
                    var center = Vector3.zero;
                    int count = 0;
                    foreach (var soldier in Soldiers)
                        if ((int)soldier.Team == t && soldier.Squad == squad && soldier.Alive) { center += soldier.transform.position; count++; }
                    center = count > 0 ? center / count : Map.Bases[t];

                    float best = float.MaxValue;
                    for (int i = 0; i < Map.Flags.Count; i++)
                    {
                        var flag = Map.Flags[i];
                        bool secure = flag.State.Owner == (Team)t && Mathf.Abs(flag.State.Control) > 0.99f;
                        float score = Vector3.Distance(center, flag.Position) + Random.Range(0f, 90f) + (secure ? 200f : 0f);
                        // Laufendes Ziel nicht ständig wechseln
                        if (i == squadOrders[t, squad] && !secure) score -= 60f;
                        if (score < best) { best = score; squadOrders[t, squad] = i; }
                    }
                }
        }

        // ---------- Ablauf ----------

        void Update()
        {
            if (Tickets.Winner != null)
            {
                if (!Paused) SetPaused(true);
                return;
            }
            if (Input.GetKeyDown(KeyCode.Escape)) SetPaused(!Paused);
            if (Paused) return;

            float dt = Time.deltaTime;
            orderTimer -= dt;
            if (orderTimer <= 0f) { orderTimer = 9f; UpdateOrders(); }

            foreach (var soldier in Soldiers)
            {
                if (soldier.Alive) { soldier.TickTimers(dt); continue; }
                if (soldier.Downed)
                {
                    soldier.DownedLeft -= dt;
                    if (soldier.DownedLeft > 0f) continue;
                    soldier.Undeploy();
                    soldier.RespawnIn = RespawnSeconds;
                    if (soldier.IsPlayer) { Player.Overview(); UpdateCursor(); }
                    continue;
                }
                soldier.RespawnIn -= dt;
                if (!soldier.IsPlayer && soldier.RespawnIn <= 0f) SpawnBot(soldier);
            }
            UpdateFlags(dt);
        }

        void UpdateFlags(float dt)
        {
            flagTimer -= dt;
            bool count = flagTimer <= 0f;
            if (count) flagTimer = 0.25f;
            int blueFlags = 0, redFlags = 0;
            foreach (var flag in Map.Flags)
            {
                if (count)
                {
                    flag.BlueInside = flag.RedInside = 0;
                    foreach (var soldier in Soldiers)
                    {
                        if (!soldier.Alive) continue;
                        var delta = soldier.transform.position - flag.Position;
                        if (delta.x * delta.x + delta.z * delta.z > BattleMap.CaptureRadius * BattleMap.CaptureRadius) continue;
                        if (soldier.Team == Team.Blau) flag.BlueInside++; else flag.RedInside++;
                    }
                }
                flag.State.Tick(flag.BlueInside, flag.RedInside, dt);
                if (flag.State.Owner == Team.Blau) blueFlags++;
                if (flag.State.Owner == Team.Rot) redFlags++;

                float control = flag.State.Control;
                var color = Color.white;
                if (control > 0.02f) color = Soldier.TeamColor(Team.Blau);
                if (control < -0.02f) color = Soldier.TeamColor(Team.Rot);
                flag.Cloth.sharedMaterial = Build.Mat(color);
                var position = flag.ClothTransform.localPosition;
                position.y = Mathf.Lerp(2f, 7f, Mathf.Abs(control));
                flag.ClothTransform.localPosition = position;
            }
            Tickets.Bleed(blueFlags, redFlags, dt);
        }

        void OnApplicationFocus(bool focus)
        {
            if (!focus && Player != null && Player.Soldier.Deployed) SetPaused(true);
        }
    }
}
