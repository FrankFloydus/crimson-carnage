extends Resource
## Levels share this profile by default. Make Unique for a level-specific variant.
@export_group("Vitality")
@export var butcher_and_hare := 58
@export var watcher_and_wraith := 72
@export var boar := 198
@export var bishop := 1060
@export_group("Pistol")
@export var pistol_body := 14.0
@export var pistol_head := 30.0
@export var pistol_interval := 0.212
@export_group("Shotgun")
@export var pellet_damage := 16.0
@export var spread := 0.103
@export var full_distance := 4.0
@export var falloff_end := 8.5
@export var minimum_damage := 3.0
@export_group("Flamethrower")
@export var flame_interval := 0.065
@export var reach := 8.5
@export var fire_damage := 4.0
@export var burn_time := 1.8
@export var burn_dps := 23.0
@export var speed_multiplier := 0.59
@export_group("Mace")
@export var sweep := 46.0
@export var cleave := 30.0
@export var slam := 85.0
@export var shock := 54.0
@export_group("Boot")
@export var kick := 10.0
@export var push := 18.0
@export var opening := 0.8
@export var wall_window := 0.7
@export_group("Nailgun")
@export var nail_interval := 0.085
@export var nail_speed := 78.0
@export var pin_enabled := true
@export var head_line := 0.82
@export var nail_body := 8.0
@export var nail_head := 11.0
@export var multiplier := 2.5
@export var recovery := 0.217


func hp(kind):
	return maxi(1, [butcher_and_hare, watcher_and_wraith, boar, bishop][kind])


func pellet(d):
	return roundf(
		lerpf(
			pellet_damage,
			minimum_damage,
			clampf((d - full_distance) / maxf(0.01, falloff_end - full_distance), 0, 1)
		)
	)
