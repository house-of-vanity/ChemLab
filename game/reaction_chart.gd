extends Control
## Compact time history for the virtual reaction. Values are model amounts;
## clock is dimensionless. No physical kinetic calibration is implied.

const SERIES_NAMES := ["Acid", "Ethanol", "Ester", "Water"]
const SERIES_COLORS := [
	Color("#f99384"), Color("#83c9ff"), Color("#c0a3ff"), Color("#62d8b1")
]
const BACKGROUND := Color("#101c29")
const TEXT_COLOR := Color("#c8d7e5")
const GRID_COLOR := Color("#30475a")
const MAX_SAMPLES := 512
var _samples: Array[PackedFloat32Array] = []


func _ready() -> void:
	custom_minimum_size = Vector2(270.0, 160.0)
	mouse_filter = Control.MOUSE_FILTER_PASS
	tooltip_text = "History of virtual species amounts: acetic acid, ethanol, ethyl acetate, water. Model time has no calibrated seconds."
	clip_contents = true
	resized.connect(queue_redraw)


func reset() -> void:
	_samples.clear()
	queue_redraw()


func push_sample(stats: PackedFloat32Array) -> void:
	if stats.size() < 5:
		return
	var sample := PackedFloat32Array()
	sample.resize(5)
	for i in range(5):
		if not is_finite(stats[i]) or stats[i] < 0.0:
			return
		sample[i] = stats[i]
	if not _samples.is_empty():
		var previous: PackedFloat32Array = _samples.back()
		if sample[4] < previous[4]:
			reset()
		elif sample[4] == previous[4]:
			_samples[_samples.size() - 1] = sample
			queue_redraw()
			return
	_samples.append(sample)
	# Keep endpoints and thin the oldest interior samples, not just recent time.
	if _samples.size() > MAX_SAMPLES:
		var thinned: Array[PackedFloat32Array] = []
		for i in range(0, _samples.size() - 1, 2):
			thinned.append(_samples[i])
		thinned.append(_samples.back())
		_samples = thinned
	queue_redraw()


func _draw() -> void:
	if size.x < 120.0 or size.y < 100.0:
		return
	var font := get_theme_default_font()
	draw_rect(Rect2(Vector2.ZERO, size), BACKGROUND)
	draw_rect(Rect2(Vector2.ZERO, size), GRID_COLOR, false, 1.0)
	draw_string(font, Vector2(10, 15), "MODEL AMOUNTS", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, TEXT_COLOR)

	# A responsive two-column legend leaves the horizontal scale unobstructed.
	var legend_width := size.x / 2.0
	for i in range(4):
		var lx := 11.0 + float(i % 2) * legend_width
		var ly := 28.0 + floorf(float(i) / 2.0) * 13.0
		draw_line(Vector2(lx, ly), Vector2(lx + 12.0, ly), SERIES_COLORS[i], 2.0, true)
		draw_string(font, Vector2(lx + 17.0, ly + 4.0), SERIES_NAMES[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 11, TEXT_COLOR)

	var plot := Rect2(Vector2(46, 52), Vector2(maxf(30.0, size.x - 58.0), maxf(25.0, size.y - 90.0)))
	var ymax := 0.0
	var xmax := 1.0
	for sample in _samples:
		xmax = maxf(xmax, sample[4])
		for i in range(4):
			ymax = maxf(ymax, sample[i])
	# Round to a readable scale with 4 intervals; preserve visibility of all curves.
	ymax = _nice_ceiling(ymax if ymax > 0.0 else 1.0)
	xmax = _nice_ceiling(xmax)

	for tick in range(5):
		var fraction := float(tick) / 4.0
		var y := plot.end.y - fraction * plot.size.y
		draw_line(Vector2(plot.position.x, y), Vector2(plot.end.x, y), GRID_COLOR, 1.0)
		draw_string(font, Vector2(5, y + 3), _tick_text(fraction * ymax), HORIZONTAL_ALIGNMENT_RIGHT, 34, 9, TEXT_COLOR)
	for tick in range(3):
		var fraction := float(tick) / 2.0
		var x := plot.position.x + plot.size.x * fraction
		draw_line(Vector2(x, plot.position.y), Vector2(x, plot.end.y), GRID_COLOR, 1.0)
		draw_string(font, Vector2(x - 16.0, plot.end.y + 12.0), _tick_text(fraction * xmax), HORIZONTAL_ALIGNMENT_CENTER, 32, 9, TEXT_COLOR)

	draw_string(font, Vector2(plot.position.x, size.y - 7.0), "Model time (unitless)", HORIZONTAL_ALIGNMENT_CENTER, plot.size.x, 10, TEXT_COLOR)
	if _samples.is_empty():
		return
	for series in range(4):
		var points := PackedVector2Array()
		for sample in _samples:
			points.append(Vector2(plot.position.x + plot.size.x * sample[4] / xmax,
				plot.end.y - plot.size.y * sample[series] / ymax))
		if points.size() > 1:
			draw_polyline(points, SERIES_COLORS[series], 1.8, true)
		draw_circle(points[points.size() - 1], 2.5, SERIES_COLORS[series], true, -1, true)


func _nice_ceiling(value: float) -> float:
	var magnitude: float = pow(10.0, floor(log(maxf(value, 0.000001)) / log(10.0)))
	var ratio := value / magnitude
	for tick in [1.0, 2.0, 5.0, 10.0]:
		if ratio <= float(tick):
			return float(tick) * magnitude
	return 10.0 * magnitude


func _tick_text(value: float) -> String:
	if value == 0.0:
		return "0"
	if value >= 10000.0:
		return "%.1fK" % (value / 1000.0)
	if value >= 100.0:
		return "%.0f" % value
	if value >= 1.0:
		return "%.1f" % value
	if value >= 0.01:
		return "%.2f" % value
	return "%.4f" % value
