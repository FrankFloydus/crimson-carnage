extends Node3D
## Travel matches the original door. The collider rises with the visible leaf.
var open := false
@onready var leaf: Node3D = $Slide
@onready var shape: CollisionShape3D = $Slide/Collision/Shape

func _ready() -> void:
    set_physics_process(open)

func open_gate() -> void:
    open = true
    set_physics_process(true)

func close_gate() -> void:
    open = false
    leaf.position.y = 0.0
    shape.set_deferred("disabled", false)
    set_physics_process(false)

func _physics_process(dt: float) -> void:
    leaf.position.y = minf(4.25, leaf.position.y + dt * 3.5)
    if leaf.position.y >= 4.25:
        shape.set_deferred("disabled", true)
        set_physics_process(false)
