using System;

namespace Frontline64.Core
{
    public sealed class WeaponStats
    {
        public string Name;
        public int MagazineSize;
        public int ReserveAmmo;
        public float RoundsPerMinute;
        public float ReloadSeconds;
        public float BodyDamage;
        public float HeadMultiplier = 2f;
        public float FalloffStart;
        public float FalloffEnd;
        public float MinDamageFactor;
        public float HipSpreadDegrees;
        public float AimSpreadDegrees;
        public float RecoilDegrees;
        public float AimFieldOfView = 50f;
        public bool Automatic = true;

        public float DamageAt(float distance, bool headshot)
        {
            float t = (distance - FalloffStart) / Math.Max(0.001f, FalloffEnd - FalloffStart);
            t = Math.Min(1f, Math.Max(0f, t));
            float damage = BodyDamage * (1f + (MinDamageFactor - 1f) * t);
            return headshot ? damage * HeadMultiplier : damage;
        }
    }

    /// <summary>Magazin, Feuerrate und Nachladen. Die Zeit wird von außen hineingegeben.</summary>
    public sealed class WeaponState
    {
        public readonly WeaponStats Stats;
        public int InMagazine { get; private set; }
        public int Reserve { get; private set; }
        public bool Reloading { get; private set; }

        float cooldown;
        float reloadLeft;

        public WeaponState(WeaponStats stats)
        {
            Stats = stats;
            Refill();
        }

        public void Refill()
        {
            InMagazine = Stats.MagazineSize;
            Reserve = Stats.ReserveAmmo;
            Reloading = false;
            cooldown = 0f;
            reloadLeft = 0f;
        }

        /// <summary>Munitionskiste: ein Magazin zurück, höchstens bis zum Startvorrat.</summary>
        public void Resupply() => Reserve = Math.Min(Stats.ReserveAmmo, Reserve + Stats.MagazineSize);

        /// <summary>Waffenwechsel bricht das Nachladen ab.</summary>
        public void CancelReload() => Reloading = false;

        public void Tick(float dt)
        {
            if (cooldown > 0f) cooldown -= dt;
            if (!Reloading) return;
            reloadLeft -= dt;
            if (reloadLeft > 0f) return;
            int moved = Math.Min(Stats.MagazineSize - InMagazine, Reserve);
            InMagazine += moved;
            Reserve -= moved;
            Reloading = false;
        }

        public bool TryFire()
        {
            if (Reloading || cooldown > 0f || InMagazine <= 0) return false;
            InMagazine--;
            cooldown = 60f / Stats.RoundsPerMinute;
            return true;
        }

        public bool StartReload()
        {
            if (Reloading || Reserve <= 0 || InMagazine >= Stats.MagazineSize) return false;
            Reloading = true;
            reloadLeft = Stats.ReloadSeconds;
            return true;
        }
    }

    public static class Explosion
    {
        /// <summary>Voller Schaden im inneren Drittel, danach linear bis zum Rand auf null.</summary>
        public static float Damage(float maximum, float distance, float radius)
        {
            if (distance >= radius) return 0f;
            float inner = radius / 3f;
            if (distance <= inner) return maximum;
            return maximum * (radius - distance) / (radius - inner);
        }
    }
}
