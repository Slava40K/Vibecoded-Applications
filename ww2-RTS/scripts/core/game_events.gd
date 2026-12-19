extends Node
## Autoload "GameEvents": zentraler Ereignisbus des Spiels.
##
## Entwurfsmuster: [b]Observer[/b] (über Godot-Signale) in Verbindung mit
## [b]Singleton[/b] (Autoload). Sender und Empfänger kennen sich nicht
## gegenseitig, sondern nur diesen Bus. Das entkoppelt z. B. zerstörbare
## Objekte von der Wegfindung.
##
## Regeln:
## - Nur Ereignisse, die mehrere unabhängige Systeme betreffen, gehören hierher.
## - Ereignisse, die nur ein Objekt betreffen, bleiben Signale dieses Objekts.

## Die begehbare Geometrie der Karte hat sich geändert (z. B. ein Baum ist
## umgestürzt). Die Wegfindung berechnet daraufhin ihr Netz neu.
@warning_ignore("unused_signal")
signal world_geometry_changed

## Die Wegfindung ist zum ersten Mal fertig berechnet; Bewegungsbefehle
## können nun ausgeführt werden.
@warning_ignore("unused_signal")
signal navigation_ready


# ================================================================ Kampf (Schritt 3)
# Vertrag mit "Audio-Design" und "Graphics-Modelling" (siehe HANDOFF.md).

## Ein Schuss wurde abgegeben. [param direction] ist die normierte Schussrichtung.
@warning_ignore("unused_signal")
signal shot_fired(weapon_id: StringName, muzzle_position: Vector3, direction: Vector3, faction: Faction.Id)

## Flugbahn einer Kugel von [param from] bis zum Einschlag [param to]
## (für Leuchtspur und Vorbeiflug-Geräusche). [param tracer] = als Leuchtspur zeigen.
@warning_ignore("unused_signal")
signal bullet_path(from: Vector3, to: Vector3, weapon_id: StringName, tracer: bool)

## Eine Kugel schlug ein. [param surface]: ground, earth, wood, stone, metal, water, flesh.
@warning_ignore("unused_signal")
signal bullet_impact(position: Vector3, surface: StringName)

## Ein Soldat wurde getroffen und verwundet (nicht tödlich).
@warning_ignore("unused_signal")
signal soldier_hit(soldier: Soldier, position: Vector3)

## Ein Soldat ist gefallen.
@warning_ignore("unused_signal")
signal soldier_died(soldier: Soldier, position: Vector3)

## Ein Soldat ist durch Beschuss niedergehalten (geht in Deckung, schießt schlechter).
@warning_ignore("unused_signal")
signal soldier_suppressed(soldier: Soldier, position: Vector3)

## Ein Trupp hat einen Gegner neu (oder nach Verlust wieder) entdeckt
## (z. B. für einen Zuruf "Feind gesichtet"). Gesendet vom [VisionSystem].
@warning_ignore("unused_signal")
signal enemy_spotted(spotter_squad: Squad, enemy: Soldier, position: Vector3)

## Ein Befehl wurde erteilt. [param order_kind]: move, run (Rennen), stop (Halt),
## stance, attack, hold_fire, fire_at_will, rejoin (eigenständige Soldaten wieder
## eingliedern); später retreat. [param position]: Ziel oder Mittelpunkt der Einheit.
@warning_ignore("unused_signal")
signal order_issued(order_kind: StringName, faction: Faction.Id, position: Vector3)

## Ein Baum oder Zaun wurde umgeworfen (Beginn des Fallens).
@warning_ignore("unused_signal")
signal tree_or_fence_fallen(object: Destructible)
