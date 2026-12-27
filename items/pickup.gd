extends Node3D
## The origin is the contact point. Move it vertically to place on a shelf.
@export_enum("med", "ammo", "fuel", "nails", "drum") var kind: String = "ammo"
@export var quantity: int = 10
@export_range(0.0, 8.0, 0.01) var rotation_speed = 2.261947
@export var hover = 0.168
@export var bob_height = 0.056
@export var explosion_radius = 7.0
@export var barrel_health = 25.0
var origin
var phase


func _ready():
	origin = global_position
	phase = rotation.y


func animate(t: float):
	if kind != "drum":
		$Model.rotation.y = t * rotation_speed
		$Model.position.y = hover + bob_height * sin(t * 3.1 + phase * 4.0)
