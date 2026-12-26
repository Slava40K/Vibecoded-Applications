using System.Collections.Generic;
using UnityEngine;
using Frontline64.Core;

namespace Frontline64.Game
{
    /// <summary>Alle Gadgets. Spieler und Bots rufen dieselben Methoden auf.</summary>
    public static class Gadgets
    {
        /// <summary>Löst das Gadget aus. held = Taste wird gehalten (Reparatur), sonst einmaliger Druck.</summary>
        public static bool Use(Soldier user, GadgetKind kind, Vector3 origin, Vector3 direction, float dt, bool pressed)
        {
            if (!user.OnFoot) return false;
            if (kind == GadgetKind.Reparaturgeraet) return Repair(user, dt);
            if (!pressed) return false;
            switch (kind)
            {
                case GadgetKind.Sanitaetsbeutel:
                case GadgetKind.Munitionskiste:
                case GadgetKind.Einstiegsfunk:
                case GadgetKind.Bewegungssensor:
                    if (user.GadgetCooldown > 0f) return false;
                    user.GadgetCooldown = 6f;
                    Deployable.Place(user, kind, Ground(user.transform.position + Flat(direction) * 1.2f));
                    return true;
                case GadgetKind.Defibrillator:
                    return Defibrillate(user);
                case GadgetKind.Raketenwerfer:
                    if (user.Rockets <= 0 || user.RocketCooldown > 0f) return false;
                    user.Rockets--;
                    user.RocketCooldown = 3.5f;
                    Projectile.Launch(user, origin + direction * 0.8f, direction * 70f, 1f, 8f, true, 4.5f, 90f, 380f,
                        new Vector3(0.14f, 0.14f, 0.6f));
                    Effects.PlayAt(Effects.Boom, origin, 0.5f);
                    return true;
                case GadgetKind.Sprengladung:
                    if (user.Charges <= 0) return false;
                    user.Charges--;
                    Deployable.Place(user, kind, Ground(user.transform.position + Flat(direction) * 1.2f));
                    return true;
                default:
                    return false;
            }
        }

        public static bool ThrowGrenade(Soldier user, Vector3 origin, Vector3 direction)
        {
            if (!user.OnFoot || user.Grenades <= 0 || user.GrenadeCooldown > 0f) return false;
            user.Grenades--;
            user.GrenadeCooldown = 1.5f;
            Projectile.Launch(user, origin + direction * 0.5f, direction * 17f + Vector3.up * 4f, 14f, 2.8f, false, 6.5f, 110f, 90f,
                Vector3.one * 0.16f);
            return true;
        }

        public static void Detonate(Soldier user)
        {
            foreach (var charge in Deployable.All.ToArray())
                if (charge.Owner == user && charge.Kind == GadgetKind.Sprengladung) charge.Explode();
        }

        public static Soldier DownedAlly(Soldier user, float range)
        {
            Soldier best = null;
            float bestDistance = range;
            foreach (var other in Match.Instance.Soldiers)
            {
                if (other == user || other.Team != user.Team || !other.Downed) continue;
                float distance = Vector3.Distance(user.transform.position, other.transform.position);
                if (distance < bestDistance) { best = other; bestDistance = distance; }
            }
            return best;
        }

        static bool Defibrillate(Soldier user)
        {
            if (user.GadgetCooldown > 0f) return false;
            var patient = DownedAlly(user, 2.8f);
            if (patient == null) return false;
            user.GadgetCooldown = 2f;
            Match.Instance.Revive(patient);
            return true;
        }

        static bool Repair(Soldier user, float dt)
        {
            foreach (var vehicle in Match.Instance.Vehicles)
            {
                if (vehicle.Destroyed || (vehicle.Occupied && vehicle.Team != user.Team)) continue;
                if (vehicle.Health >= vehicle.Stats.MaxHealth) continue;
                if (Vector3.Distance(user.Chest, vehicle.ClosestPoint(user.Chest)) > 2.5f) continue;
                vehicle.Repair(70f * dt);
                return true;
            }
            return false;
        }

        static Vector3 Flat(Vector3 direction)
        {
            direction.y = 0;
            return direction.sqrMagnitude > 0.001f ? direction.normalized : Vector3.forward;
        }

        static Vector3 Ground(Vector3 position)
        {
            return Physics.Raycast(position + Vector3.up * 1.2f, Vector3.down, out var hit, 6f, ~0, QueryTriggerInteraction.Ignore)
                ? hit.point : position;
        }
    }

    /// <summary>Abgelegte Ausrüstung auf dem Boden.</summary>
    public sealed class Deployable : MonoBehaviour
    {
        public static readonly List<Deployable> All = new List<Deployable>();

        public Soldier Owner;
        public Team Team;
        public GadgetKind Kind;
        float life, pulse;

        public static void Place(Soldier owner, GadgetKind kind, Vector3 position)
        {
            // Höchstens zwei Sprengladungen, sonst ein Stück je Art
            int allowed = kind == GadgetKind.Sprengladung ? 2 : 1;
            var mine = All.FindAll(d => d.Owner == owner && d.Kind == kind);
            for (int i = 0; i <= mine.Count - allowed; i++) mine[i].Remove();

            var item = new GameObject(ClassKit.GadgetName(kind)).AddComponent<Deployable>();
            item.transform.position = position;
            item.Owner = owner;
            item.Team = owner.Team;
            item.Kind = kind;
            item.life = kind == GadgetKind.Einstiegsfunk || kind == GadgetKind.Sprengladung ? 120f : 30f;
            All.Add(item);

            var t = item.transform;
            var team = Soldier.TeamColor(owner.Team);
            switch (kind)
            {
                case GadgetKind.Sanitaetsbeutel:
                    Build.Box("Beutel", t, new Vector3(0, 0.14f, 0), new Vector3(0.5f, 0.28f, 0.34f), Color.white, false);
                    Build.Box("Kreuz", t, new Vector3(0, 0.29f, 0), new Vector3(0.26f, 0.02f, 0.09f), Color.red, false);
                    Build.Box("Kreuz", t, new Vector3(0, 0.29f, 0), new Vector3(0.09f, 0.02f, 0.26f), Color.red, false);
                    break;
                case GadgetKind.Munitionskiste:
                    Build.Box("Kiste", t, new Vector3(0, 0.18f, 0), new Vector3(0.6f, 0.36f, 0.4f), new Color(0.3f, 0.34f, 0.2f), false);
                    Build.Box("Band", t, new Vector3(0, 0.37f, 0), new Vector3(0.62f, 0.03f, 0.08f), Color.yellow, false);
                    break;
                case GadgetKind.Einstiegsfunk:
                    Build.Box("Sender", t, new Vector3(0, 0.15f, 0), new Vector3(0.4f, 0.3f, 0.3f), team, false);
                    Build.Box("Antenne", t, new Vector3(0, 0.75f, 0), new Vector3(0.03f, 0.9f, 0.03f), Color.black, false);
                    break;
                case GadgetKind.Bewegungssensor:
                    Build.Box("Sensor", t, new Vector3(0, 0.1f, 0), new Vector3(0.24f, 0.2f, 0.24f), team, false);
                    Build.Box("Auge", t, new Vector3(0, 0.23f, 0), new Vector3(0.1f, 0.07f, 0.1f), Color.green, false);
                    break;
                default:
                    Build.Box("Ladung", t, new Vector3(0, 0.08f, 0), new Vector3(0.34f, 0.16f, 0.24f), new Color(0.8f, 0.75f, 0.55f), false);
                    Build.Box("Licht", t, new Vector3(0, 0.18f, 0), new Vector3(0.05f, 0.05f, 0.05f), Color.red, false);
                    break;
            }
        }

        void Update()
        {
            life -= Time.deltaTime;
            if (life <= 0f) { Remove(); return; }
            pulse -= Time.deltaTime;
            if (pulse > 0f) return;
            pulse = 1f;

            foreach (var soldier in Match.Instance.Soldiers)
            {
                if (!soldier.OnFoot) continue;
                float distance = Vector3.Distance(soldier.transform.position, transform.position);
                bool ally = soldier.Team == Team;
                if (Kind == GadgetKind.Sanitaetsbeutel && ally && distance < 3.5f) soldier.Health.Heal(15f);
                if (Kind == GadgetKind.Munitionskiste && ally && distance < 3.5f) Resupply(soldier);
                if (Kind == GadgetKind.Bewegungssensor && !ally && distance < 24f) soldier.SpottedUntil = Mathf.Max(soldier.SpottedUntil, Time.time + 1.5f);
                // Gegner zerstören den Sender, wenn sie ihn finden
                if (Kind == GadgetKind.Einstiegsfunk && !ally && distance < 2.5f) { Remove(); return; }
            }
        }

        static void Resupply(Soldier soldier)
        {
            soldier.Primary.Resupply();
            soldier.Sidearm.Resupply();
            soldier.Rockets = Mathf.Min(3, soldier.Rockets + 1);
            soldier.Grenades = Mathf.Min(soldier.Kit.Grenades, soldier.Grenades + 1);
        }

        public void Explode()
        {
            var position = transform.position + Vector3.up * 0.2f;
            Remove();
            if (Owner != null) Combat.Explode(position, 5.5f, 140f, 520f, Owner);
        }

        public void Remove()
        {
            All.Remove(this);
            Destroy(gameObject);
        }
    }

    /// <summary>Granate und Rakete: eigene Flugbahn, per Strahl auf Treffer geprüft.</summary>
    public sealed class Projectile : MonoBehaviour
    {
        public static readonly List<Projectile> Active = new List<Projectile>();

        void OnEnable() => Active.Add(this);
        void OnDisable() => Active.Remove(this);

        Soldier owner;
        Vehicle from;
        Vector3 velocity;
        float gravity, fuse, radius, damage, vehicleDamage;
        bool onImpact;

        public static void Launch(Soldier owner, Vector3 position, Vector3 velocity, float gravity, float fuse, bool onImpact,
            float radius, float damage, float vehicleDamage, Vector3 size)
        {
            var body = Build.Box("Geschoss", null, position, size, new Color(0.18f, 0.2f, 0.14f), false);
            var projectile = body.AddComponent<Projectile>();
            projectile.owner = owner;
            projectile.from = owner.Vehicle;
            projectile.velocity = velocity;
            projectile.gravity = gravity;
            projectile.fuse = fuse;
            projectile.onImpact = onImpact;
            projectile.radius = radius;
            projectile.damage = damage;
            projectile.vehicleDamage = vehicleDamage;
            body.transform.rotation = Quaternion.LookRotation(velocity);
        }

        void Update()
        {
            float dt = Time.deltaTime;
            if (dt <= 0f) return;
            fuse -= dt;
            velocity += Vector3.down * gravity * dt;
            var step = velocity * dt;
            var position = transform.position;
            if (Combat.Trace(owner, position, step.normalized, step.magnitude, out var hit)
                && (from == null || hit.collider.GetComponentInParent<Vehicle>() != from))
            {
                if (onImpact) { Blow(hit.point + hit.normal * 0.15f); return; }
                transform.position = hit.point + hit.normal * 0.1f;
                velocity = Vector3.Reflect(velocity, hit.normal) * 0.4f;
            }
            else transform.position = position + step;
            if (fuse <= 0f) Blow(transform.position);
        }

        void Blow(Vector3 position)
        {
            Destroy(gameObject);
            if (owner != null) Combat.Explode(position, radius, damage, vehicleDamage, owner);
        }
    }
}
