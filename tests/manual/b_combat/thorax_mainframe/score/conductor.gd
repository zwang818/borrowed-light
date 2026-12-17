extends "res://scenes/gameplay/thorax_music.gd"
## The exploration track, music preference and F6 pause policy come from the room.
## Gameplay has its own clock. Only the musical responses and stage lights follow this one.

signal subdivision(index: int)
signal section_started(source_time: float)
signal cleared

const CATHEDRAL := preload("res://assets/audio/thorax_cathedral.wav")
const MAINFRAME := preload("res://assets/audio/thorax_mainframe.wav")
const SAMPLE_RATE := 44100
const FRAME_BYTES := 4 # Two signed 16-bit samples per stereo frame.
const GLASS := preload("music/glass.wav")
const DRUM := preload("music/barrel.wav")
const BRASS := preload("music/brass.wav")
const CALL := preload("music/fanfare.wav")
const CLICK := preload("music/escapement.wav")
const COIL := preload("music/filament.wav")
const RISE := preload("music/intake.wav")
const BEAT := 0.750
const TICK := BEAT / 8.0
const LOOP_AT := 24.0
const LOOP_END := 36.0
const END_AT := 42.0
const ECHO := {&"servo": 1, &"lock": 1, &"arm": 1, &"warning": 1, &"shot": 2,
	&"beam": 2, &"discharge": 2, &"coil": 2, &"pulse": 2, &"fan": 2,
	&"steel": 3, &"puncture": 3, &"unlock": 3, &"power": 3, &"impact": 4, &"breach": 4,
	&"sweep": 4, &"clamp": 4, &"burst": 5, &"fracture": 5, &"cannon": 5}
# MIDI pitches over Gm/Bb/Dm/A, Dm/Bb/F/C, then two beats per chord.
const OPEN_BASS := [43, 46, 38, 45, 38, 46, 41, 48]
const OPEN_BELLS := [70, 65, 69, 64, 69, 65, 69, 67]
const BASS := [38, 46, 41, 48, 43, 46, 38, 45]
const BELLS := [69, 65, 69, 67, 67, 65, 69, 64]
const DRUM_FILL := [56, 58, 61, 63]
const TAIL_FILL := [58, 60, 61, 63]
const PILOT := preload("player_mix.gd")

var playhead := 0.0
var song: AudioStreamWAV
var outro: AudioStreamWAV
var loop_count := 0
var last_tick := -1
var _boss
var _tail := false
var _outgoing := AudioStreamPlayer.new()
var _marimba: Array[AudioStreamPlayer] = []
var _next_voice := 0
var _pending := 0
var _duck := 0.0
var _brass_pending := false
var _brass_rest := 0.0
var _handoff := false
var _cross := 0.0
var _out_level := 0.0
var _anchor := 0.0
var _offline := false


static func _fade_pcm(pcm: PackedByteArray, first: int, frames: int, fade_in: bool) -> void:
	for i in frames:
		var weight := float(i) / (frames - 1)
		if not fade_in:
			weight = 1.0 - weight
		var offset := (first + i) * FRAME_BYTES
		for channel in [offset, offset + 2]:
			pcm.encode_s16(channel, roundi(pcm.decode_s16(channel) * weight))


static func _clip(pcm: PackedByteArray) -> AudioStreamWAV:
	var result := AudioStreamWAV.new()
	result.format = AudioStreamWAV.FORMAT_16_BITS
	result.stereo = true
	result.mix_rate = SAMPLE_RATE
	result.data = pcm
	return result


func use_practice_score() -> void:
	# The rehearsal cuts are local. Keep them paired and on the same beat grid.
	var folder: String = get_script().resource_path.get_base_dir().path_join("music")
	var track_path := folder.path_join("overture.wav")
	var ending_path := folder.path_join("ending.wav")
	if not ResourceLoader.exists(track_path) or not ResourceLoader.exists(ending_path):
		return
	var track := load(track_path) as AudioStreamWAV
	var ending := load(ending_path) as AudioStreamWAV
	if track == null or ending == null:
		return
	if (track.mix_rate != SAMPLE_RATE or track.loop_mode != AudioStreamWAV.LOOP_FORWARD
			or track.loop_begin != int(LOOP_AT * SAMPLE_RATE) or track.loop_end != int(LOOP_END * SAMPLE_RATE)
			or not is_equal_approx(track.get_length(), LOOP_END)
			or ending.loop_mode != AudioStreamWAV.LOOP_DISABLED
			or not is_equal_approx(ending.get_length(), END_AT - LOOP_END)):
		return
	song = track
	outro = ending


func _build_score() -> void:
	# Both masters are already in the journey. Slice local copies once per
	# arena so changing loop points cannot affect exploration or another room.
	var second := SAMPLE_RATE * FRAME_BYTES
	var opening := CATHEDRAL.data.slice(12 * second, 36 * second)
	var combat := MAINFRAME.data
	var ending := combat.slice(12 * second, 18 * second)
	_fade_pcm(opening, 0, SAMPLE_RATE / 2, true)
	_fade_pcm(opening, 23 * SAMPLE_RATE, SAMPLE_RATE, false)
	opening.append_array(combat.slice(0, 12 * second))
	_fade_pcm(opening, 36 * SAMPLE_RATE - 794, 794, false)
	song = _clip(opening)
	song.loop_mode = AudioStreamWAV.LOOP_FORWARD
	song.loop_begin = int(LOOP_AT * SAMPLE_RATE)
	song.loop_end = int(LOOP_END * SAMPLE_RATE)
	_fade_pcm(ending, 0, 128, true)
	_fade_pcm(ending, 9 * SAMPLE_RATE / 2, 3 * SAMPLE_RATE / 2, false)
	outro = _clip(ending)


func bind_boss(room: Node) -> void:
	super.bind_boss(room)
	_boss = room.boss
	if song == null or outro == null:
		_build_score()
	battle.stream = song
	_outgoing.name = "OutgoingPhrase"
	_outgoing.bus = bus
	add_child(_outgoing)
	for i in 6:
		var note := AudioStreamPlayer.new()
		note.name = "Resonance%d" % i
		note.bus = bus
		add_child(note)
		_marimba.append(note)
	_boss.phase_changed.connect(_on_phase)
	_boss.effects.sounded.connect(answer)
	var pilot := PILOT.new()
	add_child(pilot)
	pilot.bind(room)
	_offline = DisplayServer.get_name() == "headless"
	set_physics_process(false)


func _switch(active: bool) -> void:
	# Stop calls also arrive from the F1 selector while the room is already idle.
	if active == fighting:
		return
	fighting = active
	set_physics_process(fighting)
	if fade:
		fade.kill()
	fade = create_tween()
	fade.tween_property(self, "volume_linear", 0.0 if fighting else db_to_linear(EXPLORE_DB), 0.19 if fighting else 0.65)
	if not fighting:
		battle.stop()
		_outgoing.stop()
		for note in _marimba:
			note.stop()
		_pending = 0
		_brass_pending = false
		_brass_rest = 0.0
		_handoff = false
		_boss.effects.under_voice = false
		_cross = 0.0
		_duck = 0.0
		_tail = false
		last_tick = -1
		cleared.emit()
		return
	loop_count = 0
	if _boss.phase == _boss.Phase.INTRO:
		_section(0.0)
	elif _boss.form == 3:
		_section(19.5)
	elif _boss.form == 4:
		_section(31.5)
	else:
		_section(LOOP_AT)


func _on_phase(phase: int) -> void:
	_boss.effects.under_voice = phase == _boss.Phase.TRANSITION and _boss.form >= 3
	if not fighting:
		return
	if phase == _boss.Phase.TRANSITION:
		# A six-beat pickup puts the snare break right before the inspection
		# lamps and the downbeat exactly at the end of the 4.5 s handoff.
		if _boss.form == 3:
			_section(19.5)
		elif _boss.form == 4:
			_section(31.5)
	elif phase == _boss.Phase.SHUTDOWN:
		_section(LOOP_END)


func _section(at: float) -> void:
	_outgoing.stop()
	if battle.playing:
		var old := battle
		battle = _outgoing
		_outgoing = old
		_cross = 0.15
		_out_level = _outgoing.volume_linear
	_anchor = at
	playhead = at
	_tail = at >= LOOP_END
	_handoff = at == 19.5 or at == 31.5
	_brass_pending = false
	_brass_rest = 0.0
	last_tick = roundi(at / TICK) - 1
	_pending = 0
	battle.stream = outro if _tail else song
	battle.volume_db = _base_gain() - (8.0 if _cross > 0.0 else 0.0)
	if not _offline:
		battle.play(0.0 if _tail else at)
	section_started.emit(at)


func answer(id: StringName) -> void:
	if not fighting:
		return
	# Never synchronise the collision itself. When several pellets arrive
	# together, only the strongest is allowed to sound on the following 16th.
	var intensity: int = ECHO.get(id, 0)
	_pending = maxi(_pending, intensity)
	# Make room for the contact, then let the groove return. A sustained
	# burn, a lock beep or a miss should never pump the music.
	if intensity >= 4:
		_duck = maxf(_duck, 0.31)
	elif id in [&"beam", &"pulse", &"fan", &"discharge"]:
		_duck = maxf(_duck, 0.15)
	elif id in [&"steel", &"puncture"]:
		_duck = maxf(_duck, 0.075)
	if _boss.effects.under_voice or _brass_rest > 0.0 or _tail:
		return
	# Only large changes in the fight get an orchestral reply. In particular,
	# landing several pellets or several burns must not retrigger a chord.
	if id in [&"fracture", &"cannon"] or (id == &"clamp" and _boss.form == 1) \
			or (id == &"coil" and _boss.form == 2 and _boss.phase == _boss.Phase.TRANSITION) \
			or (id == &"impact" and _boss.attack_name in [&"slam", &"bait", &"hammer"]) \
			or (id == &"fan" and _boss.form >= 3):
		_brass_pending = true


func _base_gain() -> float:
	var level := -5.6 if playhead < LOOP_AT else -8.0
	if _boss.effects.under_voice:
		level -= 5.6 * (1.0 - smoothstep(4.02, 4.50, _boss.elapsed))
	return level


func _physics_process(delta: float) -> void:
	if not fighting:
		return
	_duck = maxf(0.0, _duck - delta)
	_brass_rest = maxf(0.0, _brass_rest - delta)
	var gain := db_to_linear(_base_gain() - minf(4.2, _duck * 18.0))
	if _cross > 0.0:
		_cross = maxf(0.0, _cross - delta)
		var weight := 1.0 - _cross / 0.15
		_outgoing.volume_linear = _out_level * cos(weight * PI * 0.5)
		gain *= lerpf(0.40, 1.0, sin(PI * 0.5 * weight))
		if _cross == 0.0:
			_outgoing.stop()
	battle.volume_linear = gain
	var sample := playhead + delta
	if not _offline and battle.playing:
		# Sample the audio mix cursor, not a frame counter. Reject a stale
		# pre-seek position and the small backwards jumps between driver mixes.
		var cursor := battle.get_playback_position()
		if _tail:
			cursor += LOOP_END
		if cursor >= _anchor - 0.04 or (not _tail and playhead > LOOP_END - 1.0 and cursor >= LOOP_AT - 0.04):
			sample = cursor + minf(delta, AudioServer.get_time_since_last_mix())
	if not _tail and playhead > LOOP_END - 1.0 and (sample < LOOP_AT + 1.0 or (_offline and sample >= LOOP_END)):
		if sample >= LOOP_END:
			sample -= LOOP_END - LOOP_AT
		_anchor = LOOP_AT
		playhead = LOOP_AT
		last_tick = roundi(LOOP_AT / TICK) - 1
		loop_count += 1
	# A seek into the new phrase can still return zero on its first buffer.
	playhead = clampf(sample, playhead, (END_AT if _tail else LOOP_END) - 0.0001)
	var tick := floori((playhead + 0.00001) / TICK)
	if tick <= last_tick:
		return
	last_tick = tick
	_play_tick(tick)
	subdivision.emit(tick)


func _note(clip: AudioStream, db: float, semitones := 0) -> void:
	if _offline:
		return
	var voice := _marimba[_next_voice]
	_next_voice = (_next_voice + 1) % _marimba.size()
	voice.stop()
	voice.volume_db = db - (4.0 if _boss.effects.under_voice else 0.0)
	voice.pitch_scale = pow(2.0, semitones / 12.0)
	voice.stream = clip
	voice.play()


func _play_tick(i: int) -> void:
	var early := i < 256
	var chord := floori(i / 32.0) if early else floori((i % 128) / 16.0)
	var bell: int = (OPEN_BELLS[chord] if early else BELLS[chord]) - 69
	var bass: int = (OPEN_BASS[chord] if early else BASS[chord]) - 38
	# Keep the brass in its low register. The G/Bb to Dm/A cadence stays
	# in the original key even as different routes loop the music.
	var root := posmod(bass + 6, 12) - 6
	var phase: int = _boss.phase
	if _tail:
		if i == 384 or i == 400:
			_note(DRUM, -16.0, root)
		if i == 416:
			_note(CALL, -13.0)
		elif i in [392, 404, 408, 424, 440]:
			_note(GLASS, -16.0, bell)
		if i == 432:
			_boss.effects.sound(&"coda")
		if (i - 384) in TAIL_FILL:
			_note(CLICK, -24.0)
		_pending = 0
		return
	if phase == _boss.Phase.INTRO:
		if i in [16, 32, 48, 64, 80, 96, 128]:
			_note(DRUM, -15.5, root)
		if i in [80, 96]:
			_note(BRASS, -13.5, root)
		if i == 128:
			_note(CALL, -12.5, root)
		if i in [8, 24, 40, 56, 72, 88, 104, 112, 120, 128, 132]:
			_note(GLASS, -13.5 if i >= 104 else -17.0, bell)
		if i in [56, 72, 88, 120]:
			_note(RISE, -15.0)
		if i % 8 == 4:
			_note(CLICK, -17.0)
		_pending = 0
		return
	if _handoff and i == 256:
		_handoff = false
		_note(CALL, -12.0, root)
		_brass_rest = 2.0 * BEAT
	if phase == _boss.Phase.TRANSITION:
		if i % 8 == 0:
			_note(DRUM, -17.5, root)
		elif i % 8 == 4:
			_note(GLASS, -18.0, bell)
		if i in [248,376]:
			_note(RISE, -13.0)
	# Original snare fill at 5.25, 5.4375, 5.71875 and 5.90625 s in each drum phrase.
	if not early and (i % 64) in DRUM_FILL:
		_note(CLICK, -16.0 if i % 64 == 56 else -19.0)
	if i % 2 != 0:
		return
	if _brass_pending:
		_brass_pending = false
		_brass_rest = 2.5 * BEAT
		_note(BRASS, -13.5, root)
	match _pending:
		1: _note(CLICK, -21.0)
		2: _note(COIL, -20.0)
		3: _note(GLASS, -16.0, bell)
		4: _note(DRUM, -15.5, root)
		5:
			_note(DRUM, -15.0, root)
			_note(GLASS, -16.0, bell)
	_pending = 0
