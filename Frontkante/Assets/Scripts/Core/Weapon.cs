using System;

namespace Frontkante.Core
{
    public sealed class WeaponStats
    {
        public string Name;
        public int MagazineSize;
        public int ReserveAmmo;
        public float RoundsPerMinute;
        public float ReloadSeconds;
        public float BodyDamage;
        public float HeadMultiplier;
        public float FalloffStart;
        public float FalloffEnd;
        public float MinDamageFactor;
        public float HipSpreadDegrees;
        public float AimSpreadDegrees;
        public float RecoilDegrees;

        public static WeaponStats AssaultRifle()
        {
            return new WeaponStats
            {
                Name = "SG-4 Sturmgewehr",
                MagazineSize = 30, ReserveAmmo = 150,
                RoundsPerMinute = 650f, ReloadSeconds = 2.3f,
                BodyDamage = 25f, HeadMultiplier = 2f,
                FalloffStart = 25f, FalloffEnd = 75f, MinDamageFactor = 0.6f,
                HipSpreadDegrees = 2.4f, AimSpreadDegrees = 0.35f, RecoilDegrees = 0.55f
            };
        }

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
}
