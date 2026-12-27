extends CanvasLayer
var level: SubViewport
var arms: SubViewport
var overlay: SubViewport
var camera: Camera3D
var aspect = 1.777778
var hud
var hands
var finish
var atmosphere
var frame: TextureRect
var front: TextureRect
var active = null
var ui_size: Vector2i


func target(title, transparent):
	var v = SubViewport.new()
	v.name = title
	v.transparent_bg = transparent
	v.own_world_3d = transparent
	v.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	v.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	v.msaa_3d = Viewport.MSAA_DISABLED
	v.gui_disable_input = true
	add_child(v)
	return v


func surface(view):
	var obj = TextureRect.new()
	obj.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	obj.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	obj.mouse_filter = Control.MOUSE_FILTER_IGNORE
	obj.texture = view.get_texture()
	add_child(obj)
	return obj


func setup(parent, cfg):
	get_viewport().disable_3d = true
	atmosphere = parent.get_node("Atmosphere").environment
	level = target("WorldPass", false)
	level.world_3d = parent.get_world_3d()
	camera = Camera3D.new()
	camera.near = 0.135
	camera.far = 156.0
	level.add_child(camera)
	camera.current = true
	arms = target("WeaponPass", true)
	hands = load("res://weapons/Arsenal.tscn").instantiate()
	arms.add_child(hands)
	overlay = target("HudPass", true)
	overlay.disable_3d = true
	hud = load("res://ui/HUD.tscn").instantiate()
	overlay.add_child(hud)
	hud.set_process_input(false)
	frame = surface(level)
	finish = ShaderMaterial.new()
	finish.shader = preload("res://render/finish.gdshader")
	finish.set_shader_parameter("arms", arms.get_texture())
	frame.material = finish
	front = surface(overlay)
	var blend = CanvasItemMaterial.new()
	blend.blend_mode = CanvasItemMaterial.BLEND_MODE_PREMULT_ALPHA
	front.material = blend
	resize(cfg)


func resize(cfg):
	var dim = get_viewport().get_visible_rect().size
	if dim.y < 2:
		return
	aspect = dim.x / dim.y
	var h = cfg.res if cfg.res > 0 else roundi(dim.y)
	var size = Vector2i(roundi(h * aspect), h)
	level.size = size
	arms.size = size
	camera.fov = cfg.fov
	ui_size = Vector2i(roundi(360 * aspect), 360)
	overlay.size = ui_size

	frame.size = dim
	front.size = dim


func show_arms(on):
	if active == on:
		return
	active = on
	arms.render_target_update_mode = SubViewport.UPDATE_ALWAYS if on else SubViewport.UPDATE_DISABLED
	finish.set_shader_parameter("armed", on)


func grade(t):
	var z = camera.position.z
	var darkness = clampf(minf((-z - 9) / 5.0, (z + 48) / 5.0), 0, 1)
	atmosphere.fog_light_color = Color("42353b").lerp(Color("181516"), darkness)
	atmosphere.fog_density = 0.011 + darkness * 0.008
	atmosphere.sky.sky_material.set_shader_parameter("time_of_night", t)


func menu_input(event):
	if event is InputEventMouse:
		var factor = Vector2(ui_size) / front.size
		event = event.duplicate()
		event.position *= factor
		event.global_position = event.position
	hud.handle_input(event)


func damage(point, amount, crit, direction, token, kind):
	if camera.is_position_behind(point):
		return
	var pt = camera.unproject_position(point) * Vector2(ui_size) / Vector2(level.size)
	hud.damage(pt, amount, crit, direction, token, kind)

