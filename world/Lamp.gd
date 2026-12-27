@tool
extends Node3D
## Select this instance in Level.tscn and move it, or change its light here.
## The source is intentionally below a bulb or inside the window opening.

@export_group("Vertex light")
@export var enabled := true
## RGB values follow the game's original three-channel lamp tint.
@export_color_no_alpha var light_color := Color(1.0, 0.25, 0.071)
@export_range(0.0, 10.0, 0.01) var intensity := 3.8
@export_range(0.25, 24.0, 0.01, "suffix:m") var radius := 8.0

