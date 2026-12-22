class_name RealisticDetection
extends DetectionModel
## Entdeckungsmodell nach Haltung, Bewegung, Deckung, Bewuchs und Mündungsfeuer.
##
## Reichweite R = Grundreichweite der Haltung × Bewegung × Deckung × Restsicht,
## höchstens [constant VisionConfig.MAX_SIGHT_RANGE]. Bis 30 % von R wird sicher
## entdeckt, danach sinkt die Chance je Prüfung linear bis
## [constant VisionConfig.EDGE_DETECTION_CHANCE] an der Grenze; jenseits von R
## gar nicht. Wer in den letzten Sekunden geschossen hat, wird bis
## [constant VisionConfig.FIRING_REVEAL_RANGE] × Restsicht sicher entdeckt.
## Alle Werte: [VisionConfig].


## Siehe [method DetectionModel.max_reach].
func max_reach(target: Soldier) -> float:
	var result := _base_range(target)
	if _is_revealed_by_fire(target):
		result = maxf(result, VisionConfig.FIRING_REVEAL_RANGE)
	return minf(result, VisionConfig.MAX_SIGHT_RANGE)


## Siehe [method DetectionModel.detection_chance].
func detection_chance(distance: float, target: Soldier, visibility: float) -> float:
	if visibility < VisionConfig.MIN_VISIBILITY or distance > VisionConfig.MAX_SIGHT_RANGE:
		return 0.0
	if _is_revealed_by_fire(target) and distance <= VisionConfig.FIRING_REVEAL_RANGE * visibility:
		return 1.0
	var reach := minf(_base_range(target) * visibility, VisionConfig.MAX_SIGHT_RANGE)
	return chance_within(distance, reach)


## Siehe [method DetectionModel.tracking_reach].
func tracking_reach(target: Soldier) -> float:
	return minf(max_reach(target) * VisionConfig.TRACKING_FACTOR, VisionConfig.MAX_SIGHT_RANGE)


## Weiter als [constant VisionConfig.MAX_SIGHT_RANGE] reicht keine Sicht.
func reach_limit() -> float:
	return VisionConfig.MAX_SIGHT_RANGE


## Chance je Prüfung für [param distance] bei der Entdeckungsreichweite
## [param reach]: 1 bis 30 % der Reichweite, dann linear fallend bis
## [constant VisionConfig.EDGE_DETECTION_CHANCE], darüber 0.
static func chance_within(distance: float, reach: float) -> float:
	if reach <= 0.0 or distance > reach:
		return 0.0
	var sure := reach * VisionConfig.SURE_DETECTION_FRACTION
	if distance <= sure:
		return 1.0
	var t := (distance - sure) / (reach - sure)
	return lerpf(1.0, VisionConfig.EDGE_DETECTION_CHANCE, t)


## Grundreichweite ohne Bewuchs: Haltung × Bewegung × Deckung.
func _base_range(target: Soldier) -> float:
	var result: float = VisionConfig.DETECTION_RANGE[target.get_stance()]
	if target.is_moving():
		result *= VisionConfig.MOVING_FACTOR
	if target.get_current_cover():
		result *= VisionConfig.COVER_FACTOR
	return result


## Liefert [code]true[/code], wenn [param target] gerade geschossen hat.
func _is_revealed_by_fire(target: Soldier) -> bool:
	return target.get_seconds_since_fired() < VisionConfig.FIRING_REVEAL_TIME
