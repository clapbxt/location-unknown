class_name ShadowManager extends MultiMeshInstance2D

@export var distance_between_cells: int = 22
@export var random_offset: float = 0.0
@export var scale_speed: float = 8.0

## How many frames between rebuilds per dynamic light.
@export var rebuild_interval: int = 6

## Boundary rays for open areas with no nearby occluders.
@export var boundary_rays: int = 14

## Collision mask for occluder bodies (walls etc.).
@export_flags_2d_physics var occluder_mask: int = 5

@export var debug_enabled: bool = false
@export var debug_log_interval: int = 120

const GRID_CORNER1 := Vector2i(-1600, -700)
const GRID_CORNER2 := Vector2i(2000, 640)

const SCALE_EPSILON     := 0.001
const MOVE_THRESHOLD_SQ := 9.0
const EPSILON_ANGLE     := 0.00015


# ─── Per-light data ───────────────────────────────────────────────────────────

class LightData:
	extends RefCounted

	var area: Area2D
	var colliders: Array[CollisionShape2D] = []

	var enabled: bool = false
	var is_static: bool = true

	var covered: Dictionary = {}
	var poly: PackedVector2Array = PackedVector2Array()

	var has_state: bool = false
	var last_area_xf: Transform2D = Transform2D.IDENTITY
	var last_collider_xfs: Array[Transform2D] = []


# ─── State ────────────────────────────────────────────────────────────────────

var space_state: PhysicsDirectSpaceState2D

var _probe: CircleShape2D = CircleShape2D.new()
var _sq: PhysicsShapeQueryParameters2D = PhysicsShapeQueryParameters2D.new()
var _rq: PhysicsRayQueryParameters2D = PhysicsRayQueryParameters2D.new()

var shadow_scale: PackedFloat32Array = PackedFloat32Array()
var shadow_target: PackedFloat32Array = PackedFloat32Array()
var shadow_count: PackedInt32Array = PackedInt32Array()
var shadow_pos: Array[Vector2] = []
var shadow_base_xf: Array[Transform2D] = []
var shadow_lights: Array[Dictionary] = []

var _dirty: Dictionary = {}

var chunk_map: Dictionary = {}
var chunk_size: float = 0.0

var all_lights: Array[Area2D] = []
var light_data: Array[LightData] = []
var active_lights: Array[int] = []
var active_light_set: Dictionary = {}
var last_active: Array[int] = []
var last_active_set: Dictionary = {}

var transition_idx: Array[int] = []
var transition_set: Dictionary = {}

var mm: MultiMesh
var _frame: int = 0

var _w_start: int = 0
var _w_refreshes: int = 0
var _w_skips: int = 0
var _w_rays: int = 0

var shadow_blocked: PackedByteArray = PackedByteArray()

# ─── Ready ────────────────────────────────────────────────────────────────────

func _ready() -> void:
	WorldGlobal.shadow_manager = self
	WorldGlobal.shadow_manager_ready = true
	
	mm = multimesh
	if mm == null:
		mm = MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_2D
		multimesh = mm

	if mm.transform_format != MultiMesh.TRANSFORM_2D:
		mm.transform_format = MultiMesh.TRANSFORM_2D

	if distance_between_cells <= 0:
		push_error("ShadowSystem: distance_between_cells must be > 0")
		return

	chunk_size = float(distance_between_cells) * 4.0

	var cols := int(ceil((GRID_CORNER2.x - GRID_CORNER1.x) / float(distance_between_cells))) + 1
	var rows := int(ceil((GRID_CORNER2.y - GRID_CORNER1.y) / float(distance_between_cells))) + 1
	var total := cols * rows

	mm.instance_count = total

	shadow_scale.resize(total)
	shadow_target.resize(total)
	shadow_count.resize(total)
	shadow_pos.resize(total)
	shadow_base_xf.resize(total)
	shadow_lights.resize(total)

	for i in range(total):
		shadow_scale[i] = 1.0
		shadow_target[i] = 1.0
		shadow_count[i] = 0
		shadow_lights[i] = {}

	var idx := 0
	for row in range(rows):
		for col in range(cols):
			var wpos := Vector2(
				GRID_CORNER1.x + col * distance_between_cells + randf_range(-random_offset, random_offset),
				GRID_CORNER1.y + row * distance_between_cells + randf_range(-random_offset, random_offset)
			)
			shadow_pos[idx] = wpos
			shadow_base_xf[idx] = Transform2D(0.0, wpos)
			mm.set_instance_color(idx, Color(0.0, 1.0, 0.0, 1.0))
			mm.set_instance_transform_2d(idx, shadow_base_xf[idx])
			idx += 1

	for i in range(total):
		var key := _to_chunk(shadow_pos[i])
		if not chunk_map.has(key):
			chunk_map[key] = []
		(chunk_map[key] as Array).append(i)

	_sq.shape = _probe
	_sq.collision_mask = occluder_mask
	_sq.collide_with_bodies = true
	_sq.collide_with_areas = false

	_rq.collision_mask = occluder_mask
	_rq.collide_with_bodies = true
	_rq.collide_with_areas = false

	space_state = get_world_2d().direct_space_state

	shadow_blocked.resize(total)

	for i in range(total):
		shadow_blocked[i] = 0
	_mark_blocked_cells()


func _mark_blocked_cells() -> void:
	var pq := PhysicsPointQueryParameters2D.new()
	pq.collision_mask = occluder_mask
	pq.collide_with_bodies = true
	pq.collide_with_areas = false

	for i in range(shadow_pos.size()):
		pq.position = shadow_pos[i]

		var hit := space_state.intersect_point(pq, 1)

		if not hit.is_empty():
			var collider = hit[0].collider
			if !(collider and collider.is_in_group("shadow_blockers")):
				return
				
			shadow_blocked[i] = 1

			# keep it visible exactly as normal
			shadow_scale[i] = 1.0
			shadow_target[i] = 1.0
			
			mm.set_instance_color(i, Color(0.0, 1.0, 0.0, 0.0))
			#mm.set_instance_transform_2d(i, shadow_base_xf[i])

# ─── Process ──────────────────────────────────────────────────────────────────

func _process(delta: float) -> void:
	_frame += 1
	_sync_lights()
	_tick_transitions(delta)
	_flush_transforms()

	if debug_enabled and debug_log_interval > 0 and (_frame - _w_start) >= debug_log_interval:
		print("[Shadow] frames %d→%d  refreshes=%d  skips=%d  rays=%d  active=%d  transitions=%d  dirty=%d" % [
			_w_start, _frame,
			_w_refreshes, _w_skips, _w_rays,
			active_lights.size(), transition_idx.size(),
			_dirty.size()
		])
		_w_start = _frame
		_w_refreshes = 0
		_w_skips = 0
		_w_rays = 0


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("debug"):
		visible = !visible


# ─── Public API ───────────────────────────────────────────────────────────────

func add_light(area: Area2D, is_static: bool = true) -> int:
	var d := LightData.new()
	d.area = area
	d.is_static = is_static
	d.colliders = _find_colliders(area)

	if d.colliders.is_empty():
		push_warning("ShadowSystem: no CollisionShape2D on '%s'" % area.name)

	all_lights.append(area)
	light_data.append(d)
	return all_lights.size() - 1


func set_light_active(id: int, on: bool) -> void:
	if not _ok(id):
		return

	var d := light_data[id]
	if d.enabled == on:
		return

	d.enabled = on

	if on:
		if not active_light_set.has(id):
			active_light_set[id] = true
			active_lights.append(id)
	else:
		_erase_active(id)
		_clear_light(id)


func set_light_static(id: int, is_static: bool) -> void:
	if not _ok(id):
		return

	var d := light_data[id]
	if d.is_static == is_static:
		return

	d.is_static = is_static
	d.has_state = false

	if d.enabled:
		_rebuild(id)


func toggle_light(id: int) -> bool:
	if not _ok(id):
		return false

	var s := not light_data[id].enabled
	set_light_active(id, s)
	return s


## Force an immediate rebuild.
func update_lighting(id: int) -> void:
	if not _ok(id) or not light_data[id].enabled:
		return

	light_data[id].has_state = false
	_rebuild(id)


# ─── Light sync ───────────────────────────────────────────────────────────────

func _sync_lights() -> void:
	var changed := false

	for id in last_active:
		if not active_light_set.has(id):
			_clear_light(id)
			changed = true

	for id in active_lights:
		var d := light_data[id]
		if not d.enabled or d.colliders.is_empty():
			continue

		if not last_active_set.has(id):
			d.has_state = false
			_rebuild(id)
			changed = true
			continue

		if d.is_static:
			if not d.has_state:
				_rebuild(id)
			continue

		_maybe_rebuild(id)

	if changed or last_active.size() != active_lights.size():
		last_active = active_lights.duplicate()
		last_active_set = active_light_set.duplicate()


func _maybe_rebuild(id: int) -> void:
	var d := light_data[id]
	if not d.enabled or d.colliders.is_empty():
		return

	if not d.has_state:
		_rebuild(id)
		return

	var interval := maxi(rebuild_interval, 1)
	if _frame % interval != id % interval:
		_w_skips += 1
		return

	if not _changed(d):
		_w_skips += 1
		return

	_rebuild(id)


# ─── Rebuild ──────────────────────────────────────────────────────────────────

func _rebuild(id: int) -> void:
	var d := light_data[id]
	if d.colliders.is_empty():
		return

	_w_refreshes += 1

	var new_covered: Dictionary = {}

	if d.is_static:
		new_covered = _build_static_coverage(d)
	else:
		var poly := _build_poly(d)
		d.poly = poly
		new_covered = _build_dynamic_coverage(d, poly)

	for si_v in d.covered.keys():
		var si := int(si_v)
		if not new_covered.has(si):
			_remove_shadow(si, id)

	for si_v in new_covered.keys():
		var si := int(si_v)
		if not d.covered.has(si):
			_add_shadow(si, id)

	d.covered = new_covered
	_save_state(d)


func _build_static_coverage(d: LightData) -> Dictionary:
	var out: Dictionary = {}
	var aabb := _aabb_multi(d.colliders)

	for si in _candidates(aabb):
		var wp := shadow_pos[si]
		if _in_any_shape(d.colliders, wp):
			out[si] = true

	return out


func _build_dynamic_coverage(d: LightData, poly: PackedVector2Array) -> Dictionary:
	var out: Dictionary = {}
	if poly.size() < 3:
		return out

	var aabb := _aabb_multi(d.colliders)

	for si in _candidates(aabb):
		var wp := shadow_pos[si]
		if _in_any_shape(d.colliders, wp) and _in_poly(wp, poly):
			out[si] = true

	return out


func _clear_light(id: int) -> void:
	if not _ok(id):
		return

	var d := light_data[id]
	for v in d.covered.keys():
		_remove_shadow(int(v), id)

	d.covered.clear()
	d.poly.clear()


# ─── Visibility polygon (dynamic lights only) ─────────────────────────────────

func _build_poly(d: LightData) -> PackedVector2Array:
	var lp: Vector2 = d.area.global_position
	var aabb := _aabb_multi(d.colliders)
	var max_range: float = aabb.size.length() + 64.0

	_probe.radius = max_range
	_sq.transform = Transform2D(0.0, lp)
	_sq.exclude = [d.area]

	var nearby := space_state.intersect_shape(_sq, 128)

	var angles: Array[float] = []
	angles.resize(boundary_rays)
	for i in range(boundary_rays):
		angles[i] = float(i) * TAU / float(boundary_rays)

	for result in nearby:
		var body: Node = result.collider
		for child in body.get_children():
			var cs := child as CollisionShape2D
			if cs == null or cs.disabled:
				continue

			for v in _silhouette(cs):
				var diff := v - lp
				if diff.length_squared() < 1.0:
					continue

				var a := diff.angle()
				angles.append(a - EPSILON_ANGLE)
				angles.append(a)
				angles.append(a + EPSILON_ANGLE)

	angles.sort()

	var poly := PackedVector2Array()
	poly.resize(angles.size())
	var count := 0
	var prev := -INF

	_rq.exclude = [d.area]

	for angle in angles:
		if angle - prev < EPSILON_ANGLE * 0.5:
			continue

		prev = angle

		var dir := Vector2(cos(angle), sin(angle))
		var end := lp + dir * max_range

		_rq.from = lp
		_rq.to = end

		var hit := space_state.intersect_ray(_rq)
		poly[count] = hit["position"] if not hit.is_empty() else end
		count += 1

	poly.resize(count)
	_w_rays += count
	return poly


func _silhouette(cs: CollisionShape2D) -> Array[Vector2]:
	var verts: Array[Vector2] = []
	if cs == null or cs.shape == null:
		return verts

	var s := cs.shape
	var xf := cs.global_transform

	if s is RectangleShape2D:
		var e := (s as RectangleShape2D).size * 0.5
		verts.append(xf * Vector2(-e.x, -e.y))
		verts.append(xf * Vector2( e.x, -e.y))
		verts.append(xf * Vector2( e.x,  e.y))
		verts.append(xf * Vector2(-e.x,  e.y))
	elif s is CircleShape2D:
		var r := (s as CircleShape2D).radius
		for i in range(8):
			var a := float(i) * TAU / 8.0
			verts.append(xf * Vector2(cos(a) * r, sin(a) * r))
	elif s is ConvexPolygonShape2D:
		for p in (s as ConvexPolygonShape2D).points:
			verts.append(xf * p)
	elif s is ConcavePolygonShape2D:
		for p in (s as ConcavePolygonShape2D).segments:
			verts.append(xf * p)
	elif s is CapsuleShape2D:
		var r := (s as CapsuleShape2D).radius
		var h := maxf((s as CapsuleShape2D).height * 0.5 - r, 0.0)
		verts.append(xf * Vector2(0.0, -(h + r)))
		verts.append(xf * Vector2(0.0,  (h + r)))
		verts.append(xf * Vector2(-r, -h))
		verts.append(xf * Vector2( r, -h))
		verts.append(xf * Vector2(-r,  h))
		verts.append(xf * Vector2( r,  h))

	return verts


func _in_poly(pt: Vector2, poly: PackedVector2Array) -> bool:
	var n := poly.size()
	if n < 3:
		return false

	var inside := false
	var j := n - 1
	for i in range(n):
		var a := poly[i]
		var b := poly[j]
		if (a.y > pt.y) != (b.y > pt.y):
			if pt.x < (b.x - a.x) * (pt.y - a.y) / (b.y - a.y) + a.x:
				inside = !inside
		j = i

	return inside


# ─── Transitions ──────────────────────────────────────────────────────────────

func _tick_transitions(delta: float) -> void:
	if transition_idx.is_empty():
		return

	var speed := delta * scale_speed
	var i := 0

	while i < transition_idx.size():
		var si: int = transition_idx[i]
		var cur: float = lerp(shadow_scale[si], shadow_target[si], speed)

		if abs(cur - shadow_target[si]) <= SCALE_EPSILON:
			cur = shadow_target[si]
			transition_set.erase(si)

			var last := transition_idx.size() - 1
			if i != last:
				transition_idx[i] = transition_idx[last]
			transition_idx.resize(last)
		else:
			i += 1

		shadow_scale[si] = cur
		_dirty[si] = true


func _flush_transforms() -> void:
	if _dirty.is_empty():
		return

	for si_v in _dirty.keys():
		var si := int(si_v)
		var s := shadow_scale[si]
		var t := shadow_base_xf[si]
		t.x *= s
		t.y *= s
		mm.set_instance_transform_2d(si, t)

	_dirty.clear()


# ─── Shadow instance helpers ──────────────────────────────────────────────────

func _add_shadow(si: int, lid: int) -> void:
	if shadow_blocked[si] == 1:
		return
		
	if shadow_lights[si].has(lid):
		return

	shadow_lights[si][lid] = true
	shadow_count[si] += 1
	if shadow_count[si] == 1:
		_set_target(si, 0.0)


func _remove_shadow(si: int, lid: int) -> void:
	if shadow_blocked[si] == 1:
		return
		
	if not shadow_lights[si].has(lid):
		return

	shadow_lights[si].erase(lid)
	shadow_count[si] = maxi(0, shadow_count[si] - 1)
	if shadow_count[si] == 0:
		_set_target(si, 1.0)


func hide_shadow_instance(i: int) -> void:
	_set_target(i, 0.0)


func show_shadow_instance(i: int) -> void:
	_set_target(i, 1.0)


func _set_target(i: int, t: float) -> void:
	if shadow_blocked[i] == 1:
		return
		
	if is_equal_approx(shadow_target[i], t):
		return

	shadow_target[i] = t
	if not transition_set.has(i):
		transition_set[i] = true
		transition_idx.append(i)


# ─── Spatial helpers ──────────────────────────────────────────────────────────

func get_shadow_position(i: int) -> Vector2:
	return shadow_pos[i]


func _to_chunk(pos: Vector2) -> Vector2i:
	return Vector2i(int(floor(pos.x / chunk_size)), int(floor(pos.y / chunk_size)))


func _candidates(rect: Rect2) -> Array[int]:
	var mn := _to_chunk(rect.position)
	var mx := _to_chunk(rect.end)
	var out: Array[int] = []

	for cy in range(mn.y, mx.y + 1):
		for cx in range(mn.x, mx.x + 1):
			var key := Vector2i(cx, cy)
			if chunk_map.has(key):
				out.append_array(chunk_map[key])

	return out


# ─── Shape helpers ────────────────────────────────────────────────────────────

func _aabb(cs: CollisionShape2D) -> Rect2:
	var s := cs.shape
	var xf := cs.global_transform

	if s is CircleShape2D:
		var r := (s as CircleShape2D).radius
		var c := xf.origin
		return Rect2(c - Vector2(r, r), Vector2(r * 2.0, r * 2.0))

	if s is RectangleShape2D:
		var e := (s as RectangleShape2D).size * 0.5
		return _pts_rect([
			xf * Vector2(-e.x, -e.y), xf * Vector2( e.x, -e.y),
			xf * Vector2( e.x,  e.y), xf * Vector2(-e.x,  e.y)
		])

	var r := s.get_rect()
	return _pts_rect([
		xf * r.position,
		xf * (r.position + Vector2(r.size.x, 0.0)),
		xf * (r.position + r.size),
		xf * (r.position + Vector2(0.0, r.size.y))
	])


func _shape_contains_local_point(s: Shape2D, p: Vector2) -> bool:
	if s is CircleShape2D:
		var r := (s as CircleShape2D).radius
		return p.length_squared() <= r * r

	if s is RectangleShape2D:
		var e := (s as RectangleShape2D).size * 0.5
		return abs(p.x) <= e.x and abs(p.y) <= e.y

	if s is ConvexPolygonShape2D:
		return Geometry2D.is_point_in_polygon(p, (s as ConvexPolygonShape2D).points)

	if s is CapsuleShape2D:
		var cap := s as CapsuleShape2D
		var r := cap.radius
		var h := maxf(cap.height * 0.5 - r, 0.0)
		var q := Vector2(abs(p.x), abs(p.y))
		if q.y <= h and q.x <= r:
			return true
		var dy := maxf(q.y - h, 0.0)
		return (q.x * q.x + dy * dy) <= r * r

	if s is ConcavePolygonShape2D:
		# Fallback for uncommon light shapes.
		return s.get_rect().has_point(p)

	return s.get_rect().has_point(p)


func _in_shape(s: Shape2D, lp: Vector2) -> bool:
	return _shape_contains_local_point(s, lp)


func _pts_rect(pts: Array[Vector2]) -> Rect2:
	var mn := pts[0]
	var mx := pts[0]
	for p in pts:
		mn.x = min(mn.x, p.x)
		mn.y = min(mn.y, p.y)
		mx.x = max(mx.x, p.x)
		mx.y = max(mx.y, p.y)
	return Rect2(mn, mx - mn)


# ─── Light state cache ────────────────────────────────────────────────────────

func _changed(d: LightData) -> bool:
	if not d.has_state:
		return true

	if d.area == null:
		return true

	if _xf_changed(d.area.global_transform, d.last_area_xf):
		return true

	if d.last_collider_xfs.size() != d.colliders.size():
		return true

	for i in range(d.colliders.size()):
		var cs := d.colliders[i]
		if cs == null or cs.shape == null:
			continue
		if _xf_changed(cs.global_transform, d.last_collider_xfs[i]):
			return true

	return false


func _save_state(d: LightData) -> void:
	if d.area != null:
		d.last_area_xf = d.area.global_transform

	d.last_collider_xfs.resize(d.colliders.size())
	for i in range(d.colliders.size()):
		var cs := d.colliders[i]
		if cs == null or cs.shape == null:
			d.last_collider_xfs[i] = Transform2D.IDENTITY
		else:
			d.last_collider_xfs[i] = cs.global_transform

	d.has_state = true


func _xf_changed(a: Transform2D, b: Transform2D) -> bool:
	return a.origin.distance_squared_to(b.origin) > MOVE_THRESHOLD_SQ or not _v2eq(a.x, b.x) or not _v2eq(a.y, b.y)


# ─── Util ─────────────────────────────────────────────────────────────────────

func _find_colliders(area: Area2D) -> Array[CollisionShape2D]:
	if area == null:
		return []

	var result: Array[CollisionShape2D] = []

	var direct := area.get_node_or_null("CollisionShape2D") as CollisionShape2D
	if direct:
		result.append(direct)

	for node in area.find_children("*", "CollisionShape2D", true, false):
		var cs := node as CollisionShape2D
		if cs and not result.has(cs):
			result.append(cs)

	return result


func _erase_active(id: int) -> void:
	if not active_light_set.has(id):
		return

	active_light_set.erase(id)
	var i := active_lights.find(id)
	if i == -1:
		return

	var last := active_lights.size() - 1
	if i != last:
		active_lights[i] = active_lights[last]
	active_lights.resize(last)


func _ok(id: int) -> bool:
	return id >= 0 and id < light_data.size()


func _v2eq(a: Vector2, b: Vector2) -> bool:
	return is_equal_approx(a.x, b.x) and is_equal_approx(a.y, b.y)


func _in_any_shape(colliders: Array[CollisionShape2D], wp: Vector2) -> bool:
	for cs in colliders:
		if cs == null or cs.shape == null:
			continue

		var inv := cs.global_transform.affine_inverse()
		if _in_shape(cs.shape, inv * wp):
			return true

	return false


func _aabb_multi(colliders: Array[CollisionShape2D]) -> Rect2:
	var first := true
	var out := Rect2()

	for cs in colliders:
		if cs == null or cs.shape == null:
			continue

		var r := _aabb(cs)

		if first:
			out = r
			first = false
		else:
			out = out.merge(r)

	return out
