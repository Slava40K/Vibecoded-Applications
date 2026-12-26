using UnityEngine;
using Frontkante.Core;

namespace Frontkante.Game
{
    /// <summary>Gemeinsames für Spieler und Bots: Team, Leben, Waffe, Trefferzonen und Aussehen.</summary>
    public sealed class Soldier : MonoBehaviour
    {
        public Team Team;
        public string Callsign;
        public readonly Health Health = new Health();
        public WeaponState Weapon;
        public float RespawnIn;
        public float EyeHeight = 1.62f;
        public float LastHitTime = -10f;
        public Vector3 LastHitFrom;

        public bool Alive => !Health.Dead && gameObject.activeSelf;
        public Vector3 Eye => transform.position + Vector3.up * EyeHeight;
        public Vector3 Chest => transform.position + Vector3.up * (EyeHeight - 0.45f);

        CapsuleCollider body;
        SphereCollider head;

        public static Color TeamColor(Team team) =>
            team == Team.Blau ? new Color(0.20f, 0.38f, 0.75f) : new Color(0.75f, 0.24f, 0.18f);

        public void Init(Team team, string callsign, bool visible)
        {
            Team = team;
            Callsign = callsign;
            Weapon = new WeaponState(WeaponStats.AssaultRifle());

            // Trefferzonen als Trigger, damit sie die Bewegung nicht stören
            body = gameObject.AddComponent<CapsuleCollider>();
            body.isTrigger = true;
            body.radius = 0.36f;
            var headObject = new GameObject("Kopf");
            headObject.transform.SetParent(transform, false);
            head = headObject.AddComponent<SphereCollider>();
            head.isTrigger = true;
            head.radius = 0.19f;
            SetStance(1.62f);

            if (!visible) return;
            var color = TeamColor(team);
            var dark = color * 0.55f;
            var skin = new Color(0.80f, 0.62f, 0.48f);
            Build.Box("BeinL", transform, new Vector3(-0.15f, 0.42f, 0), new Vector3(0.22f, 0.84f, 0.26f), dark, false);
            Build.Box("BeinR", transform, new Vector3(0.15f, 0.42f, 0), new Vector3(0.22f, 0.84f, 0.26f), dark, false);
            Build.Box("Rumpf", transform, new Vector3(0, 1.15f, 0), new Vector3(0.58f, 0.66f, 0.34f), color, false);
            Build.Box("Gesicht", transform, new Vector3(0, 1.62f, 0), new Vector3(0.28f, 0.28f, 0.28f), skin, false);
            Build.Box("Helm", transform, new Vector3(0, 1.79f, 0), new Vector3(0.34f, 0.14f, 0.34f), dark, false);
            Build.Box("Gewehr", transform, new Vector3(0.2f, 1.22f, 0.38f), new Vector3(0.09f, 0.11f, 0.85f), new Color(0.12f, 0.12f, 0.13f), false);
        }

        public void SetStance(float eyeHeight)
        {
            EyeHeight = eyeHeight;
            float top = eyeHeight - 0.16f;
            body.height = top;
            body.center = new Vector3(0, top * 0.5f, 0);
            head.transform.localPosition = new Vector3(0, eyeHeight, 0);
        }

        public bool IsHead(Collider collider) => collider == head;

        public void Spawn(Vector3 position)
        {
            Health.Reset();
            Weapon.Refill();
            transform.position = position;
            gameObject.SetActive(true);
        }
    }
}
