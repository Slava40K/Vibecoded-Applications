class_name ScoredCoverSelection
extends CoverSelectionStrategy
## Konkrete Strategie: bewertet jeden freien Platz mit einer Punktzahl.
##
## Punktzahl = Schutz + Ausrichtungsgewicht × Ausrichtung zum Feind
##             − Entfernungsgewicht × Entfernung zum Ziel.
## Plätze außerhalb von [member search_radius] oder auf der falschen Seite
## (Ausrichtung unter [member min_alignment]) werden verworfen.

## Suchradius um den Zielpunkt in Metern.
var search_radius: float = 14.0
## Mindestausrichtung zum Feind (Skalarprodukt, 1 = genau zum Feind).
var min_alignment: float = -0.3
## Gewicht der Ausrichtung in der Punktzahl.
var alignment_weight: float = 0.8
## Abzug je Meter Entfernung vom Zielpunkt.
var distance_weight: float = 0.04


## Erzeugt die Strategie mit dem Suchradius [param p_search_radius] in Metern.
func _init(p_search_radius: float = 14.0) -> void:
	search_radius = p_search_radius


## Wählt die bestbewerteten freien Plätze (siehe [method CoverSelectionStrategy.select]).
func select(candidates: Array[CoverPoint], target: Vector3, threat_direction: Vector3, max_count: int) -> Array[CoverPoint]:
	var scored: Array[Dictionary] = []
	for cover in candidates:
		if not cover.is_free():
			continue
		var score: Variant = _score(cover, target, threat_direction)
		if score != null:
			scored.append({"score": score, "cover": cover})
	scored.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["score"] > b["score"])

	var result: Array[CoverPoint] = []
	for entry: Dictionary in scored.slice(0, max_count):
		result.append(entry["cover"])
	return result


## Liefert die Punktzahl von [param cover] oder [code]null[/code], wenn der
## Platz nicht in Frage kommt.
func _score(cover: CoverPoint, target: Vector3, threat_direction: Vector3) -> Variant:
	var offset := cover.global_position - target
	offset.y = 0.0
	var distance := offset.length()
	if distance > search_radius:
		return null
	var alignment := cover.get_facing().dot(threat_direction)
	if alignment < min_alignment:
		return null
	return cover.protection + alignment_weight * alignment - distance_weight * distance
