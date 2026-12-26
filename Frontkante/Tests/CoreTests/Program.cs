using System;
using Frontkante.Core;

int failed = 0, total = 0;
void Check(bool ok, string what)
{
    total++;
    if (ok) return;
    failed++;
    Console.WriteLine("FEHLER: " + what);
}

var stats = WeaponStats.AssaultRifle();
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

Check(stats.DamageAt(5, false) == 25f, "voller Schaden nah");
Check(Math.Abs(stats.DamageAt(200, false) - 15f) < 0.001f, "Mindestschaden fern");
Check(stats.DamageAt(5, true) == 50f, "Kopftreffer doppelt");

var health = new Health();
Check(!health.Damage(60) && health.Current == 40, "Schaden ohne Tod");
health.Tick(4.9f);
Check(health.Current == 40, "keine Erholung direkt nach Treffer");
health.Tick(1f);
Check(health.Current > 40, "Erholung nach Pause");
Check(health.Damage(500) && health.Dead && health.Current == 0, "tödlicher Treffer");
Check(!health.Damage(10), "Tote sterben nicht zweimal");
health.Tick(20);
Check(health.Dead, "Tote erholen sich nicht");

var score = new Scoreboard(2);
score.AddKill(Team.Rot);
Check(score.Winner == null, "noch kein Sieger");
score.AddKill(Team.Rot);
score.AddKill(Team.Blau);
Check(score.Winner == Team.Rot && score.Kills(Team.Blau) == 0, "nach dem Sieg zählt nichts mehr");

Console.WriteLine($"{total - failed}/{total} Prüfungen bestanden");
return failed == 0 ? 0 : 1;
