extends Node

const CONFIG: FeedbackAudioConfig = preload("res://data/audio_config.tres")
const SILENCE_DB: float = -65.0
const PREVIEW_TOKEN: int = -9101

class Voice:
	var player: AudioStreamPlayer
	var priority: int
	var round_token: int = -1
	var stamp_usec: int
	var expires_usec: int

var clock: Callable = Time.get_ticks_usec
var playback_output: Callable = _native_playback
var _voices: Array[Voice] = []
var _cues: Dictionary[StringName, AudioStream] = {}
var _last_cue_usec: Dictionary[StringName, int] = {}
var _music: Dictionary[StringName, AudioStreamOggVorbis] = {}
var _music_players: Array[AudioStreamPlayer] = []
var _music_state: StringName
var _live_music_state: StringName
var _music_index: int = 0
var _fade: Tween


func _ready() -> void:
	for cue: StringName in FeedbackAudioConfig.CUES:
		var path: String = "res://assets/audio/sfx/%s.wav" % cue
		var stream := load(path) as AudioStream
		if stream != null:
			_cues[cue] = stream
	for state: StringName in FeedbackAudioConfig.MUSIC_STATES:
		var path: String = "res://assets/audio/music/%s.ogg" % state
		var track := load(path) as AudioStreamOggVorbis
		if track != null:
			track.loop = true
			_music[state] = track
	for index: int in range(CONFIG.effect_voice_count):
		var slot := Voice.new()
		slot.player = AudioStreamPlayer.new()
		slot.player.volume_db = CONFIG.voice_gain_db
		_voices.append(slot)
		add_child(slot.player)
	for index: int in range(2):
		var player := AudioStreamPlayer.new()
		player.bus = &"Music"
		_music_players.append(player)
		add_child(player)
	SettingsService.changed.connect(_apply)
	AppState.foreground_changed.connect(_on_foreground_changed)
	_apply()


func play_cue(cue: StringName, priority: int = 0, token: int = -1) -> bool:
	if not _effects_enabled() or not _cues.has(cue):
		return false
	if cue == &"time_warning" and not SaveService.store.time_warnings:
		return false
	var selected_pack: AudioStream = CosmeticService.sound_stream_for(cue)
	var stream: AudioStream = selected_pack if selected_pack != null else _cues.get(cue) as AudioStream
	if stream == null:
		return false
	var now: int = int(clock.call())
	var interval_ms: int = CONFIG.warning_cooldown_ms if cue == &"time_warning" else CONFIG.repeat_cooldown_ms
	if _last_cue_usec.has(cue) and now - _last_cue_usec[cue] < interval_ms * 1000:
		return false
	var bus: StringName = &"UI" if cue == &"ui_click" else &"SFX"
	if not _play(stream, bus, priority, token, now):
		return false
	_last_cue_usec[cue] = now
	return true


func play_effect(stream: AudioStream) -> void:
	if stream != null and _effects_enabled():
		_play(stream, &"SFX", 0, -1, int(clock.call()))


func play_pack_preview(cosmetic_id: String) -> bool:
	return play_pack_event_preview(cosmetic_id, "round_start")


func play_pack_event_preview(cosmetic_id: String, event_id: String) -> bool:
	var stream: AudioStream = CosmeticService.sound_event_stream(cosmetic_id, event_id)
	if stream == null or not _effects_enabled():
		return false
	stop_pack_preview()
	return _play(stream, &"SFX", 1, PREVIEW_TOKEN, int(clock.call()))


func stop_pack_preview() -> void:
	cancel_round(PREVIEW_TOKEN)


func _effects_enabled() -> bool:
	return SaveService.store.sound and SaveService.store.master_volume > 0.0 and AppState.foreground


func _play(stream: AudioStream, bus: StringName, priority: int, token: int, now: int) -> bool:
	if bus == &"UI" and SaveService.store.ui_volume <= 0.0:
		return false
	if bus == &"SFX" and SaveService.store.sfx_volume <= 0.0:
		return false
	var slot: Voice
	for candidate: Voice in _voices:
		if candidate.expires_usec <= now:
			slot = candidate
			break
		if slot == null or candidate.priority < slot.priority or (
				candidate.priority == slot.priority and candidate.stamp_usec < slot.stamp_usec):
			slot = candidate
	if slot == null or (slot.expires_usec > now and slot.priority > priority):
		return false
	slot.player.stop()
	slot.player.bus = bus
	slot.player.stream = stream
	slot.priority = priority
	slot.stamp_usec = now
	slot.expires_usec = now + maxi(1, roundi(stream.get_length() * 1000000.0))
	slot.round_token = token
	playback_output.call(slot.player)
	return true


func cancel_round(token: int) -> void:
	if token < 0:
		return
	for slot: Voice in _voices:
		if slot.round_token == token:
			slot.player.stop()
			slot.round_token = -1
			slot.expires_usec = 0


func clear_round() -> void:
	for slot: Voice in _voices:
		if slot.round_token >= 0:
			slot.player.stop()
			slot.round_token = -1
			slot.expires_usec = 0


func voice_capacity() -> int:
	return _voices.size()


func active_voice_count() -> int:
	var count: int = 0
	for slot: Voice in _voices:
		count += int(slot.expires_usec > int(clock.call()))
	return count


func current_music_state() -> StringName:
	return _music_state


func set_music_state(state: StringName) -> void:
	_music_state = state if _music.has(state) else &""
	_sync_music()


func _sync_music() -> void:
	if not AppState.foreground or not SaveService.store.music_enabled:
		_stop_music()
		return
	if _music_state == _live_music_state:
		return
	if is_instance_valid(_fade):
		_fade.kill()
	var previous: AudioStreamPlayer = _music_players[_music_index]
	_music_index = 1 - _music_index
	var incoming: AudioStreamPlayer = _music_players[_music_index]
	incoming.stop()
	_live_music_state = _music_state
	if _music_state.is_empty() and not previous.playing:
		_fade = null
		return
	_fade = create_tween().set_parallel(true)
	if previous.playing:
		_fade.tween_property(previous, "volume_db", SILENCE_DB, CONFIG.music_fade_seconds)
	if not _music_state.is_empty():
		incoming.stream = _music[_music_state]
		incoming.volume_db = SILENCE_DB
		playback_output.call(incoming)
		_fade.tween_property(incoming, "volume_db", CONFIG.music_gain_db, CONFIG.music_fade_seconds)
	if previous.playing:
		_fade.chain().tween_callback(previous.stop)


func _stop_music() -> void:
	if is_instance_valid(_fade):
		_fade.kill()
	_fade = null
	for player: AudioStreamPlayer in _music_players:
		player.stop()
	_live_music_state = &""


func _apply() -> void:
	_apply_bus(&"Master", SaveService.store.master_volume)
	_apply_bus(&"Music", SaveService.store.music_volume)
	_apply_bus(&"SFX", SaveService.store.sfx_volume if SaveService.store.sound else 0.0)
	_apply_bus(&"UI", SaveService.store.ui_volume if SaveService.store.sound else 0.0)
	if not _effects_enabled():
		_stop_voices()
	_sync_music()


func _apply_bus(bus: StringName, level: float) -> void:
	var index: int = AudioServer.get_bus_index(bus)
	if index < 0:
		return
	AudioServer.set_bus_mute(index, level <= 0.0)
	AudioServer.set_bus_volume_db(index, linear_to_db(maxf(level, 0.001)))


func _stop_voices() -> void:
	for slot: Voice in _voices:
		slot.player.stop()
		slot.round_token = -1
		slot.expires_usec = 0


func _on_foreground_changed(active: bool) -> void:
	if not active:
		_stop_voices()
		_last_cue_usec.clear()
	_sync_music()


func _native_playback(player: AudioStreamPlayer) -> void:
	player.play()


func _exit_tree() -> void:
	_stop_music()
	_stop_voices()
	for slot: Voice in _voices:
		slot.player.stream = null
	for player: AudioStreamPlayer in _music_players:
		player.stream = null
	_cues.clear()
	_music.clear()
