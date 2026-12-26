using System.Collections.Generic;
using UnityEngine;
using Frontline64.Core;

namespace Frontline64.Game
{
    public sealed class VehicleStats
    {
        public string Name, GunName;
        public float MaxHealth, Speed, TurnRate, BulletFactor, GunInterval;
        public bool Cannon;

        public static readonly VehicleStats Tank = new VehicleStats
        {
            Name = "Kampfpanzer", GunName = "Kanone", MaxHealth = 1000, Speed = 8, TurnRate = 45, BulletFactor = 0f, GunInterval = 2.8f, Cannon = true
        };
        public static readonly VehicleStats Jeep = new VehicleStats
        {
            Name = "Geländewagen", GunName = "Bord-MG", MaxHealth = 350, Speed = 18, TurnRate = 90, BulletFactor = 0.5f, GunInterval = 0.11f
        };
        public static readonly WeaponStats MountedGun = new WeaponStats
        {
            Name = "Bord-MG", BodyDamage = 20, FalloffStart = 40, FalloffEnd = 120, MinDamageFactor = 0.6f, MagazineSize = 1, RoundsPerMinute = 540
        };
    }

    /// <summary>Fahrzeug mit einem Sitz: der Fahrer bedient auch die Waffe.</summary>
    public sealed class Vehicle : MonoBehaviour
    {
        public VehicleStats Stats;
        public Soldier Driver;
        public float Health;
        public Team Team, HomeTeam;
        public float Throttle, Steer;
        public Vector3 AimPoint;

        public bool Destroyed => Health <= 0f;
        public bool Occupied => Driver != null;
        public bool OnTarget => Vector3.Angle(muzzle.forward, AimPoint - muzzle.position) < 5f;
        public Vector3 Center => transform.position + Vector3.up * 1.2f;
        public Vector3 SightPoint => transform.position + Vector3.up * (Stats.Cannon ? 2.9f : 2.5f);

        CharacterController controller;
        Transform turret, muzzle, model;
        readonly List<Collider> hitboxes = new List<Collider>();
        Vector3 home;
        float homeYaw, gunCooldown, wreckLeft, speed, abandonedFor;

        public static Vehicle Create(VehicleStats stats, Team team, Vector3 position, float yaw)
        {
            var vehicle = new GameObject(stats.Name).AddComponent<Vehicle>();
            vehicle.Stats = stats;
            vehicle.Team = vehicle.HomeTeam = team;
            vehicle.home = position;
            vehicle.homeYaw = yaw;
            vehicle.Assemble();
            vehicle.ResetToBase();
            return vehicle;
        }

        void Assemble()
        {
            controller = gameObject.AddComponent<CharacterController>();
            controller.radius = 1.5f;
            controller.height = 3f;
            controller.center = new Vector3(0, 1.55f, 0);
            controller.stepOffset = 0.3f;

            model = new GameObject("Modell").transform;
            model.SetParent(transform, false);
            turret = new GameObject("Turm").transform;
            turret.SetParent(model, false);
            var paint = Color.Lerp(Soldier.TeamColor(HomeTeam), new Color(0.35f, 0.38f, 0.25f), 0.55f);
            var dark = new Color(0.14f, 0.14f, 0.14f);
            if (Stats.Cannon)
            {
                Part(model, new Vector3(0, 1.0f, 0), new Vector3(3.0f, 0.9f, 5.2f), paint, true);
                Part(model, new Vector3(-1.6f, 0.55f, 0), new Vector3(0.6f, 0.9f, 5.6f), dark, true);
                Part(model, new Vector3(1.6f, 0.55f, 0), new Vector3(0.6f, 0.9f, 5.6f), dark, true);
                turret.localPosition = new Vector3(0, 1.45f, -0.3f);
                Part(turret, new Vector3(0, 0.45f, 0), new Vector3(2.2f, 0.8f, 2.4f), paint * 0.9f, true);
                Part(turret, new Vector3(0, 0.5f, 2.8f), new Vector3(0.24f, 0.24f, 3.4f), dark, false);
                muzzle = Point(turret, new Vector3(0, 0.5f, 4.6f));
            }
            else
            {
                Part(model, new Vector3(0, 0.95f, 0), new Vector3(2.2f, 0.7f, 4.0f), paint, true);
                Part(model, new Vector3(0, 1.5f, 1.0f), new Vector3(2.0f, 0.5f, 0.15f), paint * 0.8f, false);
                foreach (float x in new[] { -1.15f, 1.15f })
                    foreach (float z in new[] { -1.4f, 1.4f })
                        Part(model, new Vector3(x, 0.5f, z), new Vector3(0.4f, 1.0f, 1.0f), dark, true);
                turret.localPosition = new Vector3(0, 1.3f, -0.6f);
                Part(turret, new Vector3(0, 0.35f, 0), new Vector3(0.15f, 0.7f, 0.15f), dark, false);
                Part(turret, new Vector3(0, 0.75f, 0.45f), new Vector3(0.16f, 0.18f, 1.3f), dark, false);
                muzzle = Point(turret, new Vector3(0, 0.75f, 1.2f));
            }
        }

        static Transform Point(Transform parent, Vector3 position)
        {
            var point = new GameObject("Mündung").transform;
            point.SetParent(parent, false);
            point.localPosition = position;
            return point;
        }

        void Part(Transform parent, Vector3 position, Vector3 size, Color color, bool hitbox)
        {
            var part = Build.Box("Teil", parent, position, size, color, hitbox);
            if (!hitbox) return;
            // Trefferzone als Trigger, die Bewegung übernimmt die Kapsel
            var collider = part.GetComponent<Collider>();
            collider.isTrigger = true;
            hitboxes.Add(collider);
        }

        public void ResetToBase()
        {
            if (Driver != null) Exit();
            controller.enabled = false;
            transform.SetPositionAndRotation(home, Quaternion.Euler(0, homeYaw, 0));
            controller.enabled = true;
            turret.localRotation = Quaternion.identity;
            Team = HomeTeam;
            Health = Stats.MaxHealth;
            speed = Throttle = Steer = abandonedFor = 0f;
            model.gameObject.SetActive(true);
            AimPoint = transform.position + transform.forward * 30f;
        }

        public bool CanEnter(Soldier soldier) =>
            !Destroyed && !Occupied && soldier.OnFoot && Vector3.Distance(soldier.Chest, ClosestPoint(soldier.Chest)) < 2.5f;

        public void Enter(Soldier soldier)
        {
            Driver = soldier;
            Team = soldier.Team;
            soldier.Vehicle = this;
            soldier.SetHitboxes(false);
            soldier.SetVisible(false);
        }

        public void Exit()
        {
            var soldier = Driver;
            if (soldier == null) return;
            Driver = null;
            Throttle = Steer = 0f;
            soldier.Vehicle = null;
            var side = transform.position - transform.right * 2.6f;
            if (!Combat.Clear(Center, side + Vector3.up * 1.2f)) side = transform.position + transform.right * 2.6f;
            soldier.transform.position = side;
            soldier.SetHitboxes(true);
            soldier.SetVisible(true);
        }

        public Vector3 ClosestPoint(Vector3 point)
        {
            var best = Center;
            float bestDistance = (point - best).sqrMagnitude;
            foreach (var box in hitboxes)
            {
                if (box == null) continue;
                var candidate = box.bounds.ClosestPoint(point);
                float distance = (point - candidate).sqrMagnitude;
                if (distance < bestDistance) { best = candidate; bestDistance = distance; }
            }
            return best;
        }

        public void Damage(float amount, Soldier attacker)
        {
            if (Destroyed || amount <= 0f) return;
            Health = Mathf.Max(0f, Health - amount);
            if (Driver != null) Driver.LastHitTime = Time.time;
            if (Driver != null && attacker != null) Driver.LastHitFrom = attacker.transform.position;
            if (!Destroyed) return;
            var driver = Driver;
            Exit();
            if (driver != null) Combat.Hurt(driver, 1000f, attacker, transform.position, false);
            model.gameObject.SetActive(false);
            controller.enabled = false; // das Wrack blockiert nicht
            Effects.Blast(Center, 7f);
            wreckLeft = 35f;
        }

        public void Repair(float amount) => Health = Mathf.Min(Stats.MaxHealth, Health + amount);

        public bool Fire()
        {
            if (Driver == null || Destroyed || gunCooldown > 0f) return false;
            gunCooldown = Stats.GunInterval;
            var direction = (AimPoint - muzzle.position).normalized;
            if (Stats.Cannon)
            {
                direction = Combat.Spread(muzzle.forward, 0.3f);
                Projectile.Launch(Driver, muzzle.position, direction * 110f, 1.5f, 5f, true, 5f, 100f, 260f, new Vector3(0.2f, 0.2f, 0.8f));
                Effects.PlayAt(Effects.Boom, muzzle.position, 0.8f);
            }
            else
            {
                direction = Combat.Spread(direction, 1.4f);
                var end = Combat.Fire(Driver, VehicleStats.MountedGun, muzzle.position, direction, 1f, (head, killed) => Match.Instance.Player.Hit(Driver, killed));
                Effects.Tracer(muzzle.position, end);
                Effects.PlayAt(Effects.Shot, muzzle.position, 0.7f);
            }
            return true;
        }

        void Update()
        {
            float dt = Time.deltaTime;
            if (dt <= 0f) return;
            if (Destroyed)
            {
                wreckLeft -= dt;
                if (wreckLeft <= 0f) ResetToBase();
                return;
            }
            gunCooldown -= dt;
            if (Driver != null && !Driver.Alive) Exit();
            // Verlassene Fahrzeuge kehren nach einer Weile zur Basis zurück
            abandonedFor = Driver == null && (transform.position - home).sqrMagnitude > 100f ? abandonedFor + dt : 0f;
            if (abandonedFor > 45f) { ResetToBase(); return; }

            float target = Driver != null ? Mathf.Clamp(Throttle, -0.5f, 1f) * Stats.Speed : 0f;
            speed = Mathf.MoveTowards(speed, target, Stats.Speed * 1.2f * dt);
            if (Driver != null) transform.Rotate(0, Mathf.Clamp(Steer, -1f, 1f) * Stats.TurnRate * dt * (speed < -0.1f ? -1f : 1f), 0);
            controller.Move((transform.forward * speed + Vector3.down * 9f) * dt);

            if (Driver == null) return;
            Driver.transform.position = transform.position;
            var flat = turret.parent.InverseTransformPoint(AimPoint) - turret.localPosition;
            if (flat.sqrMagnitude > 0.1f)
            {
                float yaw = Mathf.Atan2(flat.x, flat.z) * Mathf.Rad2Deg;
                float pitch = Stats.Cannon ? Mathf.Clamp(-Mathf.Atan2(flat.y - 0.5f, new Vector2(flat.x, flat.z).magnitude) * Mathf.Rad2Deg, -20f, 8f) : 0f;
                turret.localRotation = Quaternion.RotateTowards(turret.localRotation, Quaternion.Euler(pitch, yaw, 0), (Stats.Cannon ? 70f : 220f) * dt);
            }
            // Überfahren
            if (Mathf.Abs(speed) > 5f)
                foreach (var soldier in Match.Instance.Soldiers)
                    if (soldier.OnFoot && soldier.Team != Team && Vector3.Distance(soldier.transform.position, transform.position) < 2.2f)
                        Combat.Hurt(soldier, 200f, Driver, transform.position, false);
        }
    }
}
