using System;
using UnityEngine;
using Frontline64.Core;

namespace Frontline64.Game
{
    /// <summary>Trefferberechnung per Strahl und Explosionen, für Spieler und Bots gleich.</summary>
    public static class Combat
    {
        static readonly RaycastHit[] hits = new RaycastHit[48];

        /// <summary>Erster Treffer entlang des Strahls, der nicht der Schütze oder sein Fahrzeug ist.</summary>
        public static bool Trace(Soldier shooter, Vector3 origin, Vector3 direction, float range, out RaycastHit result)
        {
            int count = Physics.RaycastNonAlloc(origin, direction, hits, range, ~0, QueryTriggerInteraction.Collide);
            result = default(RaycastHit);
            float best = float.MaxValue;
            var ownVehicle = shooter != null ? shooter.Vehicle : null;
            for (int i = 0; i < count; i++)
            {
                // Bewegungskapseln sind keine Trefferzonen
                if (hits[i].distance >= best || hits[i].collider is CharacterController) continue;
                var soldier = hits[i].collider.GetComponentInParent<Soldier>();
                if (soldier != null && (soldier == shooter || !soldier.Alive)) continue;
                if (ownVehicle != null && hits[i].collider.GetComponentInParent<Vehicle>() == ownVehicle) continue;
                best = hits[i].distance;
                result = hits[i];
            }
            return best < float.MaxValue;
        }

        /// <summary>Freie Sicht auf einen Punkt: nur feste Welt zählt, keine Soldaten.</summary>
        public static bool Clear(Vector3 from, Vector3 to)
        {
            var delta = to - from;
            int count = Physics.RaycastNonAlloc(from, delta.normalized, hits, delta.magnitude, ~0, QueryTriggerInteraction.Ignore);
            for (int i = 0; i < count; i++)
                if (!(hits[i].collider is CharacterController)) return false;
            return true;
        }

        public static bool CanSee(Soldier from, Soldier target)
        {
            var origin = from.Vehicle != null ? from.Vehicle.SightPoint : from.Eye;
            var goal = target.Vehicle != null ? target.Vehicle.Center : target.Chest;
            var delta = goal - origin;
            if (!Trace(from, origin, delta.normalized, delta.magnitude + 0.5f, out var hit)) return false;
            if (target.Vehicle != null) return hit.collider.GetComponentInParent<Vehicle>() == target.Vehicle;
            return hit.collider.GetComponentInParent<Soldier>() == target;
        }

        public static Vector3 Spread(Vector3 direction, float degrees)
        {
            var offset = UnityEngine.Random.insideUnitCircle * Mathf.Tan(degrees * Mathf.Deg2Rad);
            var look = Quaternion.LookRotation(direction);
            return (look * new Vector3(offset.x, offset.y, 1f)).normalized;
        }

        /// <summary>Gibt einen Schuss ab und liefert den Trefferpunkt. onHit meldet (Kopftreffer, getötet).</summary>
        public static Vector3 Fire(Soldier shooter, WeaponStats stats, Vector3 origin, Vector3 direction, float damageFactor,
            Action<bool, bool> onHit = null)
        {
            const float range = 400f;
            if (!Trace(shooter, origin, direction, range, out var hit)) return origin + direction * range;

            var target = hit.collider.GetComponentInParent<Soldier>();
            if (target != null && target.Team != shooter.Team)
            {
                bool headshot = target.IsHead(hit.collider);
                bool killed = Hurt(target, stats.DamageAt(hit.distance, headshot) * damageFactor, shooter, shooter.transform.position, headshot);
                onHit?.Invoke(headshot, killed);
            }
            var vehicle = hit.collider.GetComponentInParent<Vehicle>();
            if (vehicle != null && vehicle.Occupied && vehicle.Team != shooter.Team && vehicle.Stats.BulletFactor > 0f)
            {
                vehicle.Damage(stats.BodyDamage * vehicle.Stats.BulletFactor * damageFactor, shooter);
                onHit?.Invoke(false, vehicle.Destroyed);
            }
            return hit.point;
        }

        public static bool Hurt(Soldier target, float damage, Soldier attacker, Vector3 from, bool headshot)
        {
            if (!target.Alive || damage <= 0f) return false;
            target.LastHitTime = Time.time;
            target.LastHitFrom = from;
            if (!target.Health.Damage(damage)) return false;
            Match.Instance.OnKill(attacker, target, headshot);
            return true;
        }

        public static void Explode(Vector3 center, float radius, float damage, float vehicleDamage, Soldier attacker)
        {
            Effects.Blast(center, radius);
            foreach (var soldier in Match.Instance.Soldiers)
            {
                if (!soldier.OnFoot) continue;
                if (soldier != attacker && soldier.Team == attacker.Team) continue;
                float amount = Explosion.Damage(damage, Vector3.Distance(center, soldier.Chest), radius) * soldier.Kit.ExplosionFactor;
                if (amount <= 0f || !Clear(center + Vector3.up * 0.2f, soldier.Chest)) continue;
                Hurt(soldier, amount, attacker, center, false);
            }
            foreach (var vehicle in Match.Instance.Vehicles)
            {
                if (vehicle.Destroyed || (vehicle.Occupied && vehicle.Team == attacker.Team)) continue;
                float distance = Vector3.Distance(center, vehicle.ClosestPoint(center));
                vehicle.Damage(Explosion.Damage(vehicleDamage, distance, Mathf.Max(2f, radius * 0.6f)), attacker);
            }
        }
    }
}
