extends Node

# Looping motor and randomized one-shot layers, synthesized at launch.
const RATE := 22050
var engines := [AudioStreamPlayer.new(),AudioStreamPlayer.new()]
var clips := {}
var muted := false:
	set(value):
		muted = value
		if muted:
			for voice in get_children():
				if voice not in engines:
					voice.stop()
					voice.queue_free()
var gains := [0.,0.]
var duck := 0.0
var variation := RandomNumberGenerator.new()

func _ready():
	var rng := RandomNumberGenerator.new()
	rng.seed = 231
	for key in ["engine","metal","wall","thump","crush","scrape","land","clatter","rocket","burst","pickup","boom"]:
		var wav := AudioStreamWAV.new()
		wav.format = AudioStreamWAV.FORMAT_16_BITS
		wav.mix_rate = RATE
		var data := PackedByteArray()
		var count := RATE*2 if key=="engine" else RATE
		if key=="scrape":
			count = int(RATE*.23)
		data.resize(count*2)
		var low := 0.0
		var mid := 0.0
		for i in count:
			var t := float(i)/RATE
			var noise := rng.randf_range(-1,1)
			low = lerpf(low,noise,.046)
			mid = lerpf(mid,noise,.31)
			var sample := 0.0
			match key:
				"engine":
					var crank := TAU*14*t+.055*sin(TAU*2.5*t)
					var pulse := 4*crank+.19*sin(crank*.5)+.12*sin(crank*1.5)
					sample = .48*sin(pulse)+.21*sin(2*pulse+.45)+.16*sin(crank*1.5)
					sample += (mid-low)*.37*smoothstep(0,.025,minf(t,2.-t))
				"thump":
					# Fast downward pitch sweep from the hit into the chassis.
					var phase := TAU*(46*t+2.1*(1-exp(-41*t)))
					sample = (.69*sin(phase)+.26*sin(phase*2.02)+low*1.6)*exp(-10*t)
				"metal":
					sample = (.42*sin(TAU*181*t)+.31*sin(TAU*417*t)+.2*sin(TAU*957*t))*exp(-14*t)
					sample += (mid+noise*.42)*exp(-58*t)
				"wall":
					sample = (.52*sin(TAU*98*t)+.32*sin(TAU*263*t)+mid)*exp(-12*t)
					sample += (.17*sin(TAU*612*t)+.11*sin(TAU*1131*t))*exp(-6*t)
				"crush":
					# Irregular bursts of tearing sheet metal and breaking trim.
					var folds := pow(.5+.5*sin(171*t+2*sin(78*t)),3)
					sample = (mid*1.31+noise*.47+low*1.15)*(.33+folds)*exp(-6*t)
					sample += .19*sin(TAU*(379-270*t)*t)*folds*exp(-7*t)
				"scrape":
					var grit := .63+.2*sin(89*t)+.13*sin(344*t)
					sample = (mid+noise*.18+.17*sin(TAU*1240*t+sin(78*t)*4))*grit
					sample *= smoothstep(0,.047,t)*(1.-smoothstep(.11,.23,t))
				"land":
					sample = (low*1.9+mid*.55+.41*sin(TAU*83*t))*exp(-16*t)
					if t>.046:
						var rebound := t-.046
						sample += (mid*.51+.31*sin(TAU*127*rebound))*exp(-22*rebound)
				"clatter":
					for start in [.024,.113,.247,.36]:
						var d: float = t-start
						if d>=0:
							sample += (mid+.28*sin(TAU*d*(513+start*900))+.19*sin(TAU*d*1571))*exp(-32*d-3*t)
				"rocket":
					sample = (.74*mid+.5*sin(TAU*t*(192-133*t)))*exp(-6*t)
				"burst":
					sample = (1.36*mid+.62*sin(TAU*t*(168-401*t)))*exp(-36*t)
				"pickup":
					sample = .46*sin(TAU*t*660)*exp(-16*t)
					if t>.076:
						sample += .53*sin(TAU*(t-.076)*990)*exp(-13*(t-.076))
				"boom":
					sample = (.43*sin(TAU*t*(67-34*t))+2.9*low+.63*mid)*exp(-4.1*t)
			data.encode_s16(i*2,int(clampf(sample,-1,1)*32760))
		wav.data = data
		clips[key] = wav
		if key=="engine":
			wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
			wav.loop_end = count
	for engine in engines:
		engine.stream = clips.engine
		add_child(engine)
		engine.volume_linear = 0
		if DisplayServer.get_name()!="headless":
			engine.play()

func hit(surface: String, strength: float, proximity: float):
	if muted or proximity<=0:
		return
	var weight := smoothstep(1,21,strength)
	var volume := proximity*(.16+.89*sqrt(weight))
	duck = maxf(duck,weight*proximity)
	effect(surface,volume,.99-.16*weight)
	effect("thump",volume*(.44+.54*weight),1.17-.32*weight)
	if strength>5 and surface!="land":
		effect("crush",volume*smoothstep(5,16,strength))
	if strength>10:
		effect("clatter",volume*(.27 if surface=="land" else .57))

func effect(key: String, volume := 1.0, pitch := 1.):
	if muted or volume<.01 or DisplayServer.get_name()=="headless":
		return
	var sound := AudioStreamPlayer.new()
	add_child(sound)
	sound.stream = clips[key]
	sound.volume_linear = .41*volume
	sound.pitch_scale = pitch*variation.randf_range(.91,1.09)
	sound.finished.connect(sound.queue_free)
	sound.play()

func mix(dt: float, player, active: bool, player2 = null):
	duck *= exp(-dt*6)
	_motor(0,dt,player,active,.68 if player2 else 1.)
	if player2:
		_motor(1,dt,player2,active,.68)

func _motor(index: int, dt: float, truck, active: bool, volume: float):
	var engine: AudioStreamPlayer = engines[index]
	var revs := minf(1,absf(truck.wheel_speed)/truck.top_speed)
	var running: bool = active and truck.hp>0 and not muted
	gains[index] = move_toward(gains[index],(.064+.045*revs) if running else 0.,dt)
	engine.volume_linear = gains[index]*volume*(1.-.68*duck)
	var pitch := .79+index*.12+1.31*revs+(.47 if truck.powered else 0.)
	engine.pitch_scale = lerpf(engine.pitch_scale,pitch,1-exp(-dt*6))

func _exit_tree():
	for voice in get_children():
		voice.stop()
