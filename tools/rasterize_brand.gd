extends SceneTree

## Renders the PNG brand assets that platforms require as bitmaps. Run after tools/generate_brand.py:
## godot --headless --path . --script res://tools/rasterize_brand.gd

const OUTPUTS: Dictionary = {
	"res://assets/branding/splash_wordmark.svg": "res://assets/branding/splash_wordmark.png",
	"res://assets/branding/ios_app_icon.svg": "res://assets/branding/ios_app_icon.png",
	"res://assets/branding/ios_app_icon_dark.svg": "res://assets/branding/ios_app_icon_dark.png",
	"res://assets/branding/ios_app_icon_tinted.svg": "res://assets/branding/ios_app_icon_tinted.png",
}


func _initialize() -> void:
	var failed: bool = false
	for source: String in OUTPUTS:
		var image := Image.new()
		if image.load_svg_from_string(FileAccess.get_file_as_string(source), 1.0) != OK:
			push_error("Could not rasterize " + source)
			failed = true
			continue
		image.convert(Image.FORMAT_RGB8)
		if image.save_png(OUTPUTS[source]) != OK:
			failed = true
		print("rendered ", OUTPUTS[source], " ", image.get_size())
	quit(1 if failed else 0)
