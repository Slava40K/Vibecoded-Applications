using System.Collections.Generic;
using UnityEngine;
using Frontkante.Core;

namespace Frontkante.Game
{
    /// <summary>Startet sich selbst in jeder Szene und baut das Gefecht auf, es braucht keine Szenendatei.</summary>
    public sealed class Match : MonoBehaviour
    {
        const int TeamSize = 8;
        const float RespawnSeconds = 5f;

        public static Match Instance { get; private set; }
        public readonly List<Soldier> Soldiers = new List<Soldier>();
        public readonly Scoreboard Score = new Scoreboard(75);
        public readonly List<KillEntry> Feed = new List<KillEntry>();
        public TestMap Map { get; private set; }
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

        readonly List<BotController> bots = new List<BotController>();

        [RuntimeInitializeOnLoadMethod(RuntimeInitializeLoadType.AfterSceneLoad)]
        static void Boot()
        {
            if (Instance == null) new GameObject("Frontkante").AddComponent<Match>();
        }

        void Awake()
        {
            Instance = this;
            Application.targetFrameRate = 144;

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
            camera.fieldOfView = 75f;
            RenderSettings.fog = true;
            RenderSettings.fogMode = FogMode.Linear;
            RenderSettings.fogColor = sky;
            RenderSettings.fogStartDistance = 45f;
            RenderSettings.fogEndDistance = 190f;

            Map = new TestMap();
            Map.Create();

            var playerObject = new GameObject("Spieler");
            var soldier = playerObject.AddComponent<Soldier>();
            soldier.Init(Team.Blau, "Du", false);
            Player = playerObject.AddComponent<PlayerController>();
            Player.Init(soldier, camera);
            Soldiers.Add(soldier);
            Player.Spawned(Map.SpawnPoint(Team.Blau));

            for (int i = 1; i < TeamSize; i++) AddBot(Team.Blau, "Blau " + i);
            for (int i = 1; i <= TeamSize; i++) AddBot(Team.Rot, "Rot " + i);
            gameObject.AddComponent<Hud>();
            SetPaused(false);
        }

        void AddBot(Team team, string callsign)
        {
            var bot = new GameObject(callsign);
            bot.transform.position = Map.SpawnPoint(team);
            var soldier = bot.AddComponent<Soldier>();
            soldier.Init(team, callsign, true);
            var controller = bot.AddComponent<BotController>();
            controller.Init(soldier);
            Soldiers.Add(soldier);
            bots.Add(controller);
            controller.Spawned(bot.transform.position);
        }

        public void SetPaused(bool paused)
        {
            Paused = paused;
            Time.timeScale = paused ? 0f : 1f;
            Cursor.lockState = paused ? CursorLockMode.None : CursorLockMode.Locked;
            Cursor.visible = paused;
        }

        public void Restart()
        {
            Score.Reset();
            Feed.Clear();
            Player.Spawned(Map.SpawnPoint(Team.Blau));
            foreach (var bot in bots) bot.Spawned(Map.SpawnPoint(bot.Soldier.Team));
            SetPaused(false);
        }

        public void OnKill(Soldier killer, Soldier victim, bool headshot)
        {
            Score.AddKill(killer.Team);
            Feed.Add(new KillEntry
            {
                Killer = killer.Callsign, Victim = victim.Callsign, KillerTeam = killer.Team,
                Headshot = headshot, Time = Time.time
            });
            if (Feed.Count > 5) Feed.RemoveAt(0);
            if (victim == Player.Soldier) KilledBy = killer.Callsign;
            victim.RespawnIn = RespawnSeconds;
            if (victim != Player.Soldier) victim.gameObject.SetActive(false);
        }

        void Update()
        {
            if (Input.GetKeyDown(KeyCode.Escape) && Score.Winner == null) SetPaused(!Paused);
            if (Score.Winner != null)
            {
                if (!Paused) SetPaused(true);
                return;
            }
            if (Paused) return;

            float dt = Time.deltaTime;
            Player.Soldier.Weapon.Tick(dt);
            foreach (var soldier in Soldiers)
            {
                if (soldier.Alive) { soldier.Health.Tick(dt); continue; }
                soldier.RespawnIn -= dt;
                if (soldier.RespawnIn > 0f) continue;
                var spawn = Map.SpawnPoint(soldier.Team);
                if (soldier == Player.Soldier) Player.Spawned(spawn);
                else soldier.GetComponent<BotController>().Spawned(spawn);
            }
        }

        void OnApplicationFocus(bool focus)
        {
            if (!focus && Player != null) SetPaused(true);
        }
    }
}
