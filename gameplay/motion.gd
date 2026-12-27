extends RefCounted
## Foot-based hulls. Build collision bins from the actual level instances.
## A moved crate, a new floor, or a relocated ramp is picked up on play.
const STEP = 0.43
const EPS = 0.00001
var bins = {}
var doors = []
var space: PhysicsDirectSpaceState3D
var ray_q := PhysicsRayQueryParameters3D.new()
var grids = {}
var blockers = []
var bottomless = true
var gate_serial = 0


func setup(root: Node3D):
	space = root.get_world_3d().direct_space_state
	ray_q.collision_mask = 1
	ray_q.hit_from_inside = true
	for node in root.find_children("*", "CollisionShape3D", true, false):
		if node.disabled or not (node.get_parent() is StaticBody3D):
			continue
		var x: Transform3D = node.global_transform
		var a = {
			"center": x.origin,
			"dir": 0,
			"deck": false,
			"door": -1,
			"floor": node.get_meta("floor", false),
			"src": node
		}
		if node.get_meta("ramp", false):
			# Cardinal yaw rotations and nonuniform scaling keep the visual and
			# movement surfaces aligned when placing a second loading ramp.
			var size = x.basis.get_scale().abs()
			a.along_x = absf(x.basis.z.x) > absf(x.basis.z.z)
			a.dir = node.get_meta("dir", 1) * signf(x.basis.z.x if a.along_x else x.basis.z.z)
			a.b = x.origin.y
			a.h = a.b + node.get_meta("h") * size.y
			var across = node.get_meta("w") * size.x
			a.run = node.get_meta("d") * size.z
			a.w = a.run if a.along_x else across
			a.d = across if a.along_x else a.run
			a.uphill = (Vector3.RIGHT if a.along_x else Vector3.BACK) * a.dir
		elif node.shape is BoxShape3D:
			var box: AABB = x * AABB(-node.shape.size * 0.5, node.shape.size)
			a.w = box.size.x * 0.5
			a.d = box.size.z * 0.5
			a.h = box.end.y
			a.b = box.position.y
			if node.get_meta("moving", false):
				a.door = node.get_meta("index", 0)
				doors.append(a)
			if a.floor:
				bottomless = false
		else:
			continue
		blockers.append(a)
		for i in range(
			floori((x.origin.x - a.w - 1.6) / 4.0), floori((x.origin.x + a.w + 1.6) / 4.0) + 1
		):
			for j in range(
				floori((x.origin.z - a.d - 1.6) / 4.0), floori((x.origin.z + a.d + 1.6) / 4.0) + 1
			):
				var cell = Vector2i(i, j)
				if not bins.has(cell):
					bins[cell] = []
				bins[cell].append(a)
	for a in blockers:
		if a.dir:
			var lip = a.center + a.uphill * a.run
			for b in blockers:
				if b.dir or absf(b.h - a.h) > 0.16:
					continue
				if absf(lip.x - b.center.x) < b.w + 0.07 and absf(lip.z - b.center.z) < b.d + 0.07:
					b.deck = true


func update_gates():
	for a in doors:
		var was_open = a.b >= 1.94
		a.h = a.src.global_position.y + a.src.shape.size.y * 0.5
		a.b = a.h - a.src.shape.size.y
		if (a.b >= 1.94) != was_open:
			grids.clear()
			gate_serial += 1


func near(pos: Vector3) -> Array:
	return bins.get(Vector2i(floori(pos.x / 4), floori(pos.z / 4)), [])


func top(a, x: float, z: float) -> float:
	if not a.dir:
		return a.h
	var offset = x - a.center.x if a.along_x else z - a.center.z
	return a.b + (a.h - a.b) * (0.5 + a.dir * clampf(offset / (2 * a.run), -0.5, 0.5))


func height(pos: Vector3, limit: float = 100.0) -> float:
	var y = 0.0
	for a in near(pos):
		if absf(pos.x - a.center.x) > a.w or absf(pos.z - a.center.z) > a.d:
			continue
		var t = top(a, pos.x, pos.z)
		if t > y and t <= limit + EPS:
			y = t
	return y


func move(e: Dictionary, delta: Vector3, dt: float):
	var n = maxi(1, maxi(ceili(delta.length() / clampf(e.r * 0.64, 0.04, 0.18)), ceili(dt * 90)))
	var t = dt / n
	var r: float = e.r
	var pos: Vector3 = e.pos
	for i in n:
		var x = pos.x + delta.x / n
		var z = pos.z + delta.z / n
		var grounded: bool = e.ground and e.vy <= 0
		var step = STEP if grounded else 0.085
		var local = near(Vector3(x, pos.y, z))
		if r >= 1.05 and doors.size() >= 2:
			for a in doors:
				if a.door == 1:
					z = minf(z, a.center.z - a.d - r)
		for pass_index in 4:
			var touched = false
			for a in local:
				var h = top(a, x, z)
				if not a.floor and (a.d >= 17 or (a.w >= 16 and a.center.z >= 23)):
					h = INF
				if h <= pos.y + step or a.b >= pos.y + e.h - EPS:
					continue
				var u: float = x - a.center.x
				var v: float = z - a.center.z
				var nx = u - clampf(u, -a.w, a.w)
				var nz = v - clampf(v, -a.d, a.d)
				var d = nx * nx + nz * nz
				if d >= r * r - EPS:
					continue
				if d > EPS * EPS:
					var amount = (r + EPS) / sqrt(d) - 1.0
					x += nx * amount
					z += nz * amount
				elif a.w - absf(u) < a.d - absf(v):
					x = a.center.x + signf(u if u != 0 else 1.0) * (a.w + r + EPS)
				else:
					z = a.center.z + signf(v if v != 0 else 1.0) * (a.d + r + EPS)
				touched = true
			if not touched:
				break
		var bottom = 0.0
		var ceiling = INF
		for a in local:
			var u = maxf(0, absf(x - a.center.x) - a.w)
			var v = maxf(0, absf(z - a.center.z) - a.d)
			if u * u + v * v >= r * r:
				continue
			var h = top(a, x, z)
			if h <= pos.y + step:
				bottom = maxf(bottom, h)
			elif a.b >= pos.y + e.h - EPS:
				ceiling = minf(ceiling, a.b)
		var y: float = pos.y + (e.vy - 14 * t) * t
		e.vy -= 28 * t
		if y + e.h > ceiling:
			y = ceiling - e.h
			e.vy = minf(0, e.vy)
		e.ground = e.vy <= 0 and y <= bottom + (0.18 if grounded else EPS)
		if e.ground:
			y = bottom
			e.vy = 0.0
		pos = Vector3(x, maxf(y, bottom), z)
	e.pos = pos


func cast(o: Vector3, v: Vector3, dist: float) -> Dictionary:
	if dist <= 0.0001:
		return {}
	ray_q.from = o
	ray_q.to = o + v * dist
	var a = space.intersect_ray(ray_q)
	if bottomless and v.y < 0 and o.y >= 0 and -o.y / v.y < dist and (a.is_empty() or a.position.y < 0):
		a = {"position": o - v * (o.y / v.y), "normal": Vector3.UP}
	return a


func ray(o: Vector3, v: Vector3, dist: float) -> float:
	var a = cast(o, v, dist)
	return o.distance_to(a.position) if a else dist


func material(hit: Dictionary):
	if not hit.has("collider"):
		return "stone"
	var c = hit.collider
	var owner = c.shape_find_owner(hit.shape)
	var shape = c.shape_owner_get_owner(owner)
	return "gate" if shape.get_meta("moving", false) else str(shape.get_meta("kind", "stone"))


# A sparse navigation grid is cached per body size. Line of sight takes the
# direct route. Replan only when occluded, blocked or on a different floor.
const CELL = 0.65


func cell(pos: Vector3):
	return Vector2i(roundi(pos.x / CELL), roundi(pos.z / CELL))


func grid_for(e):
	# Share paths only between hulls that fit the same gaps and overhangs.
	var hull := Vector2(e.r, e.h)
	if grids.has(hull):
		return grids[hull]
	var g = AStarGrid2D.new()
	g.region = Rect2i(-35, -137, 71, 177)
	g.cell_size = Vector2.ONE * CELL
	g.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	g.update()
	var r = e.r + 0.04
	for a in blockers:
		if a.dir or a.deck or a.floor or a.h <= STEP or a.b >= e.h:
			continue
		var start = Vector2i(ceili((a.center.x - a.w - r) / CELL), ceili((a.center.z - a.d - r) / CELL))
		var end = Vector2i(floori((a.center.x + a.w + r) / CELL), floori((a.center.z + a.d + r) / CELL))
		g.fill_solid_region(Rect2i(start, end - start + Vector2i.ONE).intersection(g.region))
	grids[hull] = g
	return g


func clear_cell(g, c):
	if g.is_in_boundsv(c) and not g.is_point_solid(c):
		return c
	for k in range(1, 7):
		for i in range(-k, k + 1):
			for n in [Vector2i(i, -k), Vector2i(i, k), Vector2i(-k, i), Vector2i(k, i)]:
				if g.is_in_boundsv(c + n) and not g.is_point_solid(c + n):
					return c + n
	return null


func guide(e, p, time):
	if time < e.plan and e.pos.distance_squared_to(e.way) > 0.26:
		return e.way
	e.plan = time + 0.28
	var g = grid_for(e)
	var start = clear_cell(g, cell(e.pos))
	var end = clear_cell(g, cell(p.pos))
	if start == null or end == null:
		return p.pos
	var path = g.get_point_path(start, end, true)
	var wp = p.pos
	if path.size() >= 2:
		var i = 1
		while (
			i < 4 and i + 1 < path.size() and (path[i + 1] - path[i]).is_equal_approx(path[1] - path[0])
		):
			i += 1
		wp = Vector3(path[i].x, e.pos.y, path[i].y)
	# Aim at the low end to get onto a ramp from below.
	for a in blockers:
		if not a.dir:
			continue
		if (
			absf(p.pos.x - a.center.x) < a.w + 1
			and p.pos.y >= a.h - 0.18
			and e.pos.y < 0.08
			and absf(e.pos.x - a.center.x) > a.w - e.r
		):
			if absf(e.pos.z - a.center.z) < 16 and absf(e.pos.x - a.center.x) < 9:
				wp = a.center - a.uphill * (a.run + 1.0)
	e.way = wp
	return wp
