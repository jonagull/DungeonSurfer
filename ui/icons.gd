class_name Icons

## Pixel icons from art/icons/ (made by tools/make_icons.py), by weapon or
## item id. Shown scaled up with nearest filtering so the pixels stay sharp.

static var _cache := {}


static func texture(id: String) -> Texture2D:
	if not _cache.has(id):
		var path := "res://art/icons/%s.png" % id
		_cache[id] = load(path) if ResourceLoader.exists(path) else null
	return _cache[id]


## A sharp, scaled icon, or an empty spacer when there is none.
static func rect(id: String, size: float) -> TextureRect:
	var r := TextureRect.new()
	r.texture = texture(id)
	r.custom_minimum_size = Vector2(size, size)
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	r.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r
