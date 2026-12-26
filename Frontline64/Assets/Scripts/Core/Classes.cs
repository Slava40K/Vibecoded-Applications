namespace Frontline64.Core
{
    public enum ClassKind { Sturm = 0, Pionier = 1, Versorger = 2, Aufklaerer = 3 }

    public enum GadgetKind { Sanitaetsbeutel, Defibrillator, Raketenwerfer, Reparaturgeraet, Munitionskiste, Sprengladung, Einstiegsfunk, Bewegungssensor }

    /// <summary>Ausrüstung je Klasse: eine Waffe je Kategorie, zwei Gadgets, eine Fähigkeit.</summary>
    public sealed class ClassKit
    {
        public ClassKind Kind;
        public string Name;
        public string Ability;
        public WeaponStats Primary;
        public WeaponStats Sidearm;
        public GadgetKind GadgetA;
        public GadgetKind GadgetB;
        public int Grenades = 1;
        public float RegenFactor = 1f;
        public float ExplosionFactor = 1f;
        public float ReloadFactor = 1f;
        public float SpotSeconds = 6f;

        public static readonly ClassKit[] All = { Create(ClassKind.Sturm), Create(ClassKind.Pionier), Create(ClassKind.Versorger), Create(ClassKind.Aufklaerer) };

        public static ClassKit Of(ClassKind kind) => All[(int)kind];

        static ClassKit Create(ClassKind kind)
        {
            switch (kind)
            {
                case ClassKind.Sturm:
                    return new ClassKit
                    {
                        Kind = kind, Name = "Sturm", Ability = "Zäh: erholt sich schneller",
                        RegenFactor = 1.6f,
                        GadgetA = GadgetKind.Sanitaetsbeutel, GadgetB = GadgetKind.Defibrillator,
                        Primary = Gun("SG-4 Sturmgewehr", 30, 150, 650, 2.3f, 25, 25, 75, 0.6f, 2.4f, 0.35f, 0.55f),
                        Sidearm = Pistol("P-9 Pistole", 15, 60, 400, 1.6f, 26)
                    };
                case ClassKind.Pionier:
                    return new ClassKit
                    {
                        Kind = kind, Name = "Pionier", Ability = "Splitterweste: weniger Sprengschaden",
                        ExplosionFactor = 0.65f,
                        GadgetA = GadgetKind.Raketenwerfer, GadgetB = GadgetKind.Reparaturgeraet,
                        Primary = Gun("KR-7 Karabiner", 30, 150, 780, 2.0f, 22, 15, 55, 0.55f, 1.9f, 0.45f, 0.5f),
                        Sidearm = Pistol("MP-2 Reihenfeuerpistole", 20, 80, 900, 1.9f, 17, true)
                    };
                case ClassKind.Versorger:
                    return new ClassKit
                    {
                        Kind = kind, Name = "Versorger", Ability = "Vorrat: zwei Granaten, lädt schneller nach",
                        Grenades = 2, ReloadFactor = 0.8f,
                        GadgetA = GadgetKind.Munitionskiste, GadgetB = GadgetKind.Sprengladung,
                        Primary = Gun("LMG-9 Maschinengewehr", 100, 200, 600, 5.2f, 24, 35, 90, 0.7f, 3.6f, 0.6f, 0.45f),
                        Sidearm = Pistol("R-6 Revolver", 6, 36, 180, 2.4f, 45)
                    };
                default:
                    var rifle = Gun("SR-2 Präzisionsgewehr", 5, 35, 48, 3.0f, 85, 80, 250, 0.75f, 5f, 0.02f, 3.5f);
                    rifle.HeadMultiplier = 2.5f;
                    rifle.AimFieldOfView = 18f;
                    rifle.Automatic = false;
                    return new ClassKit
                    {
                        Kind = ClassKind.Aufklaerer, Name = "Aufklärer", Ability = "Adlerauge: Markierungen halten doppelt so lange",
                        SpotSeconds = 12f,
                        GadgetA = GadgetKind.Einstiegsfunk, GadgetB = GadgetKind.Bewegungssensor,
                        Primary = rifle,
                        Sidearm = Pistol("K-45 Kompaktpistole", 8, 48, 350, 1.5f, 34)
                    };
            }
        }

        static WeaponStats Gun(string name, int magazine, int reserve, float rpm, float reload, float damage,
            float falloffStart, float falloffEnd, float minimum, float hip, float aim, float recoil)
        {
            return new WeaponStats
            {
                Name = name, MagazineSize = magazine, ReserveAmmo = reserve, RoundsPerMinute = rpm, ReloadSeconds = reload,
                BodyDamage = damage, FalloffStart = falloffStart, FalloffEnd = falloffEnd, MinDamageFactor = minimum,
                HipSpreadDegrees = hip, AimSpreadDegrees = aim, RecoilDegrees = recoil
            };
        }

        static WeaponStats Pistol(string name, int magazine, int reserve, float rpm, float reload, float damage, bool automatic = false)
        {
            var pistol = Gun(name, magazine, reserve, rpm, reload, damage, 12, 40, 0.5f, 1.8f, 0.6f, 0.9f);
            pistol.Automatic = automatic;
            pistol.AimFieldOfView = 60f;
            return pistol;
        }

        public static string GadgetName(GadgetKind gadget)
        {
            switch (gadget)
            {
                case GadgetKind.Sanitaetsbeutel: return "Sanitätsbeutel";
                case GadgetKind.Defibrillator: return "Defibrillator";
                case GadgetKind.Raketenwerfer: return "Raketenwerfer";
                case GadgetKind.Reparaturgeraet: return "Reparaturgerät";
                case GadgetKind.Munitionskiste: return "Munitionskiste";
                case GadgetKind.Sprengladung: return "Sprengladung";
                case GadgetKind.Einstiegsfunk: return "Einstiegsfunk";
                default: return "Bewegungssensor";
            }
        }
    }
}
