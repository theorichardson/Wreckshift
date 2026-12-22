extends Control

const INK := Color("20202b")
const WHITE := Color("fff0cf")
const GOLD := Color("ffac67")
const RED := Color("f2765a")
const CYAN := Color("80d7c5")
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

func _menu():
	var ready: bool = game.mode==game.Mode.READY
	var paused: bool = game.mode==game.Mode.PAUSED
	var pads: bool = game.controls.has_pad(0) or game.controls.has_pad(1)
	if not ready:
		draw_rect(Rect2(Vector2.ZERO,size),Color("10121985"))
	draw_texture_rect(title_fade,Rect2(0,0,900,420),false)
	draw_texture_rect(bottom_fade,Rect2(0,size.y-180,size.x,180),false)
	var title := "Wreckshift"
	var detail := "Solo   ·   3 lives   ·   Last truck standing"
	var actions := [["W","Start driving"],["A D","Steer"],["S","Brake / reverse"],["Space","Fire"],["Tab","Wide view"],["Esc","Pause"]]
	if pads:
		actions = [["R2","Drive"],["Left stick","Steer"],["L2","Brake / reverse"],["× / R1","Fire"],["L1","Wide view"],["Options","Pause"]]
	if game.player2:
		detail = "2 players   ·   Unlimited lives" if game.endless else "2 players   ·   3 lives each"
	if not ready:
		title = "Paused" if paused else ("Last truck standing" if game.mode==game.Mode.WIN else "Wrecked")
		var seconds := int(game.elapsed)
		var kos: int = game.player.kos
		detail = "%s   ·   %02d:%02d   ·   %d %s" % [game.arena.title,seconds/60,seconds%60,kos,"knockout" if kos==1 else "knockouts"]
		if game.player2:
			detail = "%s   ·   %02d:%02d   ·   P1   %d KO   ·   P2   %d KO" % [game.arena.title,seconds/60,seconds%60,kos,game.player2.kos]
			if game.mode==game.Mode.WIN:
				title = "Player 1 wins" if game.player.lives>0 else "Player 2 wins"
			elif game.mode==game.Mode.LOSS:
				title = "Both wrecked"
		if paused:
			actions = [["Options / Esc" if pads else "Esc","Resume"],["Square" if pads else "R","Restart"],["D-pad ↑" if pads else "M","Unmute" if game.audio.muted else "Mute"]]
		else:
			actions = [["Square / R" if pads else "R","Rematch"]]
	_text(title,MARGIN-2,85,46 if ready and game.player2 else 58,PAPER,true)
	_text(detail,MARGIN,120,19,SUBTLE)
	var switch := ["1","Single player"] if game.player2 else ["2","Two players"]
	if pads:
		switch[0] = "Triangle / "+switch[0]
	if paused:
		switch[1] += "  ·  New round"
	if ready:
		var x := MARGIN
		var label := "D-pad ↑ / ↓" if pads else "Q / E"
		var width := 314.
		draw_rect(Rect2(x,145,width,55),Color("11141de8"))
		draw_rect(Rect2(x,145,4,55),CYAN if game.large_map else GOLD)
		_text(game.arena.title,x+17,170,21,PAPER,true)
		_text("Large   ·   6 jumps" if game.large_map else "Classic   ·   4 jumps",x+17,190,14,SUBTLE)
		var cap := bold.get_string_size(label,HORIZONTAL_ALIGNMENT_LEFT,-1,14).x+16
		draw_style_box(keycap,Rect2(x+width-cap-14,159,cap,27))
		_text(label,x+width-14-cap*.5,178,14,PAPER,true,.5)
		_keys(MARGIN,229,[switch,["O","Online"]])
		if game.player2:
			_keys(MARGIN,269,[["Square / L" if pads else "L","Use 3 lives" if game.endless else "Unlimited lives"]])
	else:
		_keys(MARGIN,161,[switch])
	if paused and game.disconnected>=0:
		_text("P%d controller disconnected"%(game.disconnected+1),MARGIN,218,22,GOLD,true,0,4)
		_text("Reconnect or resume with the keyboard.",MARGIN,246,18,PAPER,false,0,4)
	if ready and game.player2:
		if pads:
			_keys(size.x*.5-113,size.y-43,[["D-pad ← / →","Choose P1 or P2"]])
		for i in 2:
			var pad: bool = game.controls.has_pad(i)
			var x := MARGIN if i==0 else size.x-MARGIN-(361 if pad else 263)
			var driver := "P1   Brawler" if i==0 else "P2   Viper"
			var keys := [["WASD","Drive"],["Space","Fire"]] if i==0 else [["Arrows","Drive"],["Enter","Fire"]]
			if pad:
				driver += "   ·   Pad %d"%(game.controls.devices[i]+1)
				keys = [["R2 / L2","Drive"],["Stick","Steer"],["× / R1","Fire"]]
			_text(driver,x,size.y-79,21,GOLD if i==0 else CYAN,true,0,4)
			_keys(x,size.y-43,keys)
	else:
		_keys(MARGIN,size.y-46,actions)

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
			_keys(x,y+36,[["Circle" if game.controls.has_pad(i) else flip,"Flip upright"]])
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
		_keys(size.x*.5-74,y-14,[["Circle" if game.controls.has_pad(0) else "R","Flip upright"]])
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
			var roof: Vector3 = t.body.to_global(Vector3(0,5.65,0))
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
	var status := "Hosting" if game.online.hosting else "%d ms"%game.online.server.get_statistic(ENetPacketPeer.PEER_ROUND_TRIP_TIME)
	draw_rect(Rect2(size.x-228,15,208,36),Color("10141dd9"))
	_text(status+"    ·    Esc   Menu",size.x-32,37,16,PAPER,true,1,4)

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
	if game.online.hosting:
		_keys(MARGIN,y+35,[["R","Return everyone to lobby"],["Esc","Menu"]])
	else:
		_text("Waiting for the host    ·    Esc for menu",MARGIN,y+35,18,PAPER)
