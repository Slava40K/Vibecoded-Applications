using System;

namespace Frontline64.Core
{
    /// <summary>Lebenspunkte mit Erholung nach einer Pause ohne Treffer.</summary>
    public sealed class Health
    {
        public const float Max = 100f;
        public const float RegenDelay = 6f;
        public const float RegenPerSecond = 8f;

        public float RegenFactor = 1f;
        public float Current { get; private set; } = Max;
        public bool Dead => Current <= 0f;
        float sinceHit;

        public void Reset() => Revive(Max);

        public void Revive(float amount)
        {
            Current = Math.Min(Max, amount);
            sinceHit = 0f;
        }

        public void Kill() => Current = 0f;

        public void Heal(float amount)
        {
            if (!Dead) Current = Math.Min(Max, Current + amount);
        }

        /// <summary>Gibt true zurück, wenn genau dieser Treffer getötet hat.</summary>
        public bool Damage(float amount)
        {
            if (Dead || amount <= 0f) return false;
            Current = Math.Max(0f, Current - amount);
            sinceHit = 0f;
            return Dead;
        }

        public void Tick(float dt)
        {
            if (Dead) return;
            sinceHit += dt;
            if (sinceHit >= RegenDelay / RegenFactor) Heal(RegenPerSecond * RegenFactor * dt);
        }
    }
}
