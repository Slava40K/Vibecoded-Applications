using System;

namespace Frontkante.Core
{
    /// <summary>Lebenspunkte mit Erholung nach einer Pause ohne Treffer.</summary>
    public sealed class Health
    {
        public const float Max = 100f;
        public const float RegenDelay = 5f;
        public const float RegenPerSecond = 12f;

        public float Current { get; private set; } = Max;
        public bool Dead => Current <= 0f;
        float sinceHit;

        public void Reset()
        {
            Current = Max;
            sinceHit = 0f;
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
            if (sinceHit >= RegenDelay) Current = Math.Min(Max, Current + RegenPerSecond * dt);
        }
    }
}
