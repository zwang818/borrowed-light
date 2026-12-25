extends Node2D
## World-space fragments stay where the tip or supporting foot touched down.
const GLOW := preload("res://addons/pixelfx_particles/textures/glow16.png")
const DUST := preload("res://addons/pixelfx_particles/textures/dot3.png")
const BANK := {
	&"drag":["07_duct_slide",-20,0.75], &"step_l":["disconnect_contact",-21,0.76],
	&"step_r":["01_connector_seat",-22,0.86], &"detect":["01_servo_warning",-12,1.47],
	&"drive":["02_gripper_extend",-15,1.3], &"charge":["03_welder_pulse",-12,1.27],
	&"swing":["disconnect_steel_release",-12,1.46], &"impact":["night_cleaner_strike",-6,1.0],
	&"short":["night_cleaner_light_recoil",-4,1.0], &"pipe":["08_duct_latch",-11,0.81]
}
var actor
var voices:Array[AudioStreamPlayer2D]=[]
var channel:=0
var pitch:=1.0
var dust:CPUParticles2D
var sparks:CPUParticles2D
var step_left:=0.0
var foot:=false
var clock:=0.0
var drag:=0.0
var eyes:=PackedVector2Array()
var tip:=Vector2.ZERO
var trail:=PackedVector2Array()
var glare:=0.0
var charging:=false
var _scrape:=0.0
var optics := ShaderMaterial.new()
var _duck := 0.0
var _tone := 1.0
var _last_keys: Array[StringName] = [&"", &"", &"", &""]

func set_calibration_mix(blend: float) -> void:
	var next_duck := -6.0 * blend
	var next_tone := lerpf(1.0, 0.86, blend)
	for index in voices.size():
		var voice := voices[index]
		voice.volume_db += next_duck - _duck
		if _last_keys[index] in [&"drag", &"step_l", &"step_r"]:
			voice.pitch_scale *= next_tone / _tone
		voice.process_mode = Node.PROCESS_MODE_ALWAYS if blend > 0 else Node.PROCESS_MODE_INHERIT
		if blend > 0 and voice.stream_paused:
			voice.stream_paused = false
	_duck = next_duck
	_tone = next_tone

func setup(host,index:int) -> void:
	actor=host
	pitch=0.94+0.036*index
	z_index=2
	optics.shader = preload("res://assets/vfx/night_cleaner/light_overload.gdshader")
	material = optics
	for i in 4:
		var voice:=AudioStreamPlayer2D.new()
		voice.max_distance=340 if i==3 else 670
		voice.attenuation=1.6
		voice.panning_strength=1.55
		add_child(voice)
		voices.append(voice)
	reset()

func _particles(size:int,shade:Color) -> CPUParticles2D:
	var emitter:=CPUParticles2D.new()
	emitter.texture=DUST
	emitter.amount=size
	emitter.lifetime=0.23
	emitter.one_shot=true
	emitter.explosiveness=1
	emitter.local_coords=false
	emitter.color=shade
	emitter.direction=Vector2.UP
	emitter.spread=74
	emitter.initial_velocity_min=16
	emitter.initial_velocity_max=68 if size>4 else 26
	emitter.gravity=Vector2(0,240 if size>4 else 28)
	emitter.scale_amount_min=0.34
	emitter.scale_amount_max=0.84
	emitter.emitting=false
	emitter.material = CanvasItemMaterial.new()
	emitter.material.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	add_child(emitter)
	return emitter

func play(key:StringName) -> void:
	if DisplayServer.get_name()=="headless" or not BANK.has(key):
		return
	var slot:=3 if key==&"drag" else channel
	if slot!=3:
		channel=(channel+1)%3
	var v:=voices[slot]
	var sample:Array=BANK[key]
	v.stream=load("res://assets/audio/mechanicals/"+sample[0]+".wav")
	_last_keys[slot] = key
	if slot != 3:
		v.max_distance = 1250 if key == &"short" else 670
		v.attenuation = 1.1 if key == &"short" else 1.6
	v.pitch_scale = pitch * float(sample[2]) * (_tone if key in [&"drag", &"step_l", &"step_r"] else 1.0)
	v.volume_db = float(sample[1]) + _duck
	v.play()

func reset() -> void:
	optics.set_shader_parameter(&"overload", 0.0)
	for v in voices:
		v.stop()
	for node in [dust,sparks]:
		if is_instance_valid(node):
			node.hide()
			node.queue_free()
	dust=null
	sparks=null
	eyes.clear()
	trail.clear()
	charging=false
	step_left=14.0*pitch
	foot=false
	clock=0.0
	drag=0.0
	_scrape=0.0
	queue_redraw()

func advance(delta:float,step:float,art,mode:StringName,exposure:float,kind:StringName) -> void:
	if DisplayServer.get_name()=="headless":
		return
	if not is_instance_valid(dust):
		dust=_particles(3,Color("a08c785c"))
		sparks=_particles(9,Color("ffb049"))
	clock+=delta
	_scrape-=delta
	step_left-=step
	var state:StringName=actor.get_encounter_state()
	var dragging:bool=state==actor.STALK and step>0.12 and mode!=&"detect"
	var distance:float=actor.global_position.distance_to(actor._target.global_position)
	var close_level:float=-9.0 if actor._target.get_meta(&"calibrating",false) else -12.0
	var volume:float=(close_level if distance<300 else -24.0) if dragging else -60.0
	voices[3].volume_db=move_toward(voices[3].volume_db,volume + _duck,delta*118.0)
	if dragging:
		drag-=step
		if drag<=0.0:
			drag=66.0 if mode==&"chase" else 52.0
			if not voices[3].playing:
				play(&"drag")
		voices[3].pitch_scale=pitch*clampf(step/delta/166.0,0.66,1.38)*_tone
	if step_left<=0.0:
		foot=not foot
		play(&"step_l" if foot else &"step_r")
		step_left+=38.0 if mode==&"patrol" else 52.0
		dust.position=art.anchor(&"foot_l" if foot else &"foot_r")
		dust.restart()
	if not actor._sprite.visible:
		eyes.clear()
		trail.clear()
		charging=false
		queue_redraw()
		return
	eyes=PackedVector2Array([art.anchor(&"eye_l"),art.anchor(&"eye_r")])
	if not art.optics_visible():
		eyes.clear()
	glare=1.0 if mode==&"detect" or state==actor.WINDUP else 0.36
	if exposure>0 and state!=actor.RETREAT:
		glare=0.48+0.46*sin(clock*53.0)
	elif mode==&"search":
		glare=0.48+0.26*sin(clock*17.0)
	var intensity := glare * smoothstep(0.0, 0.65, exposure) if state != actor.RETREAT else 0.0
	optics.set_shader_parameter(&"overload", intensity)
	tip=art.anchor(&"baton_tip")
	charging=state in [actor.WINDUP,actor.STRIKE]
	var scraping:bool=kind==&"lunge" and state==actor.WINDUP
	var shock:bool=mode==&"recoil" or (exposure>=0.65 and state!=actor.RETREAT)
	if _scrape<=0 and (dragging or scraping or shock):
		_scrape=0.085 if scraping or shock else 0.42
		sparks.position=art.anchor(&"shoulder_r") if shock else tip
		sparks.color=Color("ace5ff") if shock else Color("ffab40")
		sparks.direction=-actor._facing if scraping else Vector2.UP
		sparks.restart()
	if state==actor.STRIKE:
		trail.append(to_global(tip))
		if trail.size()>5: trail.remove_at(0)
	elif not trail.is_empty():
		trail.remove_at(0)
	queue_redraw()

func _draw() -> void:
	for eye in eyes:
		if eye==Vector2.ZERO: continue
		var r:=5.0+glare*5.0
		draw_texture_rect(GLOW,Rect2(eye-Vector2.ONE*r,Vector2.ONE*r*2),false,Color(1,0.06,0.03,0.65*glare))
		draw_rect(Rect2(eye.round()-Vector2(2,1),Vector2(4,2)),Color(0.84+glare*0.16,0.12+glare*0.28,0.1))
	if charging:
		draw_texture_rect(GLOW,Rect2(tip-Vector2(9,9),Vector2(18,18)),false,Color("89ddff"))
		draw_circle(tip,1.9,Color("cbfaff"))
	for j in range(1,trail.size()):
		var a:=to_local(trail[j-1])
		var b:=to_local(trail[j])
		draw_line(a,b,Color("37b9ff95"),4)
		draw_polyline(PackedVector2Array([a,a.lerp(b,0.4)+Vector2.UP*sin(j*4+clock*79)*3,b]),Color("d9fcff"),1.4)
