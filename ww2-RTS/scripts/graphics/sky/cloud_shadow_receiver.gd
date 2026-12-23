class_name CloudShadowReceiver
extends SkyMoodReceiver
## Überträgt eine Himmelsstimmung an die Wolkenschatten am Boden
## (Graphics-Modelling).
##
## Die Wolkenschatten rechnet [code]assets/shaders/cloud_shadow.gdshaderinc[/code]
## für Gelände, Bausteine und Soldaten. Ihre Werte sind globale
## Shader-Parameter (Projekteinstellungen, „Shader Globals"), deshalb braucht
## diese Klasse kein Material.

## Globaler Parameter: Anteil des Bodens im Wolkenschatten.
const COVERAGE: StringName = &"cloud_shadow_coverage"
## Globaler Parameter: Dunkelheit der Wolkenschatten.
const STRENGTH: StringName = &"cloud_shadow_strength"


## Schreibt Bedeckung und Schattenstärke von [param mood] in die globalen
## Shader-Parameter.
func apply(mood: SkyMood) -> void:
	RenderingServer.global_shader_parameter_set(COVERAGE, mood.cloud_coverage)
	RenderingServer.global_shader_parameter_set(STRENGTH, mood.cloud_shadow_strength)
