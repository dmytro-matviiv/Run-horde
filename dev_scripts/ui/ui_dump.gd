extends RefCounted

## Знімок розкладки інтерфейсу БЕЗ рендеру (headless): обходимо дерево вузлів і записуємо
## «команди малювання» (прямокутники, рамки, картинки, рядки тексту) у JSON. Далі
## ui_paint.py малює з них картинку тими самими текстурами й шрифтом. Заодно ловимо
## типові вади: вилазить за екран, текст ширший за плитку, заглушка замість значка.

var ops: Array = []
var problems: Array = []
var _view := Rect2()
var _label := ""

func dump(root: Node, view: Vector2, path: String, label: String = "") -> void:
	ops = []
	problems = []
	_view = Rect2(Vector2.ZERO, view)
	_label = label
	var layers := {}
	_walk(root, Color.WHITE, [], 0, layers)
	var order := layers.keys()
	order.sort()
	for layer in order:
		ops.append_array(layers[layer])
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify({"size": [view.x, view.y], "ops": ops, "problems": problems, "label": label}))
	file.close()
	for p: String in problems:
		print("UIDUMP[%s]: %s" % [label, p])

func _walk(node: Node, tint: Color, clips: Array, layer: int, layers: Dictionary) -> void:
	if node is CanvasLayer:
		if not (node as CanvasLayer).visible:
			return
		layer = (node as CanvasLayer).layer
		tint = Color.WHITE
	if node is CanvasItem:
		var item := node as CanvasItem
		if not item.visible:
			return
		tint = tint * item.modulate
	if node is Control and tint.a > 0.02:
		_control(node as Control, tint * (node as Control).self_modulate, clips, layer, layers)
		if node is ScrollContainer or (node as Control).clip_contents:
			clips = clips + [(node as Control).get_global_rect()]
	elif node is Node2D and node.has_method("_draw") and node.get_script() != null:
		pass
	if node is SubViewport:
		return
	for child in node.get_children(true):
		_walk(child, tint, clips, layer, layers)

func _push(layers: Dictionary, layer: int, op: Dictionary, clips: Array) -> void:
	if not clips.is_empty():
		var r: Rect2 = clips[0]
		for c: Rect2 in clips:
			r = r.intersection(c)
		op["clip"] = [r.position.x, r.position.y, r.size.x, r.size.y]
	if not layers.has(layer):
		layers[layer] = []
	layers[layer].append(op)

func _rect(r: Rect2) -> Array:
	return [snappedf(r.position.x, 0.5), snappedf(r.position.y, 0.5), snappedf(r.size.x, 0.5), snappedf(r.size.y, 0.5)]

func _color(c: Color) -> Array:
	return [c.r, c.g, c.b, c.a]

func _name_of(c: Control) -> String:
	var s := c.get_class()
	if c.get_script() != null:
		s = String((c.get_script() as Script).resource_path).get_file()
	var text := ""
	if c is Label:
		text = _shown(c, (c as Label).text)
	elif c is Button:
		text = _shown(c, (c as Button).text)
	if text != "":
		s += " «%s»" % text.left(40).replace("\n", " ")
	return s

## Напис так, як його покаже рушій (мова гри враховується: «Закрити» -> «Close»).
static func _shown(node: Control, text: String) -> String:
	return String(node.atr(text)) if text != "" and node.can_auto_translate() else text

func _control(c: Control, tint: Color, clips: Array, layer: int, layers: Dictionary) -> void:
	var r := c.get_global_rect()
	if c.get_global_transform().get_scale() != Vector2.ONE:
		r = Rect2(r.position, c.size * c.get_global_transform().get_scale())
	var inside_scroll := false
	var p := c.get_parent()
	while p != null:
		if p is ScrollContainer:
			inside_scroll = true
			break
		p = p.get_parent()
	if not inside_scroll and r.size.x > 1.0 and r.size.y > 1.0 and not (c is ColorRect):
		if not _view.grow(1.0).encloses(r) and (c is Label or c is Button or c is TextureRect or c is PanelContainer):
			problems.append("за межами екрана: %s %s" % [_name_of(c), r])
	if c is ColorRect:
		_push(layers, layer, {"t": "rect", "r": _rect(r), "c": _color((c as ColorRect).color * tint)}, clips)
	elif c is PanelContainer or c is Panel:
		_style(c.get_theme_stylebox("panel"), r, tint, clips, layer, layers)
	elif c is Button:
		_button(c as Button, r, tint, clips, layer, layers)
	elif c is TextureRect:
		_texture_rect(c as TextureRect, r, tint, clips, layer, layers)
	elif c is NinePatchRect:
		var n := c as NinePatchRect
		_texture(n.texture, r, tint, clips, layer, layers, [n.patch_margin_left, n.patch_margin_top, n.patch_margin_right, n.patch_margin_bottom])
	elif c is Label:
		_text_of(c as Label, r, tint, clips, layer, layers)
	elif c is ProgressBar:
		var bar := c as ProgressBar
		_style(c.get_theme_stylebox("background"), r, tint, clips, layer, layers)
		var ratio := clampf((bar.value - bar.min_value) / maxf(bar.max_value - bar.min_value, 0.001), 0.0, 1.0)
		_style(c.get_theme_stylebox("fill"), Rect2(r.position, Vector2(r.size.x * ratio, r.size.y)), tint, clips, layer, layers)
	elif c is TextureProgressBar:
		var tp := c as TextureProgressBar
		if tp.texture_under != null:
			_texture(tp.texture_under, r, tint, clips, layer, layers)
	elif c is SubViewportContainer:
		_push(layers, layer, {"t": "box", "r": _rect(r), "c": [0.25, 0.25, 0.3, 0.8], "name": "3D-перегляд"}, clips)
	elif c.get_script() != null and c.has_method("_draw"):
		_push(layers, layer, {"t": "box", "r": _rect(r), "c": [0.4, 0.4, 0.5, 0.35], "name": String((c.get_script() as Script).resource_path).get_file()}, clips)

func _style(box: StyleBox, r: Rect2, tint: Color, clips: Array, layer: int, layers: Dictionary) -> void:
	if box is StyleBoxFlat:
		var f := box as StyleBoxFlat
		_push(layers, layer, {"t": "flat", "r": _rect(r), "c": _color(f.bg_color * tint), "bc": _color(f.border_color * tint),
			"bw": f.border_width_left, "rad": f.corner_radius_top_left, "fill": f.draw_center}, clips)
	elif box is StyleBoxTexture:
		var s := box as StyleBoxTexture
		_texture(s.texture, r.grow_individual(s.expand_margin_left, s.expand_margin_top, s.expand_margin_right, s.expand_margin_bottom),
			tint * s.modulate_color, clips, layer, layers,
			[s.texture_margin_left, s.texture_margin_top, s.texture_margin_right, s.texture_margin_bottom])

func _texture(tex: Texture2D, r: Rect2, tint: Color, clips: Array, layer: int, layers: Dictionary, margins: Array = [], mode: String = "scale") -> void:
	if tex == null:
		return
	var op := {"t": "tex", "r": _rect(r), "c": _color(tint), "mode": mode}
	if not margins.is_empty():
		op["m"] = margins
	var source := tex
	if tex is AtlasTexture:
		var region := (tex as AtlasTexture).region
		op["region"] = [region.position.x, region.position.y, region.size.x, region.size.y]
		source = (tex as AtlasTexture).atlas
	var path := source.resource_path
	if path == "" or not path.begins_with("res://") or path.contains("::"):
		if source.has_meta(&"placeholder"):
			problems.append("ЗАГЛУШКА замість картинки в %s" % r)
			op = {"t": "box", "r": _rect(r), "c": [1.0, 0.0, 1.0, 0.8], "name": "ЗАГЛУШКА"}
		else:
			var image := source.get_image()
			if image == null or image.is_empty():
				op = {"t": "box", "r": _rect(r), "c": [0.5, 0.5, 0.5, 0.6], "name": "картинка без файла"}
			else:
				var temp := "D:/RuneHorde_work/tmp/ui_audit/gen_%d.png" % image.get_data().size()
				image.save_png(temp)
				op["file"] = temp
	else:
		op["path"] = path
	_push(layers, layer, op, clips)

func _texture_rect(t: TextureRect, r: Rect2, tint: Color, clips: Array, layer: int, layers: Dictionary) -> void:
	var mode := "scale"
	match t.stretch_mode:
		TextureRect.STRETCH_KEEP_ASPECT_CENTERED:
			mode = "fit"
		TextureRect.STRETCH_KEEP_ASPECT:
			mode = "fit_left"
		TextureRect.STRETCH_KEEP_ASPECT_COVERED:
			mode = "cover"
		TextureRect.STRETCH_KEEP_CENTERED, TextureRect.STRETCH_KEEP:
			mode = "keep"
		TextureRect.STRETCH_TILE:
			mode = "tile"
	_texture(t.texture, r, tint, clips, layer, layers, [], mode)

func _button(b: Button, r: Rect2, tint: Color, clips: Array, layer: int, layers: Dictionary) -> void:
	var state := "normal"
	if b.disabled:
		state = "disabled"
	elif b.button_pressed:
		state = "pressed"
	var box := b.get_theme_stylebox(state)
	if not b.flat:
		_style(box, r, tint, clips, layer, layers)
	var inner := r
	if box != null:
		inner = r.grow_individual(-box.get_margin(SIDE_LEFT), -box.get_margin(SIDE_TOP), -box.get_margin(SIDE_RIGHT), -box.get_margin(SIDE_BOTTOM))
	var text_rect := inner
	if b.icon != null:
		var side := minf(inner.size.x, inner.size.y)
		var max_w := b.get_theme_constant("icon_max_width")
		if max_w > 0:
			side = minf(side, max_w)
		var icon_rect: Rect2
		if b.text == "":
			icon_rect = Rect2(inner.position + (inner.size - Vector2(side, side)) * 0.5, Vector2(side, side))
		else:
			icon_rect = Rect2(inner.position + Vector2(0, (inner.size.y - side) * 0.5), Vector2(side, side))
			text_rect = inner.grow_individual(-side - 4, 0, 0, 0)
		_texture(b.icon, icon_rect, tint, clips, layer, layers, [], "fit")
	var shown := _shown(b, b.text)
	if shown != "":
		var font := b.get_theme_font("font")
		var size := b.get_theme_font_size("font_size")
		var color := b.get_theme_color("font_disabled_color" if b.disabled else "font_color")
		var width := font.get_multiline_string_size(shown, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
		if width > text_rect.size.x + 2.0 and b.autowrap_mode == TextServer.AUTOWRAP_OFF:
			problems.append("текст ширший за кнопку: «%s» %.0f > %.0f" % [shown, width, text_rect.size.x])
		_lines(shown, font, size, color * tint, b.get_theme_color("font_outline_color") * tint, b.get_theme_constant("outline_size"),
			text_rect, int(b.alignment), VERTICAL_ALIGNMENT_CENTER, b.autowrap_mode != TextServer.AUTOWRAP_OFF, clips, layer, layers)

func _text_of(l: Label, r: Rect2, tint: Color, clips: Array, layer: int, layers: Dictionary) -> void:
	var shown := _shown(l, l.text)
	if shown == "":
		return
	var font := l.get_theme_font("font")
	var size := l.get_theme_font_size("font_size")
	var color := l.get_theme_color("font_color")
	var wrap := l.autowrap_mode != TextServer.AUTOWRAP_OFF
	if not wrap and not l.clip_text:
		var width := font.get_multiline_string_size(shown, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
		var parent := l.get_parent() as Control
		if width > l.size.x + 2.0:
			problems.append("текст ширший за напис: «%s» %.0f > %.0f" % [shown.left(40), width, l.size.x])
		elif parent != null and parent.get_parent() is Button and width > (parent.get_parent() as Control).size.x + 1.0:
			problems.append("текст вилазить за плитку: «%s» %.0f > %.0f" % [shown.left(40), width, (parent.get_parent() as Control).size.x])
	if wrap:
		# Рядки — рівно такі, як їх розклав сам напис (за межами окремих знаків).
		var rows := {}
		for i in shown.length():
			var box := l.get_character_bounds(i)
			if box.size.x <= 0.0:
				continue
			var key := int(round(box.position.y))
			if not rows.has(key):
				rows[key] = [box.position.x, ""]
			rows[key][1] += shown[i]
		var out: Array = []
		var keys := rows.keys()
		keys.sort()
		var line_h := font.get_height(size)
		for key in keys:
			var row: String = String(rows[key][1])
			out.append([r.position.x + float(rows[key][0]), r.position.y + float(key), row, font.get_string_size(row, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x])
		var weight := 400
		if font is FontVariation:
			for value in (font as FontVariation).variation_opentype.values():
				weight = int(value)
		_push(layers, layer, {"t": "text", "lines": out, "size": size, "c": _color(color * tint), "oc": _color(l.get_theme_color("font_outline_color") * tint),
			"os": l.get_theme_constant("outline_size"), "weight": weight, "h": line_h}, clips)
		return
	_lines(shown, font, size, color * tint, l.get_theme_color("font_outline_color") * tint, l.get_theme_constant("outline_size"),
		r, int(l.horizontal_alignment), int(l.vertical_alignment), wrap, clips, layer, layers)

func _lines(text: String, font: Font, size: int, color: Color, outline: Color, outline_size: int, r: Rect2,
		h_align: int, v_align: int, wrap: bool, clips: Array, layer: int, layers: Dictionary) -> void:
	var weight := 400
	if font is FontVariation:
		for value in (font as FontVariation).variation_opentype.values():
			weight = int(value)
	var rows: Array = []
	for part: String in text.split("\n"):
		if not wrap or part == "":
			rows.append(part)
			continue
		var para := TextParagraph.new()
		para.add_string(part, font, size)
		para.width = maxf(r.size.x, 1.0)
		para.break_flags = TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE
		for i in para.get_line_count():
			var span := para.get_line_range(i)
			rows.append(part.substr(span.x, span.y - span.x).strip_edges())
	var line_h := font.get_height(size)
	var total := line_h * rows.size()
	var y := r.position.y
	if v_align == VERTICAL_ALIGNMENT_CENTER:
		y += (r.size.y - total) * 0.5
	elif v_align == VERTICAL_ALIGNMENT_BOTTOM:
		y += r.size.y - total
	var out: Array = []
	for row: String in rows:
		var w := font.get_string_size(row, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
		var x := r.position.x
		if h_align == HORIZONTAL_ALIGNMENT_CENTER:
			x += (r.size.x - w) * 0.5
		elif h_align == HORIZONTAL_ALIGNMENT_RIGHT:
			x += r.size.x - w
		out.append([x, y, row, w])
		y += line_h
	_push(layers, layer, {"t": "text", "lines": out, "size": size, "c": _color(color), "oc": _color(outline), "os": outline_size, "weight": weight, "h": line_h}, clips)
