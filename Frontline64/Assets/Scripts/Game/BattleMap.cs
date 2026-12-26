using System.Collections.Generic;
using UnityEngine;
using UnityEngine.AI;
using Frontline64.Core;

namespace Frontline64.Game
{
    public sealed class Flag
    {
        public string Name, Letter;
        public Vector3 Position;
        public FlagState State;
        public int BlueInside, RedInside;
        public Renderer Cloth;
        public Transform ClothTransform;
    }

    /// <summary>Eigene Karte "Grenzland": zwei Hauptquartiere, fünf Flaggen, Straßen und Wald. Punktsymmetrisch.</summary>
    public sealed class BattleMap
    {
        public const float Half = 160f;
        public const float CaptureRadius = 16f;

        static readonly Color Grass = new Color(0.38f, 0.50f, 0.26f);
        static readonly Color Field = new Color(0.66f, 0.58f, 0.28f);
        static readonly Color Road = new Color(0.45f, 0.40f, 0.33f);
        static readonly Color Wall = new Color(0.72f, 0.66f, 0.55f);
        static readonly Color Brick = new Color(0.62f, 0.38f, 0.28f);
        static readonly Color Roof = new Color(0.50f, 0.24f, 0.19f);
        static readonly Color Metal = new Color(0.42f, 0.47f, 0.50f);
        static readonly Color Rust = new Color(0.56f, 0.33f, 0.18f);
        static readonly Color Crate = new Color(0.50f, 0.36f, 0.18f);
        static readonly Color Concrete = new Color(0.55f, 0.56f, 0.55f);
        static readonly Color Trunk = new Color(0.36f, 0.26f, 0.16f);
        static readonly Color Leaves = new Color(0.22f, 0.40f, 0.22f);
        static readonly Color Rock = new Color(0.46f, 0.45f, 0.43f);

        public readonly List<Flag> Flags = new List<Flag>();
        public readonly Vector3[] Bases = { new Vector3(0, 0, -140), new Vector3(0, 0, 140) };

        // Straßennetz für Fahrzeuge
        public readonly List<Vector3> Nodes = new List<Vector3>();
        readonly List<List<int>> links = new List<List<int>>();

        Transform root, decor;

        public void Create()
        {
            root = new GameObject("Grenzland").transform;
            Solid(new Vector3(0, -0.5f, 0), new Vector3(Half * 2, 1, Half * 2), Grass);
            foreach (float s in new[] { 1f, -1f })
            {
                Solid(new Vector3(s * Half, 2, 0), new Vector3(1, 6, Half * 2), Concrete);
                Solid(new Vector3(0, 2, s * Half), new Vector3(Half * 2, 6, 1), Concrete);
            }

            AddFlag("A", "Sägewerk", new Vector3(-85, 0, -55), null);
            AddFlag("B", "Depot", new Vector3(78, 0, -62), null);
            AddFlag("C", "Dorf", Vector3.zero, null);
            AddFlag("D", "Tankstelle", new Vector3(-78, 0, 62), null);
            AddFlag("E", "Funkposten", new Vector3(85, 0, 55), null);
            Roads();

            foreach (float s in new[] { 1f, -1f })
            {
                Headquarters(Bases[s > 0 ? 0 : 1], s);
                Sawmill(new Vector3(-85 * s, 0, -55 * s), s);
                Depot(new Vector3(78 * s, 0, -62 * s), s);
                // Dorf: je Hälfte vier Häuser
                House(new Vector3(-20 * s, 0, -34 * s), Wall);
                House(new Vector3(16 * s, 0, -46 * s), Brick);
                House(new Vector3(-34 * s, 0, -8 * s), Brick);
                House(new Vector3(34 * s, 0, -12 * s), Wall);
                Barrier(new Vector3(-8 * s, 0, -30 * s), 7, true);
                Barrier(new Vector3(9 * s, 0, -9 * s), 6, false);
                Crates(new Vector3(8 * s, 0, -40 * s));
                Plane(new Vector3(-45 * s, 0.015f, -95 * s), new Vector2(46, 30), Field);
                Plane(new Vector3(52 * s, 0.016f, -108 * s), new Vector2(40, 34), Field);
            }
            // Brunnen in der Mitte
            Solid(new Vector3(6, 0.5f, 6), new Vector3(2.4f, 1, 2.4f), Rock);
            Scatter();

            Physics.SyncTransforms();
            BakeNavMesh();
            StaticBatchingUtility.Combine(root.gameObject);
        }

        void AddFlag(string letter, string name, Vector3 position, Team? owner)
        {
            var flag = new Flag { Letter = letter, Name = name, Position = position, State = new FlagState(owner) };
            decor = new GameObject("Flagge " + letter).transform;
            var pole = Build.Box("Mast", decor, position + new Vector3(0, 4, 0), new Vector3(0.18f, 8, 0.18f), Concrete, false);
            var cloth = Build.Box("Tuch", decor, position + new Vector3(1.3f, 7, 0), new Vector3(2.4f, 1.5f, 0.06f), Color.white, false);
            flag.Cloth = cloth.GetComponent<Renderer>();
            flag.ClothTransform = cloth.transform;
            Flags.Add(flag);
        }

        void Roads()
        {
            var positions = new[]
            {
                new Vector3(0, 0, -128), new Vector3(0, 0, 128),   // 0, 1: Hauptquartiere
                Flags[0].Position + new Vector3(9, 0, 0),          // 2: A
                Flags[1].Position + new Vector3(-9, 0, 0),         // 3: B
                Flags[2].Position,                                 // 4: C
                Flags[3].Position + new Vector3(9, 0, 0),          // 5: D
                Flags[4].Position + new Vector3(-9, 0, 0),         // 6: E
                new Vector3(0, 0, -62), new Vector3(0, 0, 62)      // 7, 8: Abzweige
            };
            foreach (var p in positions) { Nodes.Add(p); links.Add(new List<int>()); }
            foreach (var (a, b) in new[] { (0, 7), (7, 4), (4, 8), (8, 1), (7, 2), (7, 3), (8, 5), (8, 6), (2, 4), (3, 4), (5, 4), (6, 4), (2, 5), (3, 6) })
            {
                links[a].Add(b);
                links[b].Add(a);
                var delta = Nodes[b] - Nodes[a];
                var road = Build.Box("Straße", root, (Nodes[a] + Nodes[b]) * 0.5f + Vector3.up * (0.02f + 0.0005f * a),
                    new Vector3(6, 0.02f, delta.magnitude + 3), Road, false);
                road.transform.rotation = Quaternion.LookRotation(delta);
            }
        }

        public int NearestNode(Vector3 position)
        {
            int best = 0;
            for (int i = 1; i < Nodes.Count; i++)
                if ((Nodes[i] - position).sqrMagnitude < (Nodes[best] - position).sqrMagnitude) best = i;
            return best;
        }

        /// <summary>Kürzeste Strecke im Straßennetz (Breitensuche, das Netz ist winzig).</summary>
        public List<Vector3> Route(Vector3 from, Vector3 to)
        {
            int start = NearestNode(from), goal = NearestNode(to);
            var previous = new int[Nodes.Count];
            for (int i = 0; i < previous.Length; i++) previous[i] = -1;
            previous[start] = start;
            var queue = new Queue<int>();
            queue.Enqueue(start);
            while (queue.Count > 0)
            {
                int node = queue.Dequeue();
                foreach (int next in links[node])
                    if (previous[next] < 0) { previous[next] = node; queue.Enqueue(next); }
            }
            var path = new List<Vector3>();
            for (int node = goal; node != start; node = previous[node]) path.Add(Nodes[node]);
            path.Add(Nodes[start]);
            path.Reverse();
            return path;
        }

        float DistanceToRoad(Vector3 p)
        {
            float best = float.MaxValue;
            for (int a = 0; a < Nodes.Count; a++)
                foreach (int b in links[a])
                {
                    var ab = Nodes[b] - Nodes[a];
                    float t = Mathf.Clamp01(Vector3.Dot(p - Nodes[a], ab) / ab.sqrMagnitude);
                    best = Mathf.Min(best, Vector3.Distance(p, Nodes[a] + ab * t));
                }
            return best;
        }

        GameObject Solid(Vector3 position, Vector3 size, Color color) => Build.Box("Teil", root, position, size, color, true);
        void Plane(Vector3 position, Vector2 size, Color color) => Build.Box("Boden", root, position, new Vector3(size.x, 0.02f, size.y), color, false);

        void Headquarters(Vector3 p, float s)
        {
            var color = Soldier.TeamColor(s > 0 ? Team.Blau : Team.Rot);
            Solid(p + new Vector3(0, 2, -12 * s), new Vector3(20, 4, 6), Metal);
            Solid(p + new Vector3(0, 4.3f, -12 * s), new Vector3(20.5f, 0.6f, 6.5f), color);
            foreach (float x in new[] { -22f, 22f })
            {
                Solid(p + new Vector3(x, 0.7f, 8 * s), new Vector3(12, 1.4f, 0.8f), Concrete);
                Solid(p + new Vector3(x * 1.3f, 1.5f, -6 * s), new Vector3(3, 3, 9), color * 0.7f);
            }
        }

        void House(Vector3 p, Color wall)
        {
            // 10 x 8 m, Türen vorne und hinten, ein Fenster je Seite
            foreach (float z in new[] { -4f, 4f })
            {
                Solid(p + new Vector3(-3.25f, 1.5f, z), new Vector3(3.5f, 3, 0.4f), wall);
                Solid(p + new Vector3(3.25f, 1.5f, z), new Vector3(3.5f, 3, 0.4f), wall);
                Solid(p + new Vector3(0, 2.7f, z), new Vector3(3f, 0.6f, 0.4f), wall);
            }
            foreach (float x in new[] { -5f, 5f })
            {
                Solid(p + new Vector3(x, 0.55f, 0), new Vector3(0.4f, 1.1f, 8), wall);
                Solid(p + new Vector3(x, 1.8f, -2.75f), new Vector3(0.4f, 1.4f, 2.5f), wall);
                Solid(p + new Vector3(x, 1.8f, 2.75f), new Vector3(0.4f, 1.4f, 2.5f), wall);
                Solid(p + new Vector3(x, 2.75f, 0), new Vector3(0.4f, 0.5f, 8), wall);
            }
            Solid(p + new Vector3(0, 3.2f, 0), new Vector3(11, 0.4f, 9), Roof);
        }

        void Sawmill(Vector3 p, float s)
        {
            House(p + new Vector3(-14, 0, 10 * s), Brick);
            for (int i = 0; i < 4; i++)
                Solid(p + new Vector3(-12 + i * 1.3f, 0.6f, -12 * s), new Vector3(1.1f, 1.2f, 9), Trunk);
            for (int i = 0; i < 3; i++)
                Solid(p + new Vector3(-4 - i * 5, 0.6f, 24 * s), new Vector3(3.5f, 1.2f, 1.4f), Trunk);
            Barrier(p + new Vector3(2, 0, -7 * s), 6, true);
            Crates(p + new Vector3(16, 0, -10 * s));
        }

        void Depot(Vector3 p, float s)
        {
            Container(p + new Vector3(8, 0, 9 * s), Rust, false);
            Container(p + new Vector3(16, 0, -3 * s), Metal, true);
            Container(p + new Vector3(3, 0, -13 * s), Metal, false);
            Container(p + new Vector3(8, 2.6f, 9 * s), Metal, false);
            House(p + new Vector3(10, 0, 20 * s), Wall);
            Crates(p + new Vector3(5, 0, -3 * s));
            Barrier(p + new Vector3(-6, 0, -9 * s), 7, true);
        }

        void Container(Vector3 p, Color color, bool turned) =>
            Solid(p + new Vector3(0, 1.3f, 0), turned ? new Vector3(2.5f, 2.6f, 7) : new Vector3(7, 2.6f, 2.5f), color);

        void Barrier(Vector3 p, float length, bool alongX) =>
            Solid(p + new Vector3(0, 0.6f, 0), alongX ? new Vector3(length, 1.2f, 0.6f) : new Vector3(0.6f, 1.2f, length), Concrete);

        void Crates(Vector3 p)
        {
            Solid(p + new Vector3(0, 0.7f, 0), new Vector3(1.4f, 1.4f, 1.4f), Crate);
            Solid(p + new Vector3(1.6f, 0.55f, 0.2f), new Vector3(1.1f, 1.1f, 1.1f), Crate);
            Solid(p + new Vector3(0.2f, 1.85f, 0.1f), new Vector3(0.9f, 0.9f, 0.9f), Crate);
        }

        void Scatter()
        {
            var random = new System.Random(7);
            int placed = 0;
            for (int i = 0; i < 2000 && placed < 130; i++)
            {
                var p = new Vector3((float)(random.NextDouble() * 2 - 1) * (Half - 8), 0, -(float)random.NextDouble() * (Half - 8));
                if (DistanceToRoad(p) < 7f) continue;
                if (Vector3.Distance(p, Bases[0]) < 36f) continue;
                bool nearFlag = false;
                foreach (var flag in Flags) nearFlag |= Vector3.Distance(p, flag.Position) < 30f;
                if (nearFlag) continue;
                bool rock = random.NextDouble() < 0.25;
                var size = 1.5f + (float)random.NextDouble() * 2f;
                foreach (var spot in new[] { p, -p })
                {
                    if (rock) Solid(spot + new Vector3(0, size * 0.4f, 0), new Vector3(size * 1.4f, size * 0.8f, size), Rock);
                    else Tree(spot);
                }
                placed++;
            }
        }

        void Tree(Vector3 p)
        {
            Solid(p + new Vector3(0, 1.4f, 0), new Vector3(0.7f, 2.8f, 0.7f), Trunk);
            Build.Box("Krone", root, p + new Vector3(0, 3.4f, 0), new Vector3(3.2f, 1.6f, 3.2f), Leaves, false);
            Build.Box("Krone", root, p + new Vector3(0, 4.7f, 0), new Vector3(2.0f, 1.2f, 2.0f), Leaves, false);
        }

        void BakeNavMesh()
        {
            var sources = new List<NavMeshBuildSource>();
            foreach (var collider in root.GetComponentsInChildren<BoxCollider>())
            {
                if (!collider.enabled) continue; // Deko wird erst am Ende des Bildes entfernt
                var t = collider.transform;
                sources.Add(new NavMeshBuildSource
                {
                    shape = NavMeshBuildSourceShape.Box,
                    size = t.lossyScale,
                    transform = Matrix4x4.TRS(t.position, t.rotation, Vector3.one),
                    area = 0
                });
            }
            var settings = NavMesh.GetSettingsByID(0);
            settings.agentRadius = 0.4f;
            settings.agentHeight = 1.8f;
            settings.agentClimb = 0.3f;
            settings.overrideVoxelSize = true;
            settings.voxelSize = 0.2f;
            var bounds = new Bounds(Vector3.zero, new Vector3(Half * 2 + 4, 24, Half * 2 + 4));
            var data = NavMeshBuilder.BuildNavMeshData(settings, sources, bounds, Vector3.zero, Quaternion.identity);
            NavMesh.RemoveAllNavMeshData();
            NavMesh.AddNavMeshData(data);
        }
    }
}
