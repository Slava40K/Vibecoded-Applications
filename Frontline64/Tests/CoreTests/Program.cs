using System;
using System.Linq;
using Frontline64.Core;

int failed = 0, total = 0;
void Check(bool ok, string what)
{
    total++;
    if (ok) return;
    failed++;
    Console.WriteLine("FEHLER: " + what);
}

var stats = ClassKit.Of(ClassKind.Sturm).Primary;
var weapon = new WeaponState(stats);
Check(weapon.TryFire() && weapon.InMagazine == 29, "erster Schuss verbraucht eine Patrone");
Check(!weapon.TryFire(), "Feuerrate sperrt den sofortigen zweiten Schuss");
weapon.Tick(0.1f);
Check(weapon.TryFire(), "nach der Schusspause wieder feuerbereit");
Check(weapon.StartReload() && weapon.Reloading, "Nachladen beginnt");
Check(!weapon.TryFire(), "beim Nachladen kein Schuss");
weapon.Tick(stats.ReloadSeconds + 0.01f);
Check(weapon.InMagazine == 30 && weapon.Reserve == 148, "Magazin aus der Reserve gefüllt");
Check(!weapon.StartReload(), "volles Magazin wird nicht nachgeladen");
weapon.Resupply();
Check(weapon.Reserve == 150, "Nachschub nur bis zum Startvorrat");
Check(stats.DamageAt(5, false) == 25f, "voller Schaden nah");
Check(Math.Abs(stats.DamageAt(200, false) - 15f) < 0.001f, "Mindestschaden fern");
Check(stats.DamageAt(5, true) == 50f, "Kopftreffer doppelt");

Check(Explosion.Damage(90, 0, 6) == 90, "Explosion voll in der Mitte");
Check(Explosion.Damage(90, 4, 6) == 45, "Explosion nimmt nach außen ab");
Check(Explosion.Damage(90, 6, 6) == 0, "außerhalb kein Schaden");

var health = new Health();
Check(!health.Damage(60) && health.Current == 40, "Schaden ohne Tod");
health.Tick(5.9f);
Check(health.Current == 40, "keine Erholung direkt nach Treffer");
health.Tick(1f);
Check(health.Current > 40, "Erholung nach Pause");
Check(health.Damage(500) && health.Dead && health.Current == 0, "tödlicher Treffer");
Check(!health.Damage(10), "Tote sterben nicht zweimal");
health.Heal(50);
health.Tick(20);
Check(health.Dead, "Tote erholen sich nicht");
health.Revive(60);
Check(!health.Dead && health.Current == 60, "Wiederbelebung");

Check(ClassKit.All.Length == 4 && ClassKit.All.Select(k => k.Primary.Name).Distinct().Count() == 4, "jede Klasse hat eine eigene Hauptwaffe");
Check(ClassKit.All.Select(k => k.Sidearm.Name).Distinct().Count() == 4, "jede Klasse hat eine eigene Seitenwaffe");
Check(ClassKit.All.SelectMany(k => new[] { k.GadgetA, k.GadgetB }).Distinct().Count() == 8, "acht verschiedene Gadgets");

var flag = new FlagState(Team.Rot);
flag.Tick(2, 2, 100);
Check(flag.Owner == Team.Rot && flag.Control == -1, "Gleichstand bewegt nichts");
flag.Tick(1, 0, 12);
Check(flag.Owner == Team.Rot, "noch nicht neutralisiert");
flag.Tick(1, 0, 12);
Check(flag.Owner == null, "erst neutral");
flag.Tick(4, 0, 10);
Check(flag.Owner == Team.Blau, "dann erobert");
flag.Tick(0, 1, 5);
flag.Tick(0, 0, 100);
Check(flag.Owner == Team.Blau && flag.Control == 1, "verlassene Flagge erholt sich");

var tickets = new Tickets(10);
tickets.Death(Team.Blau);
Check(tickets.Left(Team.Blau) == 9, "Tod kostet ein Ticket");
tickets.Revive(Team.Blau);
Check(tickets.Left(Team.Blau) == 10, "Wiederbelebung gibt es zurück");
tickets.Bleed(3, 1, 10);
Check(tickets.Left(Team.Rot) == 3 && tickets.Left(Team.Blau) == 10, "Ticketverlust nur für die Minderheit");
tickets.Bleed(5, 0, 100);
Check(tickets.Winner == Team.Blau && tickets.Left(Team.Rot) == 0, "Sieg bei null Tickets");
tickets.Death(Team.Blau);
Check(tickets.Left(Team.Blau) == 10, "nach dem Sieg zählt nichts mehr");

Console.WriteLine($"{total - failed}/{total} Prüfungen bestanden");
return failed == 0 ? 0 : 1;
