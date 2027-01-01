class_name Paint
extends RefCounted
## Changes the paint of models that went through tools/one_surface.gd.

const WITH_LAMPS := preload("res://assets/shaders/paint_with_lamps.gdshader")
## The lamps of docks and gates leave out models on this layer. Either their light is already in the paint,
## or it would have to go through walls.
const LAMPS_LAYER := 4


## A copy of a material with other colors for some of its paints. `tints` has a color for the name
## of each of them. For a paint that glows it is the light it gives off.
static func tinted(material: ShaderMaterial, tints: Dictionary) -> ShaderMaterial:
	var copy: ShaderMaterial = material.duplicate()
	var colors: PackedColorArray = material.get_shader_parameter(&"colors").duplicate()
	var lights: PackedColorArray = material.get_shader_parameter(&"lights").duplicate()
	var names: Array = material.get_meta(&"names")
	for paint: String in tints:
		var row := names.find(paint)
		if lights[row].get_luminance() > 0.0:
			lights[row] = Color(tints[paint], lights[row].a)
		else:
			colors[row] = Color(tints[paint], colors[row].a)
	copy.set_shader_parameter(&"colors", colors)
	copy.set_shader_parameter(&"lights", lights)
	return copy


## A copy of a material that adds the light of up to two lamps by itself. They have to stay where they
## are in the model, and need to be alike. Put the model on LAMPS_LAYER as well. `thinnest` is how thick
## the thinnest stripes are that glow, in meters, so that they never flicker.
static func with_lamps(material: ShaderMaterial, lamps: Array[OmniLight3D], thinnest := 0.0) -> ShaderMaterial:
	var copy: ShaderMaterial = material.duplicate()
	copy.shader = WITH_LAMPS
	copy.set_shader_parameter(&"thinnest", thinnest)
	copy.set_shader_parameter(&"lamp_count", lamps.size())
	if lamps.is_empty():
		return copy
	var places := PackedVector3Array()
	for lamp in lamps:
		places.append(lamp.position)
	var light := lamps[0].light_color.srgb_to_linear() * lamps[0].light_energy
	copy.set_shader_parameter(&"lamps", places)
	copy.set_shader_parameter(&"lamp_light", Vector3(light.r, light.g, light.b))
	copy.set_shader_parameter(&"lamp_reach", lamps[0].omni_range)
	return copy
