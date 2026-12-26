using System.Collections.Generic;
using UnityEngine;
using UnityEngine.AI;
using Frontkante.Core;

namespace Frontkante.Game
{
    /// <summary>Eigene kleine Testkarte: ein Gehöft zwischen zwei Lagern. Alles wird aus Quadern gebaut.</summary>
    public sealed class TestMap
    {
        public const float HalfWidth = 45f;
        public const float HalfLength = 60f;

        static readonly Color Grass = new Color(0.38f, 0.50f, 0.26f);
        static readonly Color Dirt = new Color(0.55f, 0.45f, 0.30f);
        static readonly Color Wall = new Color(0.72f, 0.66f, 0.55f);
        static readonly Color Roof = new Color(0.55f, 0.27f, 0.20f);
        static readonly Color Crate = new Color(0.50f, 0.36f, 0.18f);
        static readonly Color Concrete = new Color(0.55f, 0.56f, 0.55f);
        static readonly Color Trunk = new Color(0.36f, 0.26f, 0.16f);
        static readonly Color Leaves = new Color(0.22f, 0.40f, 0.22f);

        readonly List<Vector3>[] spawns = { new List<Vector3>(), new List<Vector3>() };
        public readonly List<Vector3> Objectives = new List<Vector3>();
        Transform root;

        public void Create()
        {
            root = new GameObject("Testkarte").transform;
            Solid(new Vector3(0, -0.5f, 0), new Vector3(HalfWidth * 2, 1, HalfLength * 2), Grass);
            Box(new Vector3(0, 0.01f, 0), new Vector3(7, 0.02f, HalfLength * 2), Dirt, false);
            Box(new Vector3(0, 0.02f, 0), new Vector3(HalfWidth * 2, 0.02f, 5), Dirt, false);

            // Rand
            Solid(new Vector3(-HalfWidth, 2, 0), new Vector3(1, 5, HalfLength * 2), Concrete);
            Solid(new Vector3(HalfWidth, 2, 0), new Vector3(1, 5, HalfLength * 2), Concrete);
            Solid(new Vector3(0, 2, -HalfLength), new Vector3(HalfWidth * 2, 5, 1), Concrete);
            Solid(new Vector3(0, 2, HalfLength), new Vector3(HalfWidth * 2, 5, 1), Concrete);

            // Beide Hälften punktsymmetrisch, damit kein Team im Vorteil ist
            foreach (float s in new[] { 1f, -1f })
            {
                House(new Vector3(-16 * s, 0, 14 * s), s);
                House(new Vector3(20 * s, 0, 30 * s), s);
                Crates(new Vector3(8 * s, 0, 9 * s));
                Crates(new Vector3(-10 * s, 0, 36 * s));
                Crates(new Vector3(30 * s, 0, 8 * s));
                Solid(new Vector3(-4 * s, 0.6f, 22 * s), new Vector3(6, 1.2f, 0.6f), Concrete);
                Solid(new Vector3(14 * s, 0.6f, 44 * s), new Vector3(8, 1.2f, 0.6f), Concrete);
                Solid(new Vector3(-30 * s, 0.6f, 26 * s), new Vector3(0.6f, 1.2f, 8), Concrete);
                Tree(new Vector3(-36 * s, 0, 8 * s));
                Tree(new Vector3(-22 * s, 0, 46 * s));
                Tree(new Vector3(36 * s, 0, 46 * s));
                Tree(new Vector3(12 * s, 0, 18 * s));
            }
            // Mitte
            Solid(new Vector3(0, 1.5f, 0), new Vector3(3, 3, 3), Crate);

            for (int i = 0; i < 8; i++)
            {
                float x = -21f + i * 6f;
                spawns[(int)Team.Blau].Add(new Vector3(x, 0.1f, -HalfLength + 6));
                spawns[(int)Team.Rot].Add(new Vector3(-x, 0.1f, HalfLength - 6));
            }

            Objectives.AddRange(new[]
            {
                new Vector3(5, 0, 4), new Vector3(-5, 0, -4), new Vector3(-16, 0, 14), new Vector3(16, 0, -14),
                new Vector3(20, 0, 25), new Vector3(-20, 0, -25), new Vector3(-30, 0, 0), new Vector3(30, 0, 0),
                new Vector3(0, 0, 40), new Vector3(0, 0, -40)
            });

            BakeNavMesh();
        }

        public Vector3 SpawnPoint(Team team)
        {
            var list = spawns[(int)team];
            return list[Random.Range(0, list.Count)];
        }

        void Solid(Vector3 position, Vector3 size, Color color) => Box(position, size, color, true);
        void Box(Vector3 position, Vector3 size, Color color, bool solid) => Build.Box("Teil", root, position, size, color, solid);

        void House(Vector3 p, float facing)
        {
            // 10 x 8 m, Türen vorne und hinten, ein Fenster je Seite
            foreach (float z in new[] { -4f, 4f })
            {
                Solid(p + new Vector3(-3.25f, 1.5f, z), new Vector3(3.5f, 3, 0.4f), Wall);
                Solid(p + new Vector3(3.25f, 1.5f, z), new Vector3(3.5f, 3, 0.4f), Wall);
                Solid(p + new Vector3(0, 2.7f, z), new Vector3(3f, 0.6f, 0.4f), Wall);
            }
            foreach (float x in new[] { -5f, 5f })
            {
                Solid(p + new Vector3(x, 0.55f, 0), new Vector3(0.4f, 1.1f, 8), Wall);
                Solid(p + new Vector3(x, 1.8f, -2.75f), new Vector3(0.4f, 1.4f, 2.5f), Wall);
                Solid(p + new Vector3(x, 1.8f, 2.75f), new Vector3(0.4f, 1.4f, 2.5f), Wall);
                Solid(p + new Vector3(x, 2.75f, 0), new Vector3(0.4f, 0.5f, 8), Wall);
            }
            Solid(p + new Vector3(0, 3.2f, 0), new Vector3(11, 0.4f, 9), Roof);
        }

        void Crates(Vector3 p)
        {
            Solid(p + new Vector3(0, 0.7f, 0), new Vector3(1.4f, 1.4f, 1.4f), Crate);
            Solid(p + new Vector3(1.6f, 0.55f, 0.2f), new Vector3(1.1f, 1.1f, 1.1f), Crate);
            Solid(p + new Vector3(0.2f, 1.85f, 0.1f), new Vector3(0.9f, 0.9f, 0.9f), Crate);
        }

        void Tree(Vector3 p)
        {
            Solid(p + new Vector3(0, 1.4f, 0), new Vector3(0.7f, 2.8f, 0.7f), Trunk);
            Box(p + new Vector3(0, 3.4f, 0), new Vector3(3.2f, 1.6f, 3.2f), Leaves, false);
            Box(p + new Vector3(0, 4.7f, 0), new Vector3(2.0f, 1.2f, 2.0f), Leaves, false);
        }

        void BakeNavMesh()
        {
            Physics.SyncTransforms();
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
            var bounds = new Bounds(Vector3.zero, new Vector3(HalfWidth * 2 + 4, 20, HalfLength * 2 + 4));
            var data = NavMeshBuilder.BuildNavMeshData(settings, sources, bounds, Vector3.zero, Quaternion.identity);
            NavMesh.AddNavMeshData(data);
        }
    }
}
