extends RefCounted

# Keep the same tread scale on the longer straights.
const SIZE := 1440
const SCALE := SIZE/72.
const ANGLES := 48
const BRUSH := 40
const STEP := .61
var map: Image
var texture: ImageTexture
var stamps := []
var dirty := false

func _init(run := 0.):
	map = Image.create_empty(SIZE+roundi(2*run*SCALE),SIZE,false,Image.FORMAT_R8)
	texture = ImageTexture.create_from_image(map)
	# Pre-rotate a pair of chevron lugs with a continuous compressed bed.
	for i in ANGLES:
		var stamp := Image.create_empty(BRUSH,BRUSH,false,Image.FORMAT_R8)
		var mask := Image.create_empty(BRUSH,BRUSH,false,Image.FORMAT_LA8)
		for y in BRUSH:
			for x in BRUSH:
				var d := Vector2(x-19.5,y-19.5).rotated(-TAU*i/ANGLES)/(SCALE*1.49)
				var side := absf(d.x)
				var along := absf(d.y+.21-side*.49)
				if side>.55 or along>.295:
					continue
				var pressure := .47
				if side>.49:
					pressure = .29
				elif along<.112:
					pressure = 1.
				elif along<.162:
					pressure = .69
				stamp.set_pixel(x,y,Color(pressure,0,0))
				mask.set_pixel(x,y,Color.WHITE)
		stamps.append([stamp,mask])

func mark(previous: Vector2, pos: Vector2, heading: float) -> Vector2:
	var distance := previous.distance_to(pos)
	if not previous.is_finite() or distance>2.:
		return pos
	if distance<STEP:
		return previous
	var index := wrapi(roundi(heading*ANGLES/TAU),0,ANGLES)
	var delta := previous.direction_to(pos)*STEP
	for i in int(distance/STEP):
		previous += delta
		var pixel := Vector2i((previous*SCALE).round())+(map.get_size()-Vector2i.ONE*BRUSH)/2
		map.blit_rect_mask(stamps[index][0],stamps[index][1],Rect2i(0,0,BRUSH,BRUSH),pixel)
		dirty = true
	return previous

func upload():
	if dirty:
		texture.update(map)
		dirty = false
