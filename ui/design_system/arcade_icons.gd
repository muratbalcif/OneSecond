class_name ArcadeIcons
extends RefCounted

const PATHS: Dictionary[StringName, String] = {
	&"play": "res://assets/icons/play.svg",
	&"pause": "res://assets/icons/pause.svg",
	&"restart": "res://assets/icons/restart.svg",
	&"home": "res://assets/icons/home.svg",
	&"settings": "res://assets/icons/settings.svg",
	&"trophy": "res://assets/icons/trophy.svg",
	&"games": "res://assets/icons/games.svg",
	&"statistics": "res://assets/icons/statistics.svg",
	&"sound": "res://assets/icons/sound.svg",
	&"music": "res://assets/icons/music.svg",
	&"vibration": "res://assets/icons/vibration.svg",
	&"language": "res://assets/icons/language.svg",
	&"timer": "res://assets/icons/timer.svg",
	&"accessibility": "res://assets/icons/accessibility.svg",
	&"back": "res://assets/icons/back.svg",
	&"close": "res://assets/icons/close.svg",
	&"check": "res://assets/icons/check.svg",
	&"warning": "res://assets/icons/warning.svg",
	&"challenges": "res://assets/icons/challenges.svg",
	&"shop": "res://assets/icons/shop.svg",
	&"profile": "res://assets/icons/profile.svg",
}


static func texture(id: StringName) -> Texture2D:
	if not PATHS.has(id):
		return null
	return ResourceLoader.load(PATHS[id]) as Texture2D
