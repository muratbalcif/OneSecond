extends Node

## Android phone bot. A cfg file turns it on; it then plays, records the screen and uploads, clip after clip.
## Finished clips wait on disk with their title until YouTube has them, so a lost connection loses nothing.
## bot/phone_bot.cfg.example shows the keys.

const STATE_PATH: String = "user://phone_bot_state.cfg"
const MAX_WAITING: int = 10
const RETRY_SECONDS: int = 900
## A stop never waits longer than this; a clip not yet copied goes to the gallery at the next start.
const STOP_SECONDS: float = 20.0
const MIN_FREE_BYTES: int = 2_000_000_000
## Android shows its status bar and a recording chip for a few seconds after a dialog or a return to the game.
const SETTLE_SECONDS: float = 8.0
const TEXT: Dictionary = {
	"permission": "Ekran kaydı izni bekleniyor", "starting": "Kayıt başlıyor", "uploading": "YouTube'a yükleniyor",
	"idle": "Sıradaki video %s sonra", "full": "Yüklenmeyi bekleyen %d video var, kayıt durdu",
	"no_token": "refresh_token yok: videolar telefonda kalıyor", "missing": "OneSecondPhoneBot eklentisi yok",
	"stop": "Durdurmak için geri tuşuna bas", "stopping": "Son kayıt galeriye kaydediliyor", "no_space": "Telefonda yer kalmadı, kayıt durdu",
}

var _plugin: Object
var _config: ConfigFile
var _state := ConfigFile.new()
var _cover := CanvasLayer.new()
var _status := Label.new()
var _clips: String
## Started from Settings: clip after clip, moved to the phone's gallery and never uploaded.
var _continuous: bool
var _saving: int
var _stop_at: float
var _plan: Dictionary
var _play: Node
var _clip: String
var _uploading: String
var _ready_to_record: bool
var _permission_at: float
var _retry_at: float
var _settled_at: float
var _message: String


func _ready() -> void:
	DisplayServer.screen_set_keep_on(true)
	_config = PhoneBotPlan.config()
	_state.load(STATE_PATH)
	SaveService.store.music_enabled = true
	var black := ColorRect.new()
	black.color = Color.BLACK
	black.set_anchors_preset(Control.PRESET_FULL_RECT)
	_status.set_anchors_preset(Control.PRESET_FULL_RECT)
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.add_theme_font_size_override("font_size", 40)
	_status.modulate.a = 0.6
	add_child(_cover)
	_cover.add_child(black)
	_cover.add_child(_status)
	if not Engine.has_singleton("OneSecondPhoneBot"):
		_say(TEXT.missing)
		return
	_plugin = Engine.get_singleton("OneSecondPhoneBot")
	_clips = str(_plugin.call("clipDir"))
	_continuous = bool(_config.get_value("bot", "continuous", false))
	if _continuous:
		# Its own folder, so a later start by tools/phone_bot.sh does not publish these clips.
		_clips = _clips.path_join("recordings")
		DirAccess.make_dir_recursive_absolute(_clips)
		_state.set_value("bot", "next_at", 0.0)
	for file: String in DirAccess.get_files_at(_clips):
		if file.ends_with(".mp4") and not FileAccess.file_exists(_clips.path_join(file.get_basename() + ".json")):
			DirAccess.remove_absolute(_clips.path_join(file)) # cut off by a crash or restart
	# Deferred: plugin signals can arrive on Android's thread.
	_plugin.connect("recorder_ready", _on_recorder_ready, CONNECT_DEFERRED)
	_plugin.connect("recorder_lost", _on_recorder_lost, CONNECT_DEFERRED)
	_plugin.connect("recording_started", _on_started, CONNECT_DEFERRED)
	_plugin.connect("recording_stopped", _on_stopped, CONNECT_DEFERRED)
	_plugin.connect("recording_failed", _on_failed, CONNECT_DEFERRED)
	_plugin.connect("gallery_saved", _on_gallery_saved, CONNECT_DEFERRED)
	_plugin.connect("gallery_failed", _on_gallery_failed, CONNECT_DEFERRED)
	_plugin.connect("upload_finished", _on_uploaded, CONNECT_DEFERRED)
	_plugin.connect("upload_failed", _on_upload_failed, CONNECT_DEFERRED)
	if _continuous: # clips a stop or a failed copy left behind
		for clip: String in _waiting():
			_save(_clips.path_join(clip + ".mp4"))
	AppState.foreground_changed.connect(_settle)
	var timer := Timer.new()
	timer.timeout.connect(_tick)
	add_child(timer)
	timer.start(1.0)
	_tick()


## Back ends the running clip, waits until the gallery has it and opens the normal game.
func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and _plugin != null and _stop_at == 0.0:
		_stop_at = Time.get_unix_time_from_system() + STOP_SECONDS
		_plugin.call("stopClip")


func _tick() -> void:
	var now: float = Time.get_unix_time_from_system()
	if _stop_at > 0.0:
		_say(TEXT.stopping)
		if now >= _stop_at or (_clip.is_empty() and _saving == 0):
			PhoneBotPlan.switch(false)
		return
	_upload_next(now)
	if not _clip.is_empty() or not AppState.foreground:
		return
	if not _ready_to_record:
		if now >= _permission_at:
			_permission_at = INF
			_plugin.call("requestRecorder")
		_say(TEXT.permission)
		return
	var waiting: int = _waiting().size()
	var next_at: float = float(_state.get_value("bot", "next_at", 0.0))
	if _continuous and DirAccess.open(_clips).get_space_left() < MIN_FREE_BYTES:
		_say(TEXT.no_space)
	elif not _continuous and waiting >= MAX_WAITING:
		_say(TEXT.full % waiting)
	elif now < _settled_at:
		_say(TEXT.starting)
	elif now < next_at:
		_say(TEXT.idle % Time.get_time_string_from_unix_time(int(next_at - now)))
	else:
		_record(now)


func _record(now: float) -> void:
	var number: int = int(_state.get_value("bot", "number", 0))
	_plan = PhoneBotPlan.for_clip(number)
	# Counted before playing, so a clip that crashes the game is not tried for ever.
	_state.set_value("bot", "number", number + 1)
	_state.set_value("bot", "next_at", now if _continuous else now + PhoneBotPlan.interval_seconds(int(_config.get_value("bot", "per_day", 6))))
	_state.save(STATE_PATH)
	_clip = _clips.path_join("%05d.mp4" % number)
	_say(TEXT.starting)
	_plugin.call("startClip", _clip)


func _on_recorder_ready() -> void:
	_ready_to_record = true
	_settle(true)
	_tick()


func _settle(_active: bool) -> void:
	_settled_at = Time.get_unix_time_from_system() + SETTLE_SECONDS


func _on_recorder_lost(reason: String) -> void:
	_ready_to_record = false
	_permission_at = Time.get_unix_time_from_system() + 30.0
	_message = reason
	_close_clip()


func _on_started() -> void:
	_cover.hide()
	_play = load("res://bot/phone_bot_play.gd").new()
	_play.finished.connect(func() -> void: _plugin.call("stopClip"))
	add_child(_play)
	_play.start(_plan)


func _on_stopped(path: String) -> void:
	if path != _clip or _play == null:
		return
	var details: FileAccess = FileAccess.open(path.get_basename() + ".json", FileAccess.WRITE)
	details.store_string(JSON.stringify(PhoneBotPlan.metadata(_plan, _play.score)))
	details.close()
	print("[BOT] recorded %s %s score=%d" % [path.get_file(), _plan.template, _play.score])
	_close_clip()
	if _continuous:
		_save(path)


func _save(path: String) -> void:
	_saving += 1
	_plugin.call("saveToGallery", path)


func _on_gallery_saved() -> void:
	_saving -= 1
	print("[BOT] saved to the gallery")


func _on_gallery_failed(reason: String) -> void:
	_saving -= 1
	print("[BOT] ", reason)
	_message = reason


## Also when the game left the screen: whatever else was filmed is deleted on the Android side.
func _on_failed(reason: String) -> void:
	print("[BOT] clip dropped: ", reason)
	_message = reason
	_state.set_value("bot", "next_at", Time.get_unix_time_from_system() + 10.0)
	_close_clip()


func _close_clip() -> void:
	_clip = ""
	if _play != null:
		_play.queue_free()
		_play = null
		var shown: Node = get_tree().current_scene
		if shown != null and shown != self:
			shown.queue_free()
		get_tree().current_scene = self
		AudioService.set_music_state(&"")
	_cover.show()


func _waiting() -> PackedStringArray:
	var names: PackedStringArray = []
	for file: String in DirAccess.get_files_at(_clips):
		if file.ends_with(".json"):
			names.append(file.get_basename())
	names.sort()
	return names


func _upload_next(now: float) -> void:
	if _continuous:
		return
	var refresh: String = str(_config.get_value("bot", "refresh_token", ""))
	if refresh.is_empty():
		_message = TEXT.no_token
		return
	var waiting: PackedStringArray = _waiting()
	if not _uploading.is_empty() or now < _retry_at or waiting.is_empty():
		return
	_uploading = _clips.path_join(waiting[0])
	var details: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(_uploading + ".json"))
	_plugin.call("upload", _uploading + ".mp4", str(details.title), str(details.description), str(details.locale),
		str(_config.get_value("bot", "privacy", "unlisted")), str(_config.get_value("bot", "client_id", "")),
		str(_config.get_value("bot", "client_secret", "")), refresh)


func _on_uploaded(video_id: String) -> void:
	_message = "https://youtube.com/shorts/" + video_id
	print("[BOT] uploaded ", _message)
	_state.set_value("videos", _uploading.get_file(), video_id)
	_state.save(STATE_PATH)
	for extension: String in [".json", ".mp4"]:
		DirAccess.remove_absolute(_uploading + extension)
	_uploading = ""


func _on_upload_failed(reason: String) -> void:
	print("[BOT] upload failed: ", reason)
	_message = reason
	_retry_at = Time.get_unix_time_from_system() + RETRY_SECONDS
	_uploading = ""


func _say(text: String) -> void:

	var parts: PackedStringArray = [text, TEXT.stop]
	if not _uploading.is_empty():
		parts.append(TEXT.uploading)
	if not _message.is_empty():
		parts.append(_message)
	_status.text = "\n\n".join(parts)
