# Panzerabwehrkanone (Pak)

Stand: 22.12.2026, Cloud-Sitzung (Rollen Graphics-Modelling und Gameplay-Logic).
Auftrag des Nutzers: „Modelliere die Panzerabwehrkanone und gib ihr Funktionalität mit Schießen. Sie soll automatisch auf feindliche Panzer schießen; falls keine Panzer da sind, soll sie auf Infanterie schießen."

## 1. Was es gibt

| Typ | Partei | Modell | Kampfwerte |
|---|---|---|---|
| 7,5-cm-Pak 40 | deutsch | niedrig, doppelter abgewinkelter Schild, Kastenholme, Mündungsbremse, Panzergrau | wie 7,5-cm-KwK 40 (`TankGuns` `kwk40`) |
| 76-mm-Kanone ZiS-3 | sowjetisch | höherer Schild mit gewellter Oberkante, Rohrholme, Mündungsbremse, Grün 4BO | wie 76-mm-F-34 (`TankGuns` `f34`) |

Beide Geschütze verschießen dieselbe Munition wie die Kanone des Panzer IV bzw. des T-34. Deshalb teilen sie sich deren Kampfwerte und Klänge (Reichweite rund 300 m, Durchschlag, Sprengwirkung, Ladezeit). Es gibt keine eigenen Zahlen, die man doppelt pflegen müsste.

## 2. Verhalten

1. **Fest:** Das Geschütz steht an seinem Platz und bewegt sich nicht. Es schwenkt nur in seinem Seitenrichtbereich (Pak 40 ±32,5°, ZiS-3 ±27°) und hebt oder senkt das Rohr. Ziele in der Flanke oder im Rücken kann es nicht bekämpfen: Wer es umgeht, ist sicher. Ausnahme: Mit `full_circle` (am Feldquartier, erhöhte Drehstände) dreht sich das ganze Geschütz samt Lafette um 360°, und die Bedienung läuft auf ihren Plätzen mit (`SoldierInCoverState`).
2. **Zielwahl:** zuerst der nächste gegnerische Panzer, den es bekämpfen kann (in Reichweite, im Richtbereich, freie Schussbahn). Nur wenn kein Panzer bekämpfbar ist, der nächste bekannte gegnerische Soldat.
3. **Munition:** Panzergranate auf Panzer (Trefferwurf nach Entfernung, dann entscheidet die Panzerung wie beim Panzerkampf). Sprenggranate auf Soldaten (Einschlag am Boden mit Streuung, Wirkung wie eine große Handgranate).
4. **Aufklärung:** Panzer in Kampfentfernung gelten als bekannt. Soldaten bekämpft das Geschütz nur, wenn ein Trupp der eigenen Partei sie gerade sieht.
5. **Bedienung:** Das Geschütz feuert nur, solange mindestens ein lebender Soldat der eigenen Partei höchstens 4 m neben ihm steht. Mit einem Mann dauert das Laden 1,6-mal so lang, ab zwei Mann normal. Fällt die Bedienung, schweigt es. Rückt ein eigener Trupp nach, feuert es wieder.
6. **Sicherheit:** keine Sprenggranate auf Ziele näher als die Mindestentfernung der Kanone und nicht neben eigene Soldaten. Nie auf die eigene Partei.
7. **Feuerverbot:** `set_hold_fire(true)` lässt das Geschütz schweigen.

## 3. Aufbau im Code

```
AntiTankGun (Node3D, Gruppe "at_guns")          scripts/emplacements/anti_tank_gun.gd
├─ Visual (AtGunVisual)                         scripts/graphics/guns/at_gun_visual.gd
├─ Body (StaticBody3D, Ebene WORLD, Metall)
└─ CrewPosts/Post0, Post1 (CoverPoint)          Plätze der Bedienung hinter dem Schild
```

| Klasse | Aufgabe | Muster |
|---|---|---|
| `AtGunBlueprint` | Maße, Drehpunkte, Richtbereich, Kanone je Typ | Factory Method, Flyweight |
| `AtGunMeshBuilder`, `AtGunMeshLibrary`, `AtGunParts` | Bauteile des Modells, je Typ einmal gebaut | Builder, Flyweight |
| `AtGunVisual` | Modell mit Seitenrichtung, Rohrerhöhung, Rücklauf, Mündungsfeuer | |
| `AntiTankGun` | die Einheit: setzt alles zusammen, Abfragen, Schussbahn | Fabrikmethoden `create`, `create_for` |
| `AtGunMount` | Richtantrieb mit begrenzter Geschwindigkeit | |
| `AtGunFireControl` | Ablauf: suchen, richten, anvisieren, feuern, laden | |
| `AtGunTargetSelector`, `ArmorFirstTargetSelector` | Zielwahl „Panzer zuerst" | Strategy |
| `AtGunCrew` | wer das Geschütz bedient | |

Wiederverwendet aus dem Panzerkampf: `TankGuns`/`TankGunData`, `WeaponHandler`, `TankShell`, `ShellBlastEffect`, `ShellPenetratorEffect`, `ShellImpactEffect`, `MountedShotResolver`, `LineOfSight`, `CombatTarget`, `TankMuzzleBlast`. Schüsse und Explosionen laufen über `GameEvents` (`shot_fired`, `bullet_path`, `explosion`), Klang und Effekte hören dort wie bei den Panzern zu.

Szenen zum Aufstellen im Editor: `scenes/emplacements/at_gun_pak40.tscn`, `scenes/emplacements/at_gun_zis3.tscn`. Im Code: `AntiTankGun.create_for(faction)`.

## 4. Offene Punkte

- Das Geschütz selbst ist nicht zerstörbar. Ausgeschaltet wird es über die Bedienung. Ein Volltreffer einer Panzergranate könnte es später zerstören.
- Der Gegner kann ein verwaistes Geschütz nicht übernehmen (Vorschlag aus `konzepte/field_hq.md`, Abschnitt 5.1).
- Die Feuerleitung ist eine eigene Klasse neben `TankWeaponStation`/`TankMainGun`, weil diese fest an `Tank` gebunden sind. Eine gemeinsame Basis (Waffenträger) würde die doppelte Logik zusammenführen.
- Panzer der Gegner-KI weichen dem Schussfeld nicht gezielt aus.
- Kein eigener Klang für das Bedienen (Verschluss, Kommandos).

## 5. Tests

- `tests/unit/test_at_gun_models.gd`: Baupläne, Bauteile, Richtbereich, Zielwinkel, Rücklauf.
- `tests/integration/test_anti_tank_gun.gd`: Aufbau, Bedienung, Zielwahl, Richtbereich, Schussbahn, Sprenggranate, Feuerverbot, Laden.
