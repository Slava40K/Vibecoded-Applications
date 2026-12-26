using System;
using UnityEngine;

namespace Frontkante.Game
{
    /// <summary>Trefferberechnung per Strahl, für Spieler und Bots gleich.</summary>
    public static class Combat
    {
        static readonly RaycastHit[] hits = new RaycastHit[32];

        /// <summary>Erster Treffer entlang des Strahls, der nicht der Schütze selbst ist.</summary>
        public static bool Trace(Soldier shooter, Vector3 origin, Vector3 direction, float range, out RaycastHit result)
        {
            int count = Physics.RaycastNonAlloc(origin, direction, hits, range, ~0, QueryTriggerInteraction.Collide);
            result = default(RaycastHit);
            float best = float.MaxValue;
            for (int i = 0; i < count; i++)
            {
                // Die Bewegungskapsel des Spielers ist keine Trefferzone
                if (hits[i].distance >= best || hits[i].collider is CharacterController) continue;
                var soldier = hits[i].collider.GetComponentInParent<Soldier>();
                if (soldier != null && (soldier == shooter || !soldier.Alive)) continue;
                best = hits[i].distance;
                result = hits[i];
            }
            return best < float.MaxValue;
        }

        public static bool CanSee(Soldier from, Soldier target)
        {
            var delta = target.Chest - from.Eye;
            if (!Trace(from, from.Eye, delta.normalized, delta.magnitude + 0.5f, out var hit)) return false;
            return hit.collider.GetComponentInParent<Soldier>() == target;
        }

        public static Vector3 Spread(Vector3 direction, float degrees)
        {
            var offset = UnityEngine.Random.insideUnitCircle * Mathf.Tan(degrees * Mathf.Deg2Rad);
            var look = Quaternion.LookRotation(direction);
            return (look * new Vector3(offset.x, offset.y, 1f)).normalized;
        }

        /// <summary>Gibt einen Schuss ab. onHit meldet (Ziel, Kopftreffer, getötet).</summary>
        public static Vector3 Fire(Soldier shooter, Vector3 origin, Vector3 direction, float damageFactor,
            Action<Soldier, bool, bool> onHit = null)
        {
            const float range = 300f;
            if (!Trace(shooter, origin, direction, range, out var hit)) return origin + direction * range;

            var target = hit.collider.GetComponentInParent<Soldier>();
            if (target != null && target.Team != shooter.Team && target.Alive)
            {
                bool headshot = target.IsHead(hit.collider);
                float damage = shooter.Weapon.Stats.DamageAt(hit.distance, headshot) * damageFactor;
                target.LastHitTime = Time.time;
                target.LastHitFrom = shooter.transform.position;
                bool killed = target.Health.Damage(damage);
                if (killed) Match.Instance.OnKill(shooter, target, headshot);
                onHit?.Invoke(target, headshot, killed);
            }
            return hit.point;
        }
    }
}
