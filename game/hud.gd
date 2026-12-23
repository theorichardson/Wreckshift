extends Control

const Garage = preload("res://garage.gd")
const INK := Color("20202b")
const WHITE := Color("fff0cf")
const GOLD := Color("ffac67")
const RED := Color("f2765a")
const CYAN := Color("80d7c5")
const GREEN := Color("8eff7d")
const PAPER := Color("fff8ea")
const SUBTLE := Color("e5dfd5")
const MARGIN := 40.
var game
var speed_font := SystemFont.new()
var bold := SystemFont.new()
var regular := SystemFont.new()
var bottom_fade := GradientTexture2D.new()
var title_fade := GradientTexture2D.new()
var keycap := StyleBoxFlat.new()
var primary := StyleBoxFlat.new()

func _ready():
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	speed_font.font_names = ["Impact","Arial Black","DejaVu Sans"]
	speed_font.font_weight = 900
	speed_font.font_italic = true
	regular.font_names = ["Helvetica Neue","Arial","DejaVu Sans"]
	regular.font_weight = 500
	bold.font_names = regular.font_names
	bold.font_weight = 700
	bottom_fade.gradient = Gradient.new()
	bottom_fade.gradient.offsets = PackedFloat32Array([0.,.43,1.])
	bottom_fade.gradient.colors = PackedColorArray([Color("0c0e1400"),Color("0c0e1442"),Color("0c0e14da")])
	bottom_fade.fill_to = Vector2.DOWN
	bottom_fade.width = 2
	bottom_fade.height = 128
	title_fade.gradient = Gradient.new()
	title_fade.gradient.offsets = PackedFloat32Array([0.,.48,.84,1.])
	title_fade.gradient.colors = PackedColorArray([Color("0c0e14e6"),Color("0c0e14a8"),Color("0c0e141c"),Color("0c0e1400")])
	title_fade.fill = GradientTexture2D.FILL_RADIAL
	title_fade.fill_to = Vector2.RIGHT
	title_fade.width = 256
	title_fade.height = 128
	for box in [keycap,primary]:
		box.set_corner_radius_all(4)
	keycap.bg_color = Color("10131962")
	keycap.border_color = Color("fff8eaa0")
	keycap.set_border_width_all(1)
	primary.bg_color = PAPER

func _text(words: String, x: float, y: float, px: int, color := PAPER, strong := false, align := 0., outline := 0):
	var font := bold if strong else regular
	var width := font.get_string_size(words,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x
	var p := Vector2(round(x-width*align),round(y))
	if outline:
		draw_string_outline(font,p,words,HORIZONTAL_ALIGNMENT_LEFT,-1,px,outline,Color("14131ac0"))
	draw_string(font,p,words,HORIZONTAL_ALIGNMENT_LEFT,-1,px,color)

func _keys(x: float, y: float, actions: Array):
	for i in actions.size():
		var key: String = actions[i][0]
		var description: String = actions[i][1]
		var span := maxf(27,bold.get_string_size(key,HORIZONTAL_ALIGNMENT_LEFT,-1,14).x+15)
		draw_style_box(primary if i==0 else keycap,Rect2(x,y-14,span,27))
		_text(key,x+span*.5,y+5,14,INK if i==0 else PAPER,true,.5)
		x += span+10
		_text(description,x,y+6,17,PAPER,i==0)
		x += (bold if i==0 else regular).get_string_size(description,HORIZONTAL_ALIGNMENT_LEFT,-1,17).x+32

func _draw():
	if not game or not game.player or game.room.visible:
		return
	if game.mode==game.Mode.FIGHT:
		_tags()
		if game.racing:
			_online_score()
		if game.player2:
			_shared_instruments()
		else:
			_instruments()
	elif game.racing:
		_online_result()
	else:
		if game.player2 and game.mode==game.Mode.READY:
			_tags()
		_menu()

const Menu = preload("res://match_menu.gd")
const ROW_WIDTH := 414.
const ROW_STEP := 62.
const PICK_WIDTH := 362.
const PANEL := Color("10141ef5")

func _row_rect(index: int) -> Rect2:
	return Rect2(MARGIN,139+index*ROW_STEP,ROW_WIDTH,ROW_STEP-6)

func _chevron(p: Vector2, direction: int, color: Color):
	var dx := Vector2(direction*6,0)
	draw_polyline(PackedVector2Array([p-dx*.5+Vector2.UP*7,p+dx*.5,p-dx*.5+Vector2.DOWN*7]),color,3,true)

func _option(item: int, rect: Rect2):
	var label := ""
	var value := ""
	var note := ""
	var accent := PAPER
	match item:
		Menu.PLAY: label = "Start round"
		Menu.MODE:
			label = "Mode"
			value = "Two players" if game.player2 else "Single player"
		Menu.MAP:
			label = "Map"
			value = game.arena.title
			note = "%s   ·   %d jumps"%[["Classic","Large","Extra large"][game.map_id],game.arena.ramps.size()]
		Menu.CAR_ONE,Menu.CAR_TWO:
			var slot := item-Menu.CAR_ONE
			label = "P%d vehicle"%(slot+1) if game.player2 else "Vehicle"
			value = Garage.NAMES[game.local_cars[slot]]
			accent = GOLD if slot==0 else CYAN
		Menu.LIVES:
			label = "Lives"
			value = "Unlimited" if game.endless else "3 each"
		Menu.SEAT:
			label = "Your controller"
			value = "Player %d"%(game.controls.slot_for(game.menu.pad())+1)
		Menu.ONLINE:
			label = "Play online"
			accent = CYAN
		Menu.RESUME: label = "Resume" if game.paused_from==game.Mode.FIGHT else "Back to setup"
		Menu.SOUND:
			label = "Sound"
			value = "Off" if game.audio.muted else "On"
		Menu.SETUP: label = "New round setup"
	var focus: bool = item==game.menu.selected
	var hover := rect.has_point(get_local_mouse_position())
	var ink := INK if focus else PAPER
	var tint := INK if focus else accent
	var x := rect.position.x
	var y := rect.get_center().y
	draw_rect(rect,GOLD if focus else (Color("353b49") if hover else PANEL))
	if value.is_empty():
		_text(label,x+20,y+8,23,tint,true)
		if item==Menu.ONLINE:
			_text("2–3 players",rect.end.x-49,y+6,17,tint,false,1.)
		else:
			_chevron(Vector2(rect.end.x-34,y),1,tint)
		_chevron(Vector2(rect.end.x-24,y),1,tint)
		return
	_text(label,x+20,y+6,18,ink,true)
	_chevron(Vector2(x+180,y),-1,ink)
	_chevron(Vector2(rect.end.x-24,y),1,ink)
	_text(value,x+285,y+(7 if not note else -2),21,tint,true,.5)
	if note:
		_text(note,x+285,y+18,14,INK if focus else SUBTLE,false,.5)

func _menu():
	var ready: bool = game.mode==game.Mode.READY
	var paused: bool = game.mode==game.Mode.PAUSED
	var pad: bool = game.menu.pad()>=0
	var slot: int = maxi(0,game.controls.slot_for(game.menu.pad()))
	var accept: String = game.controls.button_label(slot,"×","A") if pad else "Enter"
	var shoulders: String = game.controls.button_label(slot,"L1 / R1","LB / RB")
	var gas: String = game.controls.button_label(slot,"R2","RT")
	if not ready:
		draw_rect(Rect2(Vector2.ZERO,size),Color("101219a0"))
	draw_texture_rect(title_fade,Rect2(0,0,990,500),false)
	var detail := "Last truck standing   /   3 lives"
	if ready:
		# Two-tone wordmark uses the same display face as the speedometer.
		var p := Vector2(MARGIN-2,81)
		draw_string(speed_font,p,"WRECK",HORIZONTAL_ALIGNMENT_LEFT,-1,68,PAPER)
		p.x += speed_font.get_string_size("WRECK",HORIZONTAL_ALIGNMENT_LEFT,-1,68).x
		draw_string(speed_font,p,"SHIFT",HORIZONTAL_ALIGNMENT_LEFT,-1,68,GOLD)
		if game.endless:
			detail = "Unlimited lives   /   Count your knockouts"
	else:
		var title := ("Controls" if game.paused_from==game.Mode.READY else "Paused") if paused else ("Last truck standing" if game.mode==game.Mode.WIN else "Wrecked")
		var seconds := int(game.elapsed)
		var kos: int = game.player.kos
		detail = "%s   ·   %02d:%02d   ·   %d %s" % [game.arena.title,seconds/60,seconds%60,kos,"knockout" if kos==1 else "knockouts"]
		if game.player2:
			detail = "%s   ·   %02d:%02d   ·   P1   %d KO   ·   P2   %d KO" % [game.arena.title,seconds/60,seconds%60,kos,game.player2.kos]
			if game.mode==game.Mode.WIN:
				title = "Player 1 wins" if game.player.lives>0 else "Player 2 wins"
			elif game.mode==game.Mode.LOSS:
				title = "Both wrecked"
		_text(title,MARGIN-2,81,54,PAPER,true)
	_text(detail,MARGIN,115,19,PAPER,false,0,3)
	var items: Array = game.menu.items()
	for i in items.size():
		_option(items[i],_row_rect(i))
	var hints := []
	if ready:
		for i in (2 if game.player2 else 1):
			_garage(i)
		if pad:
			hints = [[accept,"Select"],["↑ ↓","Navigate"],["← →","Change"],[shoulders,"Vehicle"],[gas,"Quick start"],[game.controls.button_label(slot,"Circle","B"),"Back to start"],[game.controls.button_label(slot,"Options","Menu"),"Controls"]]
		else:
			hints = [["W","Drive"],["1 / 2","Mode"],["Q / E","Map"],["C / ." if game.player2 else "C","Vehicle"],["O","Online"],["Esc","Pause"]]
			if game.player2:
				hints.append(["L","Lives"])
	elif paused:
		if game.disconnected>=0:
			_text("P%d controller disconnected"%(game.disconnected+1),MARGIN,373,22,GOLD,true,0,4)
			_text("Reconnect or resume with the keyboard.",MARGIN,404,18,PAPER,false,0,4)
		_driving_guide(slot,pad)
		hints = [[accept,"Select"],["↑ ↓","Navigate"],[game.controls.button_label(slot,"Circle","B"),"Back"]] if pad else [["Esc","Resume"],["R","New round"],["M","Sound"]]
	else:
		hints = [[accept if pad else "R","New round setup"]]
	draw_rect(Rect2(0,size.y-68,size.x,68),PANEL)
	_keys(MARGIN,size.y-34,hints)

func _driving_guide(slot: int, pad: bool):
	var p := Vector2(size.x-MARGIN-PICK_WIDTH,139)
	draw_rect(Rect2(p,Vector2(PICK_WIDTH,341)),PANEL)
	_text("DRIVING",p.x+20,p.y+33,16,GOLD,true)
	var actions := ["Accelerate","Brake / reverse","Steer","Drift","Fire","Ultimate","Flip upright","Wide view"]
	var keys := ["W","S","A / D","Shift","Space","F","R","Tab"]
	if pad:
		keys = ["RT","LT","Left stick","X","A / RB","Y","B","LB"] if game.controls.is_xbox(slot) else ["R2","L2","Left stick","Square","× / R1","Triangle","Circle","L1"]
	elif game.player2:
		keys = ["W    ·    ↑","S    ·    ↓","A D    ·    ← →","Shift    ·    Slash","Space    ·    Enter","F    ·    Comma","R    ·    Backspace"]
	for i in (7 if game.player2 else 8):
		_text(actions[i],p.x+20,p.y+72+i*35,18,PAPER)
		_text(keys[i],p.x+PICK_WIDTH-20,p.y+72+i*35,18,CYAN,true,1)

func _panel_pos(slot: int) -> Vector2:
	return Vector2(size.x-MARGIN-PICK_WIDTH,size.y-264-(183 if game.player2 and slot==0 else 0))

func _pick_rect(slot: int, car: int) -> Rect2:
	return Rect2(_panel_pos(slot)+Vector2(16+car*112,41),Vector2(106,34))

func _garage(slot: int):
	var car: int = game.trucks[slot].car
	var accent := GOLD if slot==0 else CYAN
	var p := _panel_pos(slot)
	var pad: bool = game.controls.has_pad(slot)
	var special: String = game.controls.button_label(slot,"Triangle","Y") if pad else ("F" if slot==0 else "Comma")
	var driver := "P1   /   BRAWLER" if slot==0 else "P2   /   VIPER"
	var input := "WASD" if slot==0 else "Arrows"
	if pad:
		input = "Controller %d"%(game.controls.devices[slot]+1)
	draw_rect(Rect2(p,Vector2(PICK_WIDTH,173)),PANEL)
	draw_rect(Rect2(p,Vector2(PICK_WIDTH,3)),accent)
	_text(driver if game.player2 else "GARAGE",p.x+16,p.y+29,15,accent,true)
	_text(input if game.player2 else "%d km/h"%roundi(Garage.SPEED[car]*3.6),p.x+PICK_WIDTH-16,p.y+29,16,PAPER,true,1)
	for i in Garage.NAMES.size():
		var rect := _pick_rect(slot,i)
		var hover := rect.has_point(get_local_mouse_position())
		draw_rect(rect,accent if car==i else Color("545867" if hover else "363946"))
		_text(Garage.NAMES[i],rect.get_center().x,p.y+64,17,INK if car==i else PAPER,true,.5)
	_text(Garage.STYLE[car],p.x+16,p.y+101,16,PAPER)
	if game.player2:
		_text("%d km/h"%roundi(Garage.SPEED[car]*3.6),p.x+PICK_WIDTH-16,p.y+101,15,SUBTLE,true,1)
	_text(Garage.ULT[car].to_upper(),p.x+16,p.y+131,15,accent,true)
	_text(special,p.x+PICK_WIDTH-16,p.y+131,15,accent,true,1)
	_text(Garage.TIP[car],p.x+16,p.y+154,16,SUBTLE)

func _input(event: InputEvent):
	if game.mode==game.Mode.FIGHT or game.racing or game.room.visible or not event is InputEventMouseButton:
		return
	if not event.pressed or event.button_index!=MOUSE_BUTTON_LEFT:
		return
	var items: Array = game.menu.items()
	for i in items.size():
		var rect := _row_rect(i)
		if rect.has_point(event.position):
			var item: int = items[i]
			game.menu.selected = item
			get_viewport().set_input_as_handled()
			if item in [Menu.MODE,Menu.MAP,Menu.CAR_ONE,Menu.CAR_TWO,Menu.LIVES,Menu.SEAT,Menu.SOUND]:
				game.menu.adjust(item,-1 if event.position.x<rect.position.x+224 else 1)
			else:
				game.menu.activate(item)
			return
	if game.mode==game.Mode.READY:
		for slot in (2 if game.player2 else 1):
			for i in Garage.NAMES.size():
				if _pick_rect(slot,i).has_point(event.position):
					game.choose_car(slot,i)
					get_viewport().set_input_as_handled()
					return

func _ultimate(t, slot: int, x: float, y: float):
	if t.hp<=0:
		return
	var ready: bool = t.cooldown<=0
	var key: String = game.controls.button_label(slot,"△","Y") if game.controls.has_pad(slot) else ("F" if slot==0 else "Comma")
	var status := "READY" if ready else "%ds"%ceili(t.cooldown)
	var color := CYAN if ready else SUBTLE
	var fraction: float = 1.-t.cooldown/Garage.RECHARGE
	if t.active>0:
		color = GOLD
		status = "ACTIVE"
		fraction = t.active/Garage.DURATION[t.car]
	draw_rect(Rect2(x-8,y-21,232,35),Color("10141ed9"))
	_text(key+"   "+Garage.ULT[t.car],x,y,16,color,true)
	_text(status,x+216,y,14,color,true,1)
	draw_rect(Rect2(x,y+6,216,3),Color("fff8ea4d"))
	draw_rect(Rect2(x,y+6,216*fraction,3),color)

func _lives(t, x: float, y: float, accent: Color):
	for i in t.LIVES:
		var p := Vector2(x+i*15+5,y-5)
		draw_circle(p,6,INK,true,-1,true)
		draw_circle(p,4,accent if i<t.lives else Color("58515b"),true,-1,true)
	_text("Lives",x+50,y,14,PAPER,true,0,3)

func _shared_instruments():
	draw_texture_rect(bottom_fade,Rect2(0,size.y-142,size.x,142),false)
	for i in 2:
		var t = game.trucks[i]
		var accent := GOLD if i==0 else CYAN
		var x := 32. if i==0 else size.x-248
		var y := size.y-63
		_ultimate(t,i,x,y-62)
		var color := PAPER if t.flash>0 and t.hp>0 else accent
		if game.endless:
			_text("%d KO"%t.kos,x,y-30,16,accent,true,0,4)
		else:
			_lives(t,x,y-30,accent)
		_text("P1" if i==0 else "P2",x,y,24,color,true,0,4)
		_text(t.callsign.capitalize(),x+42,y,18,PAPER,true,0,4)
		if t.hp<=0:
			if t.lives>0:
				_text("Respawning in %d"%ceili(t.respawn_time),x,y+34,17,accent,true,0,4)
			else:
				_text("Eliminated",x,y+34,17,RED,true,0,4)
			continue
		_text("%d%%"%ceili(t.hp),x+216,y,18,RED if t.hp<=30 else PAPER,true,1.,4)
		draw_rect(Rect2(x,y+9,216,5),Color("fff8ea4d"))
		draw_rect(Rect2(x,y+9,2.16*t.hp,5),color)
		if t.inverted:
			var flip := "R" if i==0 else "Backspace"
			_keys(x,y+36,[[game.controls.button_label(i,"Circle","B") if game.controls.has_pad(i) else flip,"Flip upright"]])
		else:
			_text("%d km/h"%roundi(absf(t.speed)*3.6),x,y+39,16,PAPER,true,0,3)
			if t.ammo>0:
				_text("%s  %d"%[t.weapon.capitalize(),t.ammo],x+216,y+39,16,accent,true,1.,3)
	if game.notice>0:
		_text(game.message.capitalize(),size.x*.5,size.y-22,16,PAPER,true,.5,4)
	if game.audio.muted:
		_text("Muted",32,36,14,SUBTLE,false,0,3)

func _instruments():
	var t = game.camera_driver()
	var y := size.y-28
	draw_texture_rect(bottom_fade,Rect2(0,size.y-156,size.x,156),false)
	# Keep the existing speed and map as the two visual anchors.
	var speed := "%02d"%roundi(absf(t.speed)*3.6)
	var pos := Vector2(34,y)
	draw_string_outline(speed_font,pos,speed,HORIZONTAL_ALIGNMENT_LEFT,-1,52,8,INK)
	draw_string(speed_font,pos,speed,HORIZONTAL_ALIGNMENT_LEFT,-1,52,WHITE)
	var unit_x := maxf(104,43+speed_font.get_string_size(speed,HORIZONTAL_ALIGNMENT_LEFT,-1,52).x)
	_text("KM/H",unit_x,y-1,16,GOLD,true,0,4)
	var x := unit_x+77
	_lives(t,x,y-42,GOLD)
	if t==game.player:
		_ultimate(t,0,36,y-85)
	if t.respawn_time>0:
		_text("Respawning in %d"%ceili(t.respawn_time),size.x*.5,y-14,23,PAPER,true,.5,5)
	var health_color := Color("ff886b") if t.hp<=30 else WHITE
	_text("Health",x,y-16,16,PAPER)
	_text("%d%%"%ceili(t.hp),x+146,y-16,16,health_color,true,1.)
	draw_rect(Rect2(x,y-6,146,4),Color("fff8ea4d"))
	draw_rect(Rect2(x,y-6,1.46*t.hp,4),health_color)
	if t.ammo>0 and t.hp>0:
		draw_line(Vector2(x+171,y-32),Vector2(x+171,y-1),Color("fff8ea73"))
		var rockets: bool = t.weapon==game.weapons.ROCKET
		var weapon: String = t.weapon.capitalize()
		_text(weapon,x+191,y-9,16)
		var count_x := x+201+regular.get_string_size(weapon,HORIZONTAL_ALIGNMENT_LEFT,-1,16).x
		_text(str(t.ammo),count_x,y-7,26,GOLD if rockets else CYAN,true)
	_minimap()
	var rivals: int = game.alive-int(t.lives>0)
	_text("%d %s"%[rivals,"rival" if rivals==1 else "rivals"],size.x-196,y-2,17,PAPER,true,1.)
	if game.notice>0 and t.hp>0:
		_text(game.message.left(1)+game.message.substr(1).to_lower(),size.x-196,y-29,15,Color(SUBTLE,minf(1.,game.notice*4.)),false,1.)
	if t.inverted and t.hp>0:
		_keys(size.x*.5-74,y-14,[[game.controls.button_label(0,"Circle","B") if game.controls.has_pad(0) else "R","Flip upright"]])
	if game.audio.muted:
		_text("Muted",36,y-60,14,SUBTLE,false,0,3)
	if t.flash>0 and t.hp>0:
		draw_rect(Rect2(Vector2.ZERO,size),Color(1,.32,.17,t.flash*3),false,10)

func _minimap():
	var mid := size-Vector2(100,98)
	draw_circle(mid,73,Color(.062,.059,.124,.84))
	var yaw: float = -game.camera_yaw+.43
	var run: float = game.arena.run
	var scale_factor: float = 68./(game.arena.RADIUS+run)
	if run:
		var outline := PackedVector2Array()
		for side in [1,-1]:
			for i in 25:
				var edge: Vector2 = Vector2(run,0)+Vector2.UP.rotated(i*PI/24)*game.arena.RADIUS
				outline.append(mid+edge.rotated(yaw)*side*scale_factor)
		outline.append(outline[0])
		draw_polyline(outline,WHITE,2,true)
	else:
		draw_arc(mid,72,0,TAU,64,WHITE,2,true)
	for ramp in game.arena.ramps:
		draw_circle(mid+ramp.rotated(yaw)*scale_factor,5.*scale_factor,Color("544c58"))
	for pad in game.weapons.pads:
		if pad.timer<=0:
			var dot: Vector2 = mid+pad.p.rotated(yaw)*scale_factor
			if pad.kind==game.weapons.REPAIR:
				draw_circle(dot,5,INK)
				draw_rect(Rect2(dot-Vector2(4,1),Vector2(8,2)),GREEN)
				draw_rect(Rect2(dot-Vector2(1,4),Vector2(2,8)),GREEN)
			else:
				draw_rect(Rect2(dot-Vector2.ONE*2,Vector2.ONE*4),RED if pad.kind==0 else CYAN)
	for other in game.trucks:
		if other.hp<=0:
			continue
		var p: Vector2 = mid+other.point.rotated(yaw)*scale_factor
		if other==game.camera_driver():
			var d: Vector2 = other.front().rotated(yaw)
			draw_colored_polygon(PackedVector2Array([p+d*9,p-d*6+d.orthogonal()*6,p-d*6-d.orthogonal()*6]),GOLD)
		else:
			draw_circle(p,5,INK)
			draw_circle(p,4,other.tint)

func _target(t):
	return game.weapons.aim(t) if t and t.ammo>0 and t.hp>0 and not t.tumble and not t.inverted else null

func _tags():
	var target = _target(game.camera_driver())
	var target2 = _target(game.player2)
	for t in game.trucks:
		var driver: bool = game.player2!=null and game.is_human(t)
		var guest: bool = game.racing and game.is_human(t) and t!=game.camera_driver()
		var locked: bool = t==target or t==target2
		if t.hp<=0 or (not driver and (t==game.camera_driver() or (t.hp>=100 and not locked and not guest))):
			continue
		var point: Vector3 = Vector3(t.point.x,t.hull.high+.42,t.point.y)
		if game.camera.is_position_behind(point):
			continue
		var p: Vector2 = (game.camera.unproject_position(point)*size/Vector2(game.viewport.size)).round()
		if game.player2:
			_shared_tag(t,p,t==target,t==target2)
			continue
		var margin := 49. if t==target else 26.
		if p.x<margin or p.x>size.x-margin or p.y<6 or p.y>size.y-84:
			continue
		if p.distance_to(size-Vector2(100,98))<73+margin:
			continue
		# A small damage line stays with each wounded rival. Only the
		# current aim-assist target gets a label and targeting brackets.
		if t==target:
			p.y = maxf(29,p.y)
		var span := 64. if t==target else 44.
		draw_rect(Rect2(p.x-span*.5-1,p.y-4,span+2,5),Color("11131bda"))
		draw_rect(Rect2(p.x-span*.5,p.y-3,span*t.hp*.01,3),PAPER if t.flash>0 else t.tint)
		if t==target or guest:
			_text(t.callsign.capitalize(),p.x,maxf(17.,p.y-12),15,t.tint if guest else PAPER,true,.5,4)
		if t==target:
			for side in [-1,1]:
				var tip := p+Vector2(side*41,-9)
				var dx := Vector2(side*5,0)
				draw_polyline(PackedVector2Array([tip+dx+Vector2.UP*5,tip,tip+dx+Vector2.DOWN*5]),GOLD,2.,true)

func _shared_tag(t, p: Vector2, aimed1: bool, aimed2: bool):
	p.y = maxf(30,p.y-2.1*size.y/game.camera.size)
	if game.is_human(t):
		var accent := GOLD if t==game.player else CYAN
		draw_rect(Rect2(p.x-17,p.y-24,34,21),INK)
		_text("P1" if t==game.player else "P2",p.x,p.y-8,15,accent,true,.5)
		draw_colored_polygon(PackedVector2Array([p+Vector2(-6,-3),p+Vector2(6,-3),p+Vector2(0,3)]),accent)
		# A chevron on the cab shows forward even while backing up or sliding.
		if not t.tumble:
			var d: Vector2 = t.front()
			d.y *= game.camera.basis.z.y
			d = d.normalized()
			var roof: Vector3 = t.body.to_global(Vector3(0,t.shell[1].end.y,0))
			var mid: Vector2 = game.camera.unproject_position(roof)*size/Vector2(game.viewport.size)
			var wing := d.orthogonal()*6
			var arrow := PackedVector2Array([mid-d*3-wing,mid+d*4,mid-d*3+wing])
			draw_polyline(arrow,INK,6.,true)
			draw_polyline(arrow,accent,3.,true)
		p.y -= 13
	else:
		draw_rect(Rect2(p.x-19,p.y-4,38,5),INK)
		draw_rect(Rect2(p.x-18,p.y-3,36*t.hp*.01,3),PAPER if t.flash>0 else t.tint)
		p.y -= 2
	if aimed1 or aimed2:
		for side in [-1,1]:
			var tip := p+Vector2(side*26,0)
			var dx := Vector2(side*6,0)
			var tint := GOLD if aimed1 and (side<0 or not aimed2) else CYAN
			draw_polyline(PackedVector2Array([tip+dx+Vector2.UP*6,tip,tip+dx+Vector2.DOWN*6]),tint,3.,true)

func _online_score():
	var drivers := 0
	for i in game.online.MAX_DRIVERS:
		drivers += int(game.online.has_driver(i))
	draw_rect(Rect2(20,15,316,drivers*26+10),Color("10141dd9"))
	var y := 37.
	for t in game.trucks:
		if not game.is_human(t):
			continue
		var nameplate: String = t.callsign.capitalize()+("  ·  You" if t==game.player else "")
		_text(nameplate,32,y,16,t.tint,true,0,4)
		_text("%d KO"%t.kos,215,y,15,PAPER,true,1,4)
		_lives(t,232,y,t.tint)
		y += 26
	if game.player.lives<=0:
		_text("Eliminated   ·   Watching "+game.camera_driver().callsign.capitalize(),size.x*.5,37,18,PAPER,true,.5,4)
	var status := "Hosting" if game.online.hosting else ("%d ms"%game.online.latency_ms if game.online.latency_ms>=0 else "Joining…")
	draw_rect(Rect2(size.x-228,15,208,36),Color("10141dd9"))
	var key: String = game.controls.button_label(0,"Options","Menu") if game.controls.has_pad(0) else "Esc"
	_text(status+"    ·    "+key,size.x-32,37,16,PAPER,true,1,4)

func _online_result():
	draw_rect(Rect2(Vector2.ZERO,size),Color("101219aa"))
	var title := "All drivers eliminated"
	for t in game.trucks:
		if game.is_human(t) and t.lives>0:
			title = t.callsign.capitalize()+" wins"
	_text(title,MARGIN,90,52,PAPER,true)
	_text(game.arena.title+"    ·    Online",MARGIN,127,20,CYAN,true)
	var y := 185.
	for t in game.trucks:
		var role := "You" if t==game.player else ("Driver" if game.is_human(t) else "Bot")
		_text(t.callsign.capitalize(),MARGIN,y,21,t.tint,true)
		_text(role,196,y,17,SUBTLE)
		_text("%d KO"%t.kos,356,y,18,PAPER,true,1)
		y += 36
	var pad: bool = game.controls.has_pad(0)
	var key: String = game.controls.button_label(0,"Options","Menu") if pad else "Esc"
	if game.online.hosting:
		_keys(MARGIN,y+35,[[game.controls.button_label(0,"×","A") if pad else "R","Return everyone to lobby"],[key,"Menu"]])
	else:
		_text("Waiting for the host    ·    "+key+" for menu",MARGIN,y+35,18,PAPER)
