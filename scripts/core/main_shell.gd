class_name MainShell
extends Node
## Dual-resolution boot shell: locks 3D world rendering to a 960x540 SubViewport
## with nearest-neighbor integer-ish scaling while rendering HUD/UI at native resolution.

const WORLD_WIDTH: int = 960
const WORLD_HEIGHT: int = 540
const WORLD_RESOLUTION: Vector2i = Vector2i(WORLD_WIDTH, WORLD_HEIGHT)
const INTEGER_SNAP_TOLERANCE: float = 1.12
const BROADCAST_CAMERA_FOV: float = 55.0

@onready var _world_viewport: SubViewport = %WorldSubViewport
@onready var _world_environment: WorldEnvironment = %BootWorldEnvironment
@onready var _key_light: DirectionalLight3D = %BootKeyLight
@onready var _fill_light: DirectionalLight3D = %BootFillLight
@onready var _boot_camera: Camera3D = %BootCamera
@onready var _world_display: TextureRect = %WorldDisplay
@onready var _boot_badge_panel: PanelContainer = %BootBadgePanel
@onready var _boot_badge_label: Label = %BootBadgeLabel
@onready var _perf_debug_hud: PerfDebugHud = %PerfDebugHud

var _active_palette: VenuePaletteData = null


func _ready() -> void:
	_configure_world_viewport()
	_apply_venue_palette(VenuePaletteData.create_preset(VenuePaletteData.PRESET_DRIVEWAY))
	_bind_world_display()
	_configure_boot_hud()

	var root_vp: Viewport = get_viewport()
	if root_vp != null:
		root_vp.size_changed.connect(_on_root_viewport_resized)
	_on_root_viewport_resized()


func get_world_viewport() -> SubViewport:
	return _world_viewport


func get_perf_debug_hud() -> PerfDebugHud:
	return _perf_debug_hud


func get_active_palette() -> VenuePaletteData:
	return _active_palette


static func compute_display_rect(window_size: Vector2) -> Rect2:
	if window_size.x <= 0.0 or window_size.y <= 0.0:
		return Rect2(Vector2.ZERO, Vector2(float(WORLD_WIDTH), float(WORLD_HEIGHT)))

	var raw_scale: float = minf(
		window_size.x / float(WORLD_WIDTH),
		window_size.y / float(WORLD_HEIGHT)
	)
	var applied_scale: float = raw_scale
	if raw_scale >= 1.0:
		var floored_scale: float = floorf(raw_scale)
		if floored_scale >= 1.0 and (raw_scale / floored_scale) <= INTEGER_SNAP_TOLERANCE:
			applied_scale = floored_scale

	var display_size: Vector2 = Vector2(
		roundf(float(WORLD_WIDTH) * applied_scale),
		roundf(float(WORLD_HEIGHT) * applied_scale)
	)
	var origin: Vector2 = ((window_size - display_size) * 0.5).floor()
	assert(display_size.x > 0.0 and display_size.y > 0.0, "Computed display rect must have positive size")
	return Rect2(origin, display_size)


func _configure_world_viewport() -> void:
	assert(_world_viewport != null, "MainShell requires %WorldSubViewport")
	_world_viewport.size = WORLD_RESOLUTION
	_world_viewport.own_world_3d = true
	_world_viewport.msaa_3d = Viewport.MSAA_DISABLED
	_world_viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	_world_viewport.use_taa = false
	_world_viewport.scaling_3d_scale = 1.0
	_world_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS

	if _boot_camera != null:
		_boot_camera.fov = BROADCAST_CAMERA_FOV


func _apply_venue_palette(palette: VenuePaletteData) -> void:
	assert(palette != null, "VenuePaletteData must not be null")
	var validation_errors: PackedStringArray = palette.validate()
	assert(validation_errors.is_empty(), "Invalid VenuePaletteData: %s" % ", ".join(validation_errors))
	_active_palette = palette

	if _world_environment != null:
		var env: Environment = Environment.new()
		env.background_mode = Environment.BG_COLOR
		env.background_color = palette.fog_bg_color
		env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.ambient_light_color = palette.ambient_color
		env.ambient_light_energy = 1.0
		env.glow_enabled = false
		env.fog_enabled = true
		env.fog_light_color = palette.fog_bg_color
		env.fog_density = 0.008
		_world_environment.environment = env

	if _key_light != null:
		_key_light.light_color = palette.key_light_color
		_key_light.light_energy = palette.key_light_energy
		_key_light.shadow_enabled = true

	if _fill_light != null:
		_fill_light.light_color = palette.fill_light_color
		_fill_light.light_energy = palette.fill_light_energy
		_fill_light.shadow_enabled = false


func _bind_world_display() -> void:
	assert(_world_display != null, "MainShell requires %WorldDisplay")
	_world_display.texture = _world_viewport.get_texture()
	_world_display.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_world_display.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_world_display.stretch_mode = TextureRect.STRETCH_SCALE


func _configure_boot_hud() -> void:
	assert(_active_palette != null, "Palette must be applied before configuring HUD")
	if _boot_badge_panel != null:
		var style: StyleBoxFlat = StyleBoxFlat.new()
		style.bg_color = Color(0.08, 0.09, 0.11, 0.88)
		style.border_color = _active_palette.accent_color
		style.set_border_width_all(2)
		style.set_corner_radius_all(3)
		_boot_badge_panel.add_theme_stylebox_override("panel", style)

	if _boot_badge_label != null:
		_boot_badge_label.text = (
			"OPEN LANE  |  PHASE 0 BOOT SHELL\n"
			+ "3D: %dx%d NEAREST  |  UI: NATIVE  |  NO BLOOM"
		) % [WORLD_WIDTH, WORLD_HEIGHT]

	if _perf_debug_hud != null:
		_perf_debug_hud.configure(_world_viewport, _active_palette)


func _on_root_viewport_resized() -> void:
	if _world_display == null:
		return
	var root_vp: Viewport = get_viewport()
	if root_vp == null:
		return
	var visible_size: Vector2 = root_vp.get_visible_rect().size
	var target_rect: Rect2 = compute_display_rect(visible_size)
	_world_display.position = target_rect.position
	_world_display.size = target_rect.size
