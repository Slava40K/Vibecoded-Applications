class_name SkyShaderReceiver
extends SkyMoodReceiver
## Überträgt eine Himmelsstimmung an den Himmel-Shader (Graphics-Modelling).
##
## Die Namen in [constant UNIFORMS] heißen in [SkyMood] und in
## [code]assets/shaders/sky.gdshader[/code] gleich.

## Werte der Stimmung, die als gleichnamige Uniforms im Shader stehen.
const UNIFORMS: Array[StringName] = [
	&"cloud_coverage", &"cloud_density", &"cloud_erosion", &"cloud_base", &"cloud_thickness",
	&"cirrus_amount", &"haze", &"ground_haze", &"sky_energy",
]

## Material des Himmels, in das geschrieben wird.
var _material: ShaderMaterial


## Legt den Abnehmer für das Himmelsmaterial [param material] an.
func _init(material: ShaderMaterial) -> void:
	_material = material


## Schreibt die Wolken- und Luftwerte von [param mood] in den Shader.
func apply(mood: SkyMood) -> void:
	for uniform in UNIFORMS:
		_material.set_shader_parameter(uniform, mood.get(uniform))
