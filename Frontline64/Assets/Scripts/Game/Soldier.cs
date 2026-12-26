using UnityEngine;
using Frontline64.Core;

namespace Frontline64.Game
{
    /// <summary>Gemeinsames für Spieler und Bots: Klasse, Leben, Waffen, Gadgets, Trefferzonen und Aussehen.</summary>
    public sealed class Soldier : MonoBehaviour
    {
        public const float DownedSeconds = 8f;

        public Team Team;
        public string Callsign;
        public int Squad;
        public bool IsPlayer;
        public ClassKit Kit;
        public readonly Health Health = new Health();
        public WeaponState Primary, Sidearm;
        public int Slot; // 0 Hauptwaffe, 1 Seitenwaffe, 2 und 3 Gadgets
        public int Grenades, Rockets, Charges;
        public float RocketCooldown, GadgetCooldown, GrenadeCooldown;
        public bool Deployed;
        public float DownedLeft, RespawnIn;
        public Vehicle Vehicle;
        public int Kills, Deaths;
        public float EyeHeight = 1.62f;
        public float LastHitTime = -10f;
        public Vector3 LastHitFrom;
        public float SpottedUntil;
        public ClassKind NextClass;

        public bool Alive => Deployed && !Health.Dead;
        public bool Downed => Deployed && Health.Dead;
        public bool OnFoot => Alive && Vehicle == null;
        public WeaponState Weapon => Slot == 1 ? Sidearm : Primary;
        public Vector3 Eye => transform.position + Vector3.up * EyeHeight;
        public Vector3 Chest => transform.position + Vector3.up * (EyeHeight - 0.45f);
        public bool Spotted => Time.time < SpottedUntil;

        CapsuleCollider body;
        SphereCollider head;
        Transform model;
        bool visible;

        public static Color TeamColor(Team team) =>
            team == Team.Blau ? new Color(0.20f, 0.38f, 0.75f) : new Color(0.75f, 0.24f, 0.18f);

        public void Init(Team team, string callsign, int squad, bool isPlayer)
        {
            Team = team;
            Callsign = callsign;
            Squad = squad;
            IsPlayer = isPlayer;
            visible = !isPlayer;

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
            SetClass(ClassKind.Sturm);
            Undeploy();
        }

        public void SetClass(ClassKind kind)
        {
            Kit = ClassKit.Of(kind);
            NextClass = kind;
            Health.RegenFactor = Kit.RegenFactor;
            Primary = new WeaponState(Kit.Primary);
            Sidearm = new WeaponState(Kit.Sidearm);
            if (visible) BuildModel();
        }

        void BuildModel()
        {
            if (model != null) Destroy(model.gameObject);
            model = new GameObject("Modell").transform;
            model.SetParent(transform, false);
            var color = TeamColor(Team);
            var dark = color * 0.55f;
            var skin = new Color(0.80f, 0.62f, 0.48f);
            var gunColor = new Color(0.12f, 0.12f, 0.13f);
            Build.Box("BeinL", model, new Vector3(-0.15f, 0.42f, 0), new Vector3(0.22f, 0.84f, 0.26f), dark, false);
            Build.Box("BeinR", model, new Vector3(0.15f, 0.42f, 0), new Vector3(0.22f, 0.84f, 0.26f), dark, false);
            Build.Box("Rumpf", model, new Vector3(0, 1.15f, 0), new Vector3(0.58f, 0.66f, 0.34f), color, false);
            Build.Box("Gesicht", model, new Vector3(0, 1.62f, 0), new Vector3(0.28f, 0.28f, 0.28f), skin, false);
            Build.Box("Helm", model, new Vector3(0, 1.79f, 0), new Vector3(0.34f, 0.14f, 0.34f), dark, false);
            float length = Kit.Kind == ClassKind.Aufklaerer ? 1.2f : Kit.Kind == ClassKind.Pionier ? 0.65f : 0.9f;
            Build.Box("Gewehr", model, new Vector3(0.2f, 1.22f, 0.38f), new Vector3(0.09f, 0.11f, length), gunColor, false);
            // Die Klasse erkennt man am Rücken
            switch (Kit.Kind)
            {
                case ClassKind.Sturm:
                    Build.Box("Tasche", model, new Vector3(0, 1.15f, -0.25f), new Vector3(0.34f, 0.3f, 0.16f), Color.white, false);
                    break;
                case ClassKind.Pionier:
                    Build.Box("Rohr", model, new Vector3(-0.1f, 1.35f, -0.27f), new Vector3(0.18f, 0.9f, 0.18f), new Color(0.3f, 0.34f, 0.2f), false);
                    break;
                case ClassKind.Versorger:
                    Build.Box("Kiste", model, new Vector3(0, 1.15f, -0.3f), new Vector3(0.5f, 0.55f, 0.26f), new Color(0.5f, 0.36f, 0.18f), false);
                    break;
                default:
                    Build.Box("Umhang", model, new Vector3(0, 1.15f, -0.22f), new Vector3(0.66f, 0.85f, 0.08f), new Color(0.27f, 0.33f, 0.18f), false);
                    break;
            }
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

        public void SetHitboxes(bool on)
        {
            body.enabled = on;
            head.enabled = on;
        }

        public void SetVisible(bool on)
        {
            if (model != null) model.gameObject.SetActive(on);
        }

        public void Spawn(Vector3 position)
        {
            if (NextClass != Kit.Kind) SetClass(NextClass);
            Health.Reset();
            Primary.Refill();
            Sidearm.Refill();
            Slot = 0;
            Grenades = Kit.Grenades;
            Rockets = 3;
            Charges = 2;
            RocketCooldown = GadgetCooldown = GrenadeCooldown = 0f;
            Vehicle = null;
            Deployed = true;
            SpottedUntil = 0f;
            LastHitTime = -10f;
            transform.position = position;
            gameObject.SetActive(true);
            SetStance(1.62f);
            SetHitboxes(true);
            SetVisible(true);
            if (model != null)
            {
                model.localRotation = Quaternion.identity;
                model.localPosition = Vector3.zero;
            }
        }

        /// <summary>Am Boden: kann noch wiederbelebt werden.</summary>
        public void GoDown()
        {
            Health.Kill();
            DownedLeft = DownedSeconds;
            SetHitboxes(false);
            SetVisible(true);
            if (model != null)
            {
                model.localRotation = Quaternion.Euler(-90, 0, 0);
                model.localPosition = new Vector3(0, 0.2f, 0);
            }
        }

        public void Revive()
        {
            Health.Revive(60f);
            SetHitboxes(true);
            SetStance(1.62f);
            if (model != null)
            {
                model.localRotation = Quaternion.identity;
                model.localPosition = Vector3.zero;
            }
        }

        public void Undeploy()
        {
            Deployed = false;
            Vehicle = null;
            SetHitboxes(false);
            SetVisible(false);
            if (!IsPlayer) gameObject.SetActive(false);
        }

        public void TickTimers(float dt)
        {
            Primary.Tick(Slot == 0 ? dt / Kit.ReloadFactor : 0f);
            Sidearm.Tick(Slot == 1 ? dt / Kit.ReloadFactor : 0f);
            RocketCooldown -= dt;
            GadgetCooldown -= dt;
            GrenadeCooldown -= dt;
            Health.Tick(dt);
        }

        public void Select(int slot)
        {
            if (slot == Slot) return;
            Primary.CancelReload();
            Sidearm.CancelReload();
            Slot = slot;
        }
    }
}
