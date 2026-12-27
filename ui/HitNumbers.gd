extends RefCounted
## Pixel-sized impact labels. The weapon's sweep controls the initial
## horizontal motion. Coalesce hits on one enemy into a single readable total.

const PAGE := preload("res://ui/art/Damage.png")
const LIMIT := 32
var _labels:Array[Dictionary] = []
var _occupied:Array[Rect2] = []
var _serial := 0

func clear() -> void:
	_labels.clear()
	_serial = 0

func add(at:Vector2, amount:float, crit:bool, direction:float, token:int, weapon:int, kind:String) -> void:
	var burn := kind == "fire" or (kind.is_empty() and weapon == 2)
	var burst := kind == "nail" or (kind.is_empty() and weapon == 4)
	var pellets := kind == "pellets" or (kind.is_empty() and weapon == 1)
	if burn or burst or pellets:
		var window := .31 if burn else (.195 if burst else .0001)
		for j in range(_labels.size() - 1,-1,-1):
			var old := _labels[j]
			if old.age > window:
				break
			if old.token != token or old.weapon != weapon or old.kind != kind or (burst and old.crit != crit):
				continue
			old.amount += amount
			if crit and not old.crit:
				old.crit = true
				old.at = at
			return
	if _labels.size() == LIMIT:
		_labels.pop_front()
	_serial += 1
	var sign_x := signf(direction) if direction != 0.0 else (1.0 if _serial % 2 else -1.0)
	_labels.push_back({
		"at":at, "amount":amount, "age":0.0, "crit":crit, "side":direction,
		"dir":sign_x, "token":token, "weapon":weapon, "kind":kind,
		"heavy":kind == "slam", "burn":burn
	})

func step(dt:float) -> void:
	for j in range(_labels.size() - 1,-1,-1):
		var a := _labels[j]
		a.age += dt
		if a.age >= _lifetime(a):
			_labels.remove_at(j)

func _lifetime(a:Dictionary) -> float:
	return .81 if a.crit else (.51 if a.burn else (.73 if a.heavy else .66))

func paint(ui:Control) -> void:
	_occupied.clear()
	var center := ui.size * .5
	for j in range(_labels.size() - 1,-1,-1):
		var a := _labels[j]
		var amount := roundi(a.amount)
		if amount <= 0:
			continue
		var age:float = a.age
		var tail := _lifetime(a) - age
		var accent:bool = a.crit or a.heavy
		var k := 1 if tail < .077 else (4 if accent and age < .068 else (3 if accent and tail > .154 else 2))
		var ink := 3 if age < .063 else (1 if a.crit else (2 if a.burn or a.heavy else 0))
		var label := str(amount) + ("!" if a.crit else "")
		var pitch := 6 * k + 1
		var w := label.length() * pitch - k - (2 * k if a.crit else 0)
		var h := 7 * k
		var drift := 165.0 if a.side else (44.0 if a.heavy else (27.0 if a.burn else 62.0))
		var arc := 216.0 if a.crit else (208.0 if a.heavy else (113.0 if a.burn else 171.0))
		var rise := arc * age - (169.0 if a.burn else 246.0) * age * age
		var x := roundi(a.at.x + a.dir * ((22 if a.side else 14) + drift * age * (1.0 - .39 * age)))
		var y := roundi(a.at.y - 21.0 - rise)
		if absf(x - center.x) < w * .5 + 13.0 and absf(y - center.y) < h * .5 + 12.0:
			y = roundi(center.y - h * .5 - 14)
		for rect in _occupied:
			var gap := (h + rect.size.y) * .5 + 7.0
			if absf(rect.position.x - x) < (w + rect.size.x) * .5 + 6.0 and absf(rect.position.y - y) < gap:
				y = roundi(rect.position.y - gap)
		if y < 16 or y > ui.size.y - 26 or x < 0 or x > ui.size.x:
			continue
		_occupied.push_back(Rect2(x,y,w,h))
		var tint := Color(1,1,1,.33 if tail < .04 else (.67 if tail < .077 else 1.0))
		var left := x - roundi(w * .5) - 4
		var top := y - roundi(h * .5) - 4
		for i in label.length():
			var bang := label[i] == "!"
			var column := 10 if bang else label.unicode_at(i) - 48
			var off := roundi((1.0 - age / .16) * (3 if i == 1 else -2)) if a.crit and age < .16 else 0
			var dest := Rect2(left + pitch * i - (2 * k if bang else 0),top + off,32,40)
			var source := Rect2(column * 32,(ink * 4 + k - 1) * 40,32,40)
			ui.draw_texture_rect_region(PAGE,dest,source,tint)

