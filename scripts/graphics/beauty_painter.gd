extends Node
## Watches the 3D world being built and dresses it for Forward+: lit materials,
## ceiling lamps with shadows, reflections and a proper sky outside. It only ever
## changes how things look.

const FLAT_SURFACE: Shader = preload("res://scripts/headquarters/surface.gdshader")
const LIT_SURFACE: Shader = preload("res://scripts/graphics/surface_beautiful.gdshader")
const LAMP_WHITE: Color = Color(1.0, 0.93, 0.82)
const GLOWING: Array[String] = ["35e0c8", "1f6f78", "ff4030"]
## Colours that are only screens when the box is thin.
const THIN_SCREENS: Array[String] = ["2f6b63", "6b2f2f"]
const METAL: Array[String] = ["9aa0a8", "555b66", "7d8794", "4a505c", "8a909a", "2a2a2e"]
const BRASS: Array[String] = ["c9a227"]
const GLASS: Array[String] = ["31465a", "2b3a6b", "8fb7c4"]
const LIT_WINDOW: String = "ffe9a0"
## How smooth each wall and floor texture is: lower reflects more.
const GLOSS: Dictionary = {
	"floor_tile": 0.14, "floor_metal": 0.25, "floor_wood": 0.3, "floor_concrete": 0.6,
	"floor_carpet": 1.0, "ceiling": 0.95, "ceiling_lamp": 0.7, "wall_server": 0.45,
	"wall_security": 0.5, "wall_lab": 0.35,
}

var insane: bool = false
## [light, floor material or null, energy at full brightness]
var _lamps: Array = []


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().node_added.connect(_on_node)
	RenderingServer.positional_soft_shadow_filter_set_quality(
		RenderingServer.SHADOW_QUALITY_SOFT_ULTRA if insane else RenderingServer.SHADOW_QUALITY_SOFT_LOW)
	RenderingServer.directional_soft_shadow_filter_set_quality(
		RenderingServer.SHADOW_QUALITY_SOFT_ULTRA if insane else RenderingServer.SHADOW_QUALITY_SOFT_LOW)
	RenderingServer.directional_shadow_atlas_set_size(8192 if insane else 4096, true)


func _on_node(node: Node) -> void:
	# Painted a moment later, once whoever made it has finished setting it up.
	if node is MeshInstance3D or node is Sprite3D or node is WorldEnvironment or node is SubViewport \
			or node is Light3D or node is HeadquartersMap or node is Elevator or node is HQExterior:
		_paint.call_deferred(node.get_instance_id())


func _paint(id: int) -> void:
	var node: Node = instance_from_id(id) as Node
	if node == null or not node.is_inside_tree():
		return
	if node is MeshInstance3D:
		_dress_mesh(node)
	elif node is Sprite3D:
		# People are lit and cast shadows, but stay crisp pixel art.
		(node as Sprite3D).shaded = true
	elif node is WorldEnvironment:
		_dress_environment(node)
	elif node is SubViewport:
		var viewport: SubViewport = node
		viewport.msaa_3d = Viewport.MSAA_4X if insane else Viewport.MSAA_2X
		viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_SMAA
		viewport.use_debanding = true
		viewport.positional_shadow_atlas_size = 8192 if insane else 4096
	elif node is Light3D:
		var light: Light3D = node
		light.shadow_enabled = true
	elif node is HeadquartersMap:
		_hang_lamps(node)
	elif node is Elevator:
		_lamp(node, Vector3(Elevator.DOOR_X + 1.8, 2.75, Elevator.Z0 + 1.5), 0.9, 4.5, null)
	elif node is HQExterior:
		_raise_sun(node)


func _inside_hunt(node: Node) -> bool:
	var parent: Node = node.get_parent()
	while parent != null:
		if parent is HuntView:
			return true
		parent = parent.get_parent()
	return false


func _dress_mesh(mesh: MeshInstance3D) -> void:
	var shared: Material = mesh.material_override
	if shared is ShaderMaterial and (shared as ShaderMaterial).shader == FLAT_SURFACE:
		var surface: ShaderMaterial = shared
		var texture: String = str(surface.get_meta("texture", ""))
		surface.shader = LIT_SURFACE
		surface.set_shader_parameter("gloss", float(GLOSS.get(texture, 0.8)))
		surface.set_shader_parameter("relief", 0.25 if texture == "floor_carpet" else 0.7)
		surface.set_shader_parameter("glow", 2.5 if texture == "ceiling_lamp" else 0.0)
		return
	if not shared is StandardMaterial3D or _inside_hunt(mesh):
		return
	var material: StandardMaterial3D = shared
	# Screens showing a live picture are their own light.
	if material.albedo_texture is ViewportTexture or material.shading_mode != BaseMaterial3D.SHADING_MODE_UNSHADED \
			and not material.has_meta("painted"):
		return
	var colour: String = material.albedo_color.to_html(false)
	if not material.has_meta("painted"):
		material.set_meta("painted", true)
		material.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
		material.roughness = 0.72
		if colour in METAL:
			material.metallic = 0.55
			material.roughness = 0.38
		elif colour in BRASS:
			material.metallic = 0.85
			material.roughness = 0.28
		elif colour in GLOWING:
			_make_glow(material)
		elif _outdoors(mesh) and colour in GLASS:
			material.metallic = 0.75
			material.roughness = 0.08
		elif colour == LIT_WINDOW:
			_make_glow(material)
			material.emission_energy_multiplier = 0.35
	if colour in THIN_SCREENS and mesh.mesh is BoxMesh:
		var size: Vector3 = (mesh.mesh as BoxMesh).size
		if minf(size.x, size.z) <= 0.03:
			var screen: StandardMaterial3D = material.duplicate()
			_make_glow(screen)
			mesh.material_override = screen


func _outdoors(node: Node) -> bool:
	return node.get_parent() is HQExterior


func _make_glow(material: StandardMaterial3D) -> void:
	material.emission_enabled = true
	material.emission = material.albedo_color
	material.emission_energy_multiplier = 1.8


func _dress_environment(holder: WorldEnvironment) -> void:
	var environment: Environment = holder.environment
	if environment == null:
		return
	var outside: bool = holder.get_parent() is HQExterior
	# A scene that already set its own dim light (the chase) keeps it.
	var moody: bool = environment.ambient_light_source == Environment.AMBIENT_SOURCE_COLOR
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	environment.tonemap_white = 4.0
	environment.glow_enabled = true
	environment.glow_intensity = 0.7
	environment.glow_bloom = 0.04
	environment.glow_hdr_threshold = 1.0
	environment.ssao_enabled = true
	environment.ssao_radius = 0.7
	environment.ssao_intensity = 2.6
	environment.ssr_enabled = true
	environment.ssr_max_steps = 96 if insane else 40
	environment.adjustment_enabled = true
	environment.adjustment_contrast = 1.06
	environment.adjustment_saturation = 1.1
	if insane:
		environment.ssil_enabled = true
		environment.ssil_intensity = 0.8
		environment.sdfgi_enabled = true
		environment.sdfgi_min_cell_size = 0.15
		environment.sdfgi_use_occlusion = true
		environment.sdfgi_energy = 0.85
	if outside:
		var sky_colour: Color = environment.background_color
		var painted: ProceduralSkyMaterial = ProceduralSkyMaterial.new()
		painted.sky_top_color = sky_colour.darkened(0.25)
		painted.sky_horizon_color = sky_colour.lightened(0.35)
		painted.ground_horizon_color = sky_colour.lightened(0.2)
		painted.ground_bottom_color = Color(0.18, 0.18, 0.2)
		var sky: Sky = Sky.new()
		sky.sky_material = painted
		environment.sky = sky
		environment.background_mode = Environment.BG_SKY
		environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
		environment.ambient_light_energy = 0.42
		environment.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
		# The classic haze would bleach the new sky.
		environment.fog_density = 0.0025
		environment.fog_sky_affect = 0.0
		environment.tonemap_exposure = 0.9
	elif not moody:
		environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		environment.ambient_light_color = Color(0.55, 0.6, 0.75)
		environment.ambient_light_energy = 0.3
		environment.fog_density = 0.014
		if insane:
			environment.volumetric_fog_enabled = true
			environment.volumetric_fog_density = 0.006
			environment.volumetric_fog_albedo = Color(0.8, 0.82, 0.9)
			environment.volumetric_fog_length = 32.0


func _lamp(parent: Node, at: Vector3, energy: float, reach: float, material: ShaderMaterial) -> OmniLight3D:
	var light: OmniLight3D = OmniLight3D.new()
	light.position = at
	light.omni_range = reach
	light.omni_attenuation = 1.1
	light.light_color = LAMP_WHITE
	light.light_energy = energy
	light.light_volumetric_fog_energy = 1.6
	# Far lamps drop their shadows first and then switch off altogether.
	light.distance_fade_enabled = true
	light.distance_fade_begin = 34.0 if insane else 24.0
	light.distance_fade_length = 6.0
	light.distance_fade_shadow = 24.0 if insane else 13.0
	parent.add_child(light)
	_lamps.append([light, material, energy])
	return light


## One lamp under each lit ceiling panel.
func _hang_lamps(map: HeadquartersMap) -> void:
	for cell: Vector2i in map.floor_cells():
		if cell.x % 2 != 1 or cell.y % 2 != 1:
			continue
		var at: Vector3 = map.cell_center(cell, HeadquartersMap.HEIGHT - 0.35)
		var room: String = map.room_name_at(at)
		var material: ShaderMaterial = map._room_materials.get(room + "|ceiling_lamp")
		var light: float = float(material.get_meta("light")) if material != null else 0.8
		_lamp(map, at, 1.5 * light, HeadquartersMap.CELL * 2.4, material)


func _raise_sun(outside: HQExterior) -> void:
	var sun: DirectionalLight3D = DirectionalLight3D.new()
	var evening: bool = outside._evening
	sun.rotation = Vector3(deg_to_rad(-18.0 if evening else -46.0), deg_to_rad(38.0), 0.0)
	sun.light_color = Color(1.0, 0.62, 0.38) if evening else Color(1.0, 0.95, 0.85)
	sun.light_energy = 1.2 if evening else 1.35
	sun.directional_shadow_max_distance = 70.0
	sun.light_angular_distance = 0.8 if insane else 0.0
	outside.add_child(sun)


## Lights for the verification desk: one over the work, one so faces read clearly.
func light_desk(root: Node3D, top: Vector3) -> void:
	var over: SpotLight3D = SpotLight3D.new()
	over.position = top + Vector3(-0.35, 1.7, 0.0)
	over.rotation.x = -PI / 2
	over.spot_range = 3.2
	over.spot_angle = 48.0
	over.light_color = Color(1.0, 0.9, 0.74)
	over.light_energy = 0.9
	over.light_size = 0.12 if insane else 0.0
	root.add_child(over)
	var face: OmniLight3D = OmniLight3D.new()
	face.position = top + Vector3(0.25, 1.0, 0.45)
	face.omni_range = 2.4
	face.light_color = Color(1.0, 0.97, 0.93)
	face.light_energy = 0.55
	root.add_child(face)


## Lamps flicker and redden with the rooms they light.
func _process(_delta: float) -> void:
	for i: int in range(_lamps.size() - 1, -1, -1):
		if not is_instance_valid(_lamps[i][0]):
			_lamps.remove_at(i)
			continue
		var material: ShaderMaterial = _lamps[i][1]
		if material == null:
			continue
		var light: OmniLight3D = _lamps[i][0]
		var base: float = maxf(float(material.get_meta("light")), 0.05)
		var now: Variant = material.get_shader_parameter("room_light")
		var tint: Variant = material.get_shader_parameter("tint")
		light.light_energy = float(_lamps[i][2]) * (float(now) / base if now != null else 1.0)
		light.light_color = LAMP_WHITE * (tint as Color) if tint != null else LAMP_WHITE
