class_name VenueStage
extends Node3D
## Runtime 3D venue controller: builds/mounts modular venue zones, applies VenuePaletteData
## lighting (<= 6 lights total, court brightest, flicker ONLY on Driveway & Park),
## overrides team slot [4] accent colors, drives MultiMesh CrowdSystem, and controls
## the FOV 55 broadcast camera.

const BROADCAST_FOV: float = 55.0
const BROADCAST_POS: Vector3 = Vector3(0.0, 5.4, 10.6)
const BROADCAST_TARGET: Vector3 = Vector3(0.0, 1.55, -2.6)
const HERO_SHOWCASE_POS: Vector3 = Vector3(0.0, 1.68, 5.05)
const HERO_SHOWCASE_TARGET: Vector3 = Vector3(0.0, 1.40, 0.80)
const BUILDER_STAGE_POS: Vector3 = Vector3(1.12, 1.34, 4.78)
const BUILDER_STAGE_TARGET: Vector3 = Vector3(1.38, 1.24, 0.80)
const HERO_ORBIT_RADIUS: float = 4.25
const HERO_ORBIT_HEIGHT: float = 1.68
const ORBIT_TARGET: Vector3 = Vector3(0.0, 1.65, -2.0)
const ORBIT_RADIUS: float = 11.4
const ORBIT_HEIGHT: float = 5.2
const ORBIT_SPEED_RAD: float = 0.32
const CAMERA_LERP_SPEED: float = 6.0
const MAX_DELTA_SEC: float = 0.05

var _world_environment: WorldEnvironment = null
var _key_light: DirectionalLight3D = null
var _fill_light: DirectionalLight3D = null
var _camera: Camera3D = null

var _court_mesh_instance: MeshInstance3D = null
var _framing_mesh_instance: MeshInstance3D = null
var _hero_mesh_instance: MeshInstance3D = null
var _accent_mesh_instance: MeshInstance3D = null
var _net_mesh_instance: MeshInstance3D = null
var _signage_mesh_instance: MeshInstance3D = null
var _backdrop_mesh_instance: MeshInstance3D = null
var _horizon_mesh_instance: MeshInstance3D = null

var _court_mat: ShaderMaterial = null
var _framing_mat: ShaderMaterial = null
var _hero_mat: ShaderMaterial = null
var _outline_mat: ShaderMaterial = null
var _accent_mat: ShaderMaterial = null
var _net_mat: ShaderMaterial = null
var _signage_mat: ShaderMaterial = null
var _backdrop_mat: ShaderMaterial = null
var _horizon_mat: ShaderMaterial = null

var _fixture_lights: Array[OmniLight3D] = []
var _fixture_base_energies: PackedFloat32Array = PackedFloat32Array()
var _fixture_flicker_active: bool = false
var _flicker_time_sec: float = 0.0

var _crowd_system: CrowdSystem = null
var _active_palette: VenuePaletteData = null
var _last_build_result: VenueBuildResult = null
var _active_team_primary: Color = Color("#1D4ED8")
var _active_team_accent: Color = Color("#e4572e")

var _orbit_enabled: bool = false
var _hero_camera_mode: bool = false
var _builder_camera_mode: bool = false
var _orbit_angle: float = 0.0
var _initialized: bool = false


func _ready() -> void:
	_ensure_initialized()


func bind_scene_nodes(
	world_env: WorldEnvironment,
	key_light: DirectionalLight3D,
	fill_light: DirectionalLight3D,
	camera: Camera3D
) -> void:
	_ensure_initialized()
	_world_environment = world_env
	_key_light = key_light
	_fill_light = fill_light
	_camera = camera
	_snap_camera_to_broadcast()


func apply_venue(
	preset_id: StringName,
	team_primary: Color = Color(-1.0, -1.0, -1.0, 1.0),
	team_accent: Color = Color(-1.0, -1.0, -1.0, 1.0),
	venue_seed: int = 1996,
	team_label: String = ""
) -> VenueBuildResult:
	_ensure_initialized()
	assert(VenuePaletteData.VALID_PRESETS.has(preset_id), "Unknown venue preset: %s" % String(preset_id))

	var base_palette: VenuePaletteData = VenuePaletteData.create_preset(preset_id)
	var resolved_primary: Color = VenueBuilder.get_default_primary_color(preset_id) if team_primary.r < 0.0 else team_primary
	var resolved_accent: Color = base_palette.accent_color if team_accent.r < 0.0 else team_accent
	var palette: VenuePaletteData = base_palette.with_team_accent(resolved_accent)
	var palette_errors: PackedStringArray = palette.validate()
	assert(palette_errors.is_empty(), "Invalid VenuePaletteData: %s" % ", ".join(palette_errors))

	_active_palette = palette
	_active_team_primary = resolved_primary
	_active_team_accent = resolved_accent

	var build_result: VenueBuildResult = VenueBuilder.build_venue(
		preset_id,
		team_primary,
		team_accent,
		venue_seed,
		team_label
	)
	_last_build_result = build_result

	_mount_zone_meshes(build_result)
	_apply_material_colors(preset_id, palette)
	_apply_surface_textures(preset_id)
	_apply_lighting_and_environment(preset_id, palette, build_result)

	if _crowd_system != null:
		_crowd_system.populate_seats(
			build_result.crowd_seat_positions,
			build_result.crowd_seat_yaws,
			resolved_primary,
			resolved_accent,
			venue_seed + 313
		)

	var bus: Node = get_node_or_null("/root/EventBus")
	if bus != null and bus.has_signal("venue_changed"):
		bus.emit_signal("venue_changed", preset_id, resolved_accent)

	assert(get_active_light_count() <= VenuePaletteData.MAX_LIGHTS_PER_SURFACE, "Venue exceeded 6 lights per surface")
	return build_result


func set_orbit_enabled(enabled: bool) -> void:
	_orbit_enabled = enabled
	if not enabled:
		_orbit_angle = 0.0


func is_orbit_enabled() -> bool:
	return _orbit_enabled


func set_hero_camera_mode(enabled: bool, snap_immediately: bool = false) -> void:
	_hero_camera_mode = enabled
	_builder_camera_mode = false
	if snap_immediately and _camera != null and _camera.is_inside_tree():
		_camera.fov = BROADCAST_FOV
		if _hero_camera_mode:
			_camera.position = HERO_SHOWCASE_POS
			_camera.look_at(HERO_SHOWCASE_TARGET, Vector3.UP)
		else:
			_camera.position = BROADCAST_POS
			_camera.look_at(BROADCAST_TARGET, Vector3.UP)


func is_hero_camera_mode() -> bool:
	return _hero_camera_mode


func set_builder_camera_mode(enabled: bool, snap_immediately: bool = false) -> void:
	_builder_camera_mode = enabled
	if enabled:
		_hero_camera_mode = true
		_orbit_enabled = false
	if snap_immediately and _camera != null and _camera.is_inside_tree():
		_camera.fov = BROADCAST_FOV
		if _builder_camera_mode:
			_camera.position = BUILDER_STAGE_POS
			_camera.look_at(BUILDER_STAGE_TARGET, Vector3.UP)
		elif _hero_camera_mode:
			_camera.position = HERO_SHOWCASE_POS
			_camera.look_at(HERO_SHOWCASE_TARGET, Vector3.UP)
		else:
			_camera.position = BROADCAST_POS
			_camera.look_at(BROADCAST_TARGET, Vector3.UP)


func is_builder_camera_mode() -> bool:
	return _builder_camera_mode


func get_active_palette() -> VenuePaletteData:
	return _active_palette


func get_active_team_primary() -> Color:
	return _active_team_primary


func get_active_team_accent() -> Color:
	return _active_team_accent


func get_last_build_result() -> VenueBuildResult:
	return _last_build_result


func get_crowd_system() -> CrowdSystem:
	_ensure_initialized()
	return _crowd_system


func get_court_material() -> ShaderMaterial:
	_ensure_initialized()
	return _court_mat


func get_framing_material() -> ShaderMaterial:
	_ensure_initialized()
	return _framing_mat


func get_accent_material() -> ShaderMaterial:
	_ensure_initialized()
	return _accent_mat


func get_signage_mesh_instance() -> MeshInstance3D:
	_ensure_initialized()
	return _signage_mesh_instance


func get_backdrop_mesh_instance() -> MeshInstance3D:
	_ensure_initialized()
	return _backdrop_mesh_instance


func get_horizon_mesh_instance() -> MeshInstance3D:
	_ensure_initialized()
	return _horizon_mesh_instance


func is_fixture_flicker_active() -> bool:
	return _fixture_flicker_active


func get_active_light_count() -> int:
	var count: int = 0
	if _key_light != null and _key_light.visible:
		count += 1
	if _fill_light != null and _fill_light.visible:
		count += 1
	for light: OmniLight3D in _fixture_lights:
		if light.visible:
			count += 1
	return count


func get_total_scene_triangles() -> int:
	var total: int = 0
	if _last_build_result != null:
		total += _last_build_result.total_rendered_triangles
	if _crowd_system != null:
		total += _crowd_system.get_active_triangle_count()
	return total


func get_total_scene_draw_calls() -> int:
	var total: int = 0
	if _last_build_result != null:
		total += _last_build_result.venue_draw_calls
	if _crowd_system != null:
		total += _crowd_system.get_active_draw_call_count()
	return total


func _process(delta: float) -> void:
	var dt: float = minf(delta, MAX_DELTA_SEC)
	_step_fixture_flicker(dt)
	_step_camera(dt)


func _ensure_initialized() -> void:
	if _initialized:
		return
	_initialized = true

	var toon_shader: Shader = ResourceLoader.load("res://shaders/toon_flat.gdshader") as Shader
	var outline_shader: Shader = ResourceLoader.load("res://shaders/outline_hull.gdshader") as Shader
	var sky_shader: Shader = ResourceLoader.load("res://shaders/sky_backdrop.gdshader") as Shader
	assert(toon_shader != null, "VenueStage failed to load res://shaders/toon_flat.gdshader")
	assert(outline_shader != null, "VenueStage failed to load res://shaders/outline_hull.gdshader")
	assert(sky_shader != null, "VenueStage failed to load res://shaders/sky_backdrop.gdshader")

	_outline_mat = ShaderMaterial.new()
	_outline_mat.shader = outline_shader
	_outline_mat.set_shader_parameter("outline_color", Color(0.045, 0.045, 0.06, 1.0))
	_outline_mat.set_shader_parameter("outline_width_px", 2.0)
	_outline_mat.set_shader_parameter("viewport_resolution", Vector2(960.0, 540.0))
	_outline_mat.set_shader_parameter("max_world_extrusion", 0.026)

	_court_mat = ShaderMaterial.new()
	_court_mat.shader = toon_shader
	_court_mat.set_shader_parameter("diffuse_gain", 0.38)
	_court_mat.set_shader_parameter("max_diffuse_factor", 0.86)
	_court_mat.set_shader_parameter("ambient_lift", 0.06)

	_framing_mat = ShaderMaterial.new()
	_framing_mat.shader = toon_shader
	_framing_mat.set_shader_parameter("diffuse_gain", 0.30)
	_framing_mat.set_shader_parameter("max_diffuse_factor", 0.60)
	_framing_mat.set_shader_parameter("ambient_lift", 0.0)

	_hero_mat = ShaderMaterial.new()
	_hero_mat.shader = toon_shader
	_hero_mat.set_shader_parameter("use_alpha_emissive_mask", 1.0)
	_hero_mat.set_shader_parameter("diffuse_gain", 0.36)
	_hero_mat.set_shader_parameter("max_diffuse_factor", 0.80)
	_hero_mat.set_shader_parameter("ambient_lift", 0.04)
	_hero_mat.next_pass = _outline_mat

	_accent_mat = ShaderMaterial.new()
	_accent_mat.shader = toon_shader
	_accent_mat.set_shader_parameter("use_alpha_accent_mask", 1.0)
	_accent_mat.set_shader_parameter("diffuse_gain", 0.34)
	_accent_mat.set_shader_parameter("max_diffuse_factor", 0.74)
	_accent_mat.set_shader_parameter("ambient_lift", 0.05)

	_net_mat = ShaderMaterial.new()
	_net_mat.shader = toon_shader
	_net_mat.set_shader_parameter("diffuse_gain", 0.38)
	_net_mat.set_shader_parameter("max_diffuse_factor", 0.86)
	_net_mat.set_shader_parameter("ambient_lift", 0.10)

	_signage_mat = ShaderMaterial.new()
	_signage_mat.shader = toon_shader
	_signage_mat.set_shader_parameter("use_alpha_emissive_mask", 1.0)
	_signage_mat.set_shader_parameter("diffuse_gain", 0.42)
	_signage_mat.set_shader_parameter("max_diffuse_factor", 0.88)
	_signage_mat.set_shader_parameter("ambient_lift", 0.16)

	_backdrop_mat = ShaderMaterial.new()
	_backdrop_mat.shader = sky_shader

	_horizon_mat = ShaderMaterial.new()
	_horizon_mat.shader = toon_shader
	_horizon_mat.set_shader_parameter("diffuse_gain", 0.30)
	_horizon_mat.set_shader_parameter("max_diffuse_factor", 0.62)
	_horizon_mat.set_shader_parameter("ambient_lift", 0.08)

	_court_mesh_instance = _create_zone_node("CourtZone", _court_mat, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	_framing_mesh_instance = _create_zone_node("FramingZone", _framing_mat, GeometryInstance3D.SHADOW_CASTING_SETTING_ON)
	_hero_mesh_instance = _create_zone_node("HeroPropsZone", _hero_mat, GeometryInstance3D.SHADOW_CASTING_SETTING_ON)
	_accent_mesh_instance = _create_zone_node("AccentZone", _accent_mat, GeometryInstance3D.SHADOW_CASTING_SETTING_ON)
	_net_mesh_instance = _create_zone_node("NetZone", _net_mat, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	_signage_mesh_instance = _create_zone_node("SignageZone", _signage_mat, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	_backdrop_mesh_instance = _create_zone_node("BackdropZone", _backdrop_mat, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	_horizon_mesh_instance = _create_zone_node("HorizonZone", _horizon_mat, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)

	# Pre-allocate exactly MAX_FIXTURE_LIGHTS (4) OmniLight3D nodes (zero runtime node thrashing)
	_fixture_lights.resize(VenuePaletteData.MAX_FIXTURE_LIGHTS)
	_fixture_base_energies.resize(VenuePaletteData.MAX_FIXTURE_LIGHTS)
	for i: int in range(VenuePaletteData.MAX_FIXTURE_LIGHTS):
		var light: OmniLight3D = OmniLight3D.new()
		light.name = "VenueFixtureLight_%d" % i
		light.shadow_enabled = false
		light.omni_attenuation = 1.15
		light.visible = false
		add_child(light)
		_fixture_lights[i] = light
		_fixture_base_energies[i] = 0.0

	_crowd_system = CrowdSystem.new()
	_crowd_system.name = "CrowdSystem"
	add_child(_crowd_system)


func _create_zone_node(
	node_name: String,
	mat: ShaderMaterial,
	shadow_mode: GeometryInstance3D.ShadowCastingSetting
) -> MeshInstance3D:
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.name = node_name
	mi.material_override = mat
	mi.cast_shadow = shadow_mode
	add_child(mi)
	return mi


func _mount_zone_meshes(result: VenueBuildResult) -> void:
	_court_mesh_instance.mesh = result.court_mesh
	_framing_mesh_instance.mesh = result.framing_mesh
	_hero_mesh_instance.mesh = result.hero_props_mesh
	_accent_mesh_instance.mesh = result.accent_mesh
	_net_mesh_instance.mesh = result.net_mesh
	_signage_mesh_instance.mesh = result.signage_mesh
	_backdrop_mesh_instance.mesh = result.backdrop_mesh
	_horizon_mesh_instance.mesh = result.horizon_mesh

	_court_mesh_instance.visible = result.court_mesh != null and result.court_mesh.get_surface_count() > 0
	_framing_mesh_instance.visible = result.framing_mesh != null and result.framing_mesh.get_surface_count() > 0
	_hero_mesh_instance.visible = result.hero_props_mesh != null and result.hero_props_mesh.get_surface_count() > 0
	_accent_mesh_instance.visible = result.accent_mesh != null and result.accent_mesh.get_surface_count() > 0
	_net_mesh_instance.visible = result.net_mesh != null and result.net_mesh.get_surface_count() > 0
	_signage_mesh_instance.visible = result.signage_mesh != null and result.signage_mesh.get_surface_count() > 0
	_backdrop_mesh_instance.visible = result.backdrop_mesh != null and result.backdrop_mesh.get_surface_count() > 0
	_horizon_mesh_instance.visible = result.horizon_mesh != null and result.horizon_mesh.get_surface_count() > 0


func _apply_material_colors(preset_id: StringName, palette: VenuePaletteData) -> void:
	_accent_mat.set_shader_parameter("team_accent_color", palette.accent_color)

	# Keep the court clearly the brightest surface (~0.55-0.72 mean luma) without clipping wood/concrete to white.
	var court_cap: float = 0.96
	var court_lift: float = 0.11
	var framing_cap: float = 0.62
	if preset_id == VenuePaletteData.PRESET_PRO_ARENA:
		court_cap = 1.04
		court_lift = 0.15
		framing_cap = 0.48
	elif preset_id == VenuePaletteData.PRESET_COLLEGE_ARENA:
		court_cap = 1.00
		court_lift = 0.13
		framing_cap = 0.62
	elif preset_id == VenuePaletteData.PRESET_PARK:
		court_cap = 1.04
		court_lift = 0.13
		framing_cap = 0.62
	_court_mat.set_shader_parameter("max_diffuse_factor", court_cap)
	_court_mat.set_shader_parameter("ambient_lift", court_lift)
	_framing_mat.set_shader_parameter("max_diffuse_factor", framing_cap)


func _apply_surface_textures(preset_id: StringName) -> void:
	var white_tex: ImageTexture = ProceduralTextureBank.get_white_texture()
	for mat: ShaderMaterial in [_court_mat, _framing_mat, _accent_mat]:
		mat.set_shader_parameter("surface_tex", white_tex)
		mat.set_shader_parameter("surface_tex_strength", 0.0)
		mat.set_shader_parameter("surface_tex_gain", 1.0)
		mat.set_shader_parameter("surface_tex_scale", Vector2(0.5, 0.5))
		mat.set_shader_parameter("surface_tex_mode", 0)

	match preset_id:
		VenuePaletteData.PRESET_DRIVEWAY:
			_bind_surface_tex(_court_mat, ProceduralTextureBank.TEX_CONCRETE_DRIVEWAY, 0.85, Vector2(0.32, 0.32), 0)
			_bind_surface_tex(_framing_mat, ProceduralTextureBank.TEX_WOOD_FENCE, 0.85, Vector2(0.55, 0.55), 3)
		VenuePaletteData.PRESET_PARK:
			_bind_surface_tex(_court_mat, ProceduralTextureBank.TEX_ASPHALT_PARK, 0.85, Vector2(0.42, 0.42), 0)
			_bind_surface_tex(_accent_mat, ProceduralTextureBank.TEX_PAINT_WORN_PARK, 0.80, Vector2(0.45, 0.45), 0)
		VenuePaletteData.PRESET_SCHOOL_GYM:
			_bind_surface_tex(_court_mat, ProceduralTextureBank.TEX_HARDWOOD_GYM, 0.90, Vector2(0.52, 0.34), 0)
			_bind_surface_tex(_framing_mat, ProceduralTextureBank.TEX_BRICK_GYM, 0.85, Vector2(0.38, 0.52), 1)
		VenuePaletteData.PRESET_COLLEGE_ARENA:
			_bind_surface_tex(_court_mat, ProceduralTextureBank.TEX_HARDWOOD_ARENA, 0.85, Vector2(0.48, 0.30), 0)
			_bind_surface_tex(_accent_mat, ProceduralTextureBank.TEX_LED_MATRIX, 0.80, Vector2(1.40, 1.40), 2)
		VenuePaletteData.PRESET_PRO_ARENA:
			_bind_surface_tex(_court_mat, ProceduralTextureBank.TEX_HARDWOOD_ARENA, 0.90, Vector2(0.48, 0.30), 0)
			_bind_surface_tex(_accent_mat, ProceduralTextureBank.TEX_LED_MATRIX, 0.85, Vector2(1.40, 1.40), 2)


func _bind_surface_tex(
	mat: ShaderMaterial,
	tex_id: StringName,
	strength: float,
	uv_scale: Vector2,
	mode: int
) -> void:
	mat.set_shader_parameter("surface_tex", ProceduralTextureBank.get_texture(tex_id))
	mat.set_shader_parameter("surface_tex_strength", strength)
	mat.set_shader_parameter("surface_tex_gain", ProceduralTextureBank.get_neutral_gain(tex_id))
	mat.set_shader_parameter("surface_tex_scale", uv_scale)
	mat.set_shader_parameter("surface_tex_mode", mode)


func _apply_lighting_and_environment(
	preset_id: StringName,
	palette: VenuePaletteData,
	result: VenueBuildResult
) -> void:
	if _world_environment != null:
		var env: Environment = Environment.new()
		env.background_mode = Environment.BG_COLOR
		env.background_color = palette.fog_bg_color
		env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.ambient_light_color = palette.ambient_color
		env.ambient_light_energy = (
			0.44 if preset_id == VenuePaletteData.PRESET_PRO_ARENA else (
				0.58 if preset_id == VenuePaletteData.PRESET_COLLEGE_ARENA else 0.55
			)
		)
		env.glow_enabled = false
		env.fog_enabled = true
		env.fog_light_color = palette.fog_bg_color
		env.fog_density = 0.0040 if preset_id == VenuePaletteData.PRESET_PRO_ARENA else 0.0055
		_world_environment.environment = env

	if _key_light != null:
		_key_light.visible = true
		_key_light.light_color = palette.key_light_color
		_key_light.light_energy = VenuePaletteData.DEFAULT_KEY_ENERGY
		_key_light.shadow_enabled = true
		_key_light.shadow_blur = 0.0

	if _fill_light != null:
		_fill_light.visible = true
		_fill_light.light_color = palette.fill_light_color
		_fill_light.light_energy = VenuePaletteData.DEFAULT_FILL_ENERGY
		_fill_light.shadow_enabled = false

	var active_fixtures: int = mini(result.fixture_positions.size(), VenuePaletteData.MAX_FIXTURE_LIGHTS)
	for i: int in range(VenuePaletteData.MAX_FIXTURE_LIGHTS):
		var light: OmniLight3D = _fixture_lights[i]
		if i < active_fixtures:
			light.position = result.fixture_positions[i]
			light.light_color = result.fixture_colors[i]
			light.light_energy = result.fixture_energies[i]
			light.omni_range = result.fixture_ranges[i]
			light.visible = true
			_fixture_base_energies[i] = result.fixture_energies[i]
		else:
			light.visible = false
			light.light_energy = 0.0
			_fixture_base_energies[i] = 0.0

	_fixture_flicker_active = result.fixture_flicker_enabled
	_flicker_time_sec = 0.0


func _step_fixture_flicker(dt: float) -> void:
	if not _fixture_flicker_active:
		return
	_flicker_time_sec += dt
	for i: int in range(VenuePaletteData.MAX_FIXTURE_LIGHTS):
		var light: OmniLight3D = _fixture_lights[i]
		if not light.visible:
			continue
		var phase: float = _flicker_time_sec + float(i) * 1.73
		# Subtle outdoor sodium/porch bulb hum + occasional slight dip (never harsh strobe)
		var wave: float = sin(phase * 11.0) * 0.025 + sin(phase * 29.0) * 0.015
		var dip: float = -0.09 if sin(phase * 2.3) > 0.96 else 0.0
		light.light_energy = maxf(0.2, _fixture_base_energies[i] * (1.0 + wave + dip))


func _snap_camera_to_broadcast() -> void:
	if _camera == null:
		return
	_camera.fov = BROADCAST_FOV
	_camera.position = BROADCAST_POS
	if _camera.is_inside_tree():
		_camera.look_at(BROADCAST_TARGET, Vector3.UP)


func _step_camera(dt: float) -> void:
	if _camera == null or not _camera.is_inside_tree():
		return
	var desired_pos: Vector3 = BUILDER_STAGE_POS if _builder_camera_mode else (HERO_SHOWCASE_POS if _hero_camera_mode else BROADCAST_POS)
	var desired_target: Vector3 = BUILDER_STAGE_TARGET if _builder_camera_mode else (HERO_SHOWCASE_TARGET if _hero_camera_mode else BROADCAST_TARGET)
	if _orbit_enabled:
		_orbit_angle = fmod(_orbit_angle + ORBIT_SPEED_RAD * dt, TAU)
		if _hero_camera_mode:
			desired_pos = Vector3(
				sin(_orbit_angle) * HERO_ORBIT_RADIUS,
				HERO_ORBIT_HEIGHT,
				HERO_SHOWCASE_TARGET.z + cos(_orbit_angle) * HERO_ORBIT_RADIUS
			)
			desired_target = HERO_SHOWCASE_TARGET
		else:
			desired_pos = Vector3(
				sin(_orbit_angle) * ORBIT_RADIUS,
				ORBIT_HEIGHT,
				ORBIT_TARGET.z + cos(_orbit_angle) * ORBIT_RADIUS
			)
			desired_target = ORBIT_TARGET

	var blend: float = 1.0 - exp(-CAMERA_LERP_SPEED * dt)
	_camera.position = _camera.position.lerp(desired_pos, blend)
	_camera.look_at(desired_target, Vector3.UP)
