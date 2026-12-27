@tool
extends Control
## Rows in the 5 × 7 font page. Each glyph already contains its shadow,
## bevel and palette, so a word never needs a draw call per lit pixel.

const LETTERS := preload("res://ui/art/Letters.png")
const GLYPHS := "ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789+/:-.?!<>%'|*∞"

enum Ink {
	FLAME_2, FLAME_3, FLAME_4, BLOOD_3, BLOOD_4,
	CHALK_2, ASH, ASH_3, IVORY, IVORY_BOLD,
	GOLD, DULL, DULL_BOLD, DULL_2, WORN,
	WORN_2, BRASS, RIM, CREAM
}
const UNIT := [2,3,4,3,4, 2,1,3,1,1, 1,1,1,2,1, 2,1,1,1]
const ADVANCE := [13,19,25,19,25, 13,7,19,6,7, 7,6,7,13,6, 12,7,6,7]
const LEFT := 0
const CENTER := 1
const RIGHT := 2

func text_width(label:String, ink:int) -> int:
	return label.length() * ADVANCE[ink] - UNIT[ink]

func label_at(label:String, x:int, y:int, ink:int, align:int=LEFT) -> void:
	var step:int = ADVANCE[ink]
	var off:int = label.length() * step - UNIT[ink]
	if align == CENTER:
		x -= off >> 1
	elif align == RIGHT:
		x -= off
	var cell := Vector2(5 * UNIT[ink] + 2, 8 * UNIT[ink])
	for i in label.length():
		var idx := GLYPHS.find(label[i])
		if idx >= 0:
			draw_texture_rect_region(LETTERS, Rect2(Vector2(x,y),cell), Rect2(Vector2(idx * 24,ink * 32),cell))
		x += step

func block(x:int, y:int, w:int, h:int, color:Color) -> void:
	draw_rect(Rect2(x,y,w,h),color)

