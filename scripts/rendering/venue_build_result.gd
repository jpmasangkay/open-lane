class_name VenueBuildResult
extends RefCounted
## Immutable build output of VenueBuilder: merged zone ArrayMeshes, exact court metrics,
## bounded fixture light descriptors (<= 4), and precomputed MultiMesh crowd seat anchors.

var preset_id: StringName = VenuePaletteData.PRESET_DRIVEWAY
var seed_used: int = 0

# Merged per-zone static meshes (keeps venue draw calls tiny)
var court_mesh: ArrayMesh = null
var framing_mesh: ArrayMesh = null
var hero_props_mesh: ArrayMesh = null
var accent_mesh: ArrayMesh = null
var net_mesh: ArrayMesh = null
var signage_mesh: ArrayMesh = null
var backdrop_mesh: ArrayMesh = null
var horizon_mesh: ArrayMesh = null

# Exact real-world scale metrics
var rim_center: Vector3 = Vector3(0.0, 3.05, -5.42)
var rim_top_y: float = 3.05
var court_size: Vector2 = Vector2(15.0, 14.0)
var three_point_radius: float = 6.75
var uses_chain_net: bool = true

# Exact generated geometry & draw-call counts (including next_pass outline pass on hero_props)
var base_triangle_count: int = 0
var outline_triangle_count: int = 0
var total_rendered_triangles: int = 0
var venue_draw_calls: int = 0
var signage_triangle_count: int = 0
var signage_glyph_quad_count: int = 0
var backdrop_triangle_count: int = 0
var horizon_triangle_count: int = 0
var team_ribbon_text: String = ""

# Fixture light descriptors (strictly <= VenuePaletteData.MAX_FIXTURE_LIGHTS = 4)
var fixture_positions: PackedVector3Array = PackedVector3Array()
var fixture_colors: PackedColorArray = PackedColorArray()
var fixture_energies: PackedFloat32Array = PackedFloat32Array()
var fixture_ranges: PackedFloat32Array = PackedFloat32Array()
var fixture_flicker_enabled: bool = false

# Crowd spectator seat anchors (consumed by CrowdSystem)
var crowd_seat_positions: PackedVector3Array = PackedVector3Array()
var crowd_seat_yaws: PackedFloat32Array = PackedFloat32Array()
