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

## Die begehbare Geometrie hat sich nur in [param area] geändert (z. B. ein
## umgestürzter Baum). Die Wegfindung rechnet nur die betroffenen Kacheln neu.
@warning_ignore("unused_signal")
signal world_geometry_changed_at(area: AABB)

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

## Ein Soldat wurde getroffen und leicht oder schwer verwundet (nicht tödlich).
@warning_ignore("unused_signal")
signal soldier_hit(soldier: Soldier, position: Vector3)

## Ein Soldat liegt schwer verwundet am Boden und verblutet (kommt direkt nach
## [signal soldier_hit]).
@warning_ignore("unused_signal")
signal soldier_downed(soldier: Soldier, position: Vector3)

## Ein Soldat ist gefallen, sofort oder nach dem Verbluten.
@warning_ignore("unused_signal")
signal soldier_died(soldier: Soldier, position: Vector3)

## Ein Soldat ist durch Beschuss niedergehalten (geht in Deckung, schießt schlechter).
@warning_ignore("unused_signal")
signal soldier_suppressed(soldier: Soldier, position: Vector3)

## Ein Trupp hat einen Gegner neu (oder nach Verlust wieder) entdeckt
## (z. B. für einen Zuruf "Feind gesichtet"). Gesendet vom [VisionSystem].
@warning_ignore("unused_signal")
signal enemy_spotted(spotter_squad: Squad, enemy: Soldier, position: Vector3)

## Ein Befehl wurde erteilt. [param order_kind]: move, stance, attack, hold_fire, fire_at_will
## (später retreat). [param position]: Ziel oder Mittelpunkt der Einheit.
@warning_ignore("unused_signal")
signal order_issued(order_kind: StringName, faction: Faction.Id, position: Vector3)

## Ein Baum oder Zaun wurde umgeworfen (Beginn des Fallens).
@warning_ignore("unused_signal")
signal tree_or_fence_fallen(object: Destructible)


# ================================================================ Handgranaten
# Vertrag mit "Audio-Design" und "Graphics-Modelling" (siehe HANDOFF.md).

## Ein Soldat hat eine Granate geworfen (beim Loslassen, für den Ruf des Werfers).
@warning_ignore("unused_signal")
signal grenade_thrown(thrower: Soldier, from: Vector3, target: Vector3)

## Eine Granate ist zum ersten Mal aufgeschlagen. [param surface] wie bei
## [signal bullet_impact] (ground, earth, wood, stone, metal, water).
@warning_ignore("unused_signal")
signal grenade_landed(position: Vector3, surface: StringName)

## [param soldier] hat eine gelandete Granate bemerkt und sucht Deckung
## (einmal je Soldat, für den Warnruf "Granate!").
@warning_ignore("unused_signal")
signal grenade_warning(soldier: Soldier, position: Vector3)

## Eine Explosion. [param power]: 1.0 = Handgranate (für Effekt und Klang).
@warning_ignore("unused_signal")
signal explosion(position: Vector3, power: float)

## [param soldier] hat durch eine Explosion das Körperteil [param part]
## verloren (&"head", &"arm_l", &"arm_r", &"leg_l", &"leg_r") oder wurde von
## einer Granate direkt getroffen und ganz zerrissen (einmal &"body"). Kommt vor
## [signal soldier_died] desselben Soldaten.
@warning_ignore("unused_signal")
signal soldier_dismembered(soldier: Soldier, position: Vector3, part: StringName)


# ================================================================ Flagge und Rundenende

## Eine Flagge hat den Halter gewechselt: [param faction] = neuer Halter
## (−1 = neutralisiert, sonst [enum Faction.Id]).
@warning_ignore("unused_signal")
signal flag_captured(faction: int, position: Vector3)

## Eine Flagge ist umkämpft ([param contested] = true) oder nicht mehr.
@warning_ignore("unused_signal")
signal flag_contested(contested: bool, position: Vector3)

## Die Runde ist entschieden. [param winner]: Partei ([enum Faction.Id]) oder
## −1 bei Unentschieden. [param reason]: hq_captured (Feldquartier des Gegners
## eingenommen), elimination (Gegner hat keine Soldaten mehr; nur auf
## Karten ohne Feldquartier, ebenso draw), draw (beide
## Seiten zugleich ausgelöscht) oder hq_draw (beide Feldquartiere zugleich
## gefallen). Den früheren Grund score (Siegpunkte) gibt es seit 22.12.2026
## nicht mehr.
@warning_ignore("unused_signal")
signal match_ended(winner: int, reason: StringName)


# ================================================================ Feldquartier
# Siehe konzepte/field_hq.md. [param faction] ist immer die Partei, der das
# Feldquartier gehört (die Verteidiger).

## Das Feldquartier von [param faction] wird angegriffen: Der Fortschritt der
## Einnahme ist über 0 gestiegen. Kommt erst wieder, nachdem der Fortschritt
## ganz auf 0 zurückgegangen war. HUD: "Unser Feldquartier wird angegriffen!",
## Audio: Funkspruch, KI: Trupps zurückschicken.
@warning_ignore("unused_signal")
signal hq_attacked(faction: int)

## Die Einnahme des Feldquartiers von [param faction] hat [param progress]
## erreicht (0.5 und 0.75, siehe [constant FieldHQ.ALERT_THRESHOLDS]): erneute,
## dringlichere Warnung.
@warning_ignore("unused_signal")
signal hq_alert(faction: int, progress: float)

## Das Feldquartier von [param faction] ist eingenommen. Die Runde endet
## danach über [signal match_ended] mit dem Grund hq_captured.
@warning_ignore("unused_signal")
signal hq_captured(faction: int)


# ================================================================ Verstärkung

## Eine Partei hat einen Trupp angefordert und bezahlt ([param squad_type] =
## Kennung aus [SquadTypes], z. B. &"assault"). Audio: Funkspruch.
@warning_ignore("unused_signal")
signal reinforcement_requested(squad_type: StringName, faction: int)

## Ein angeforderter Trupp ist am Verstärkungspunkt [param position]
## eingetroffen. Audio: Ruf des Truppführers.
@warning_ignore("unused_signal")
signal reinforcement_arrived(squad: Squad, position: Vector3)

## Eine Anforderung wurde abgelehnt (zu wenig Punkte oder Höchstzahl der
## Trupps erreicht). Audio: dezenter Fehlerton.
@warning_ignore("unused_signal")
signal reinforcement_denied(squad_type: StringName, faction: int)

## Ein angeforderter Panzer ist am Verstärkungspunkt [param position]
## eingetroffen (21.12.2026). Angefordert und abgelehnt werden Panzer über
## dieselben Signale wie Trupps ([signal reinforcement_requested],
## [signal reinforcement_denied]) mit der Kennung aus [TankTypes], z. B.
## &"panzer4". Audio kann hier einen Motor- oder Funkklang spielen.
@warning_ignore("unused_signal")
signal tank_reinforcement_arrived(tank: Tank, position: Vector3)
