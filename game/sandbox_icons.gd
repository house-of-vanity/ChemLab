extends RefCounted
## Compact, consistent line icons (native SVG, cached once).
static var cache:Dictionary={}
static func icon(key:String)->Texture2D:
	if cache.has(key):return cache[key]
	var paths={
	"volume":'<path d="M13 5h22v37H13zM13 15h10m-10 7h14m-14 7h10m-10 7h14"/>',
	"phase_liquid":'<path d="M24 5C18 15 10 24 10 31a14 14 0 0 0 28 0C38 24 30 15 24 5zM15 31q0 8 8 9"/>',
	"phase_solid":'<path d="m24 5 17 10v19L24 44 7 34V15zM7 15l17 10 17-10M24 25v19"/>',
	"phase_gas":'<path d="M4 14h27q7 0 7-7M4 24h39M4 34h26q7 0 7 7"/>',
	"flow_in":'<path d="M24 5v34m-12-13 12 13 12-13"/>',
	"flow_out":'<path d="M24 43V9M12 22 24 9l12 13"/>',
	"phase_change":'<path d="M7 15h34m-9-8 9 8-9 8M41 33H7m9-8-9 8 9 8"/>',
	"valve":'<path d="M4 15l20 10L4 35zM44 15 24 25l20 10zM24 25V8m-9 0h18"/>',
	"normal":'<path d="M4 24q20-25 40 0Q24 49 4 24z"/><circle cx="24" cy="24" r="7"/>',
	"composition":'<circle cx="14" cy="14" r="5"/><circle cx="34" cy="14" r="5"/><circle cx="14" cy="34" r="5"/><circle cx="34" cy="34" r="5"/><path d="M19 14h10m-15 5v10m20-10v10M19 34h10"/>',
	"ph":'<path d="M5 8h38v10q0 12-19 25Q5 30 5 18zM12 17v12m8-16v19m8-16v12m8-10v8"/>',
	"temperature":'<path d="M19 28V9a5 5 0 0 1 10 0v19a9 9 0 1 1-10 0zm5-13v19m9-17h6m-6 7h6"/><circle cx="24" cy="35" r="3"/>',
	"surface_temperature":'<path d="M8 5h32v38H8zM13 14h22M13 22h22M13 30h22M13 38h22M13 9v32"/>',
	"pressure":'<path d="M7 36a20 20 0 1 1 34 0zM24 27l11-12m-25 6 4 2m10-15v5m14 8-4 2"/><circle cx="24" cy="27" r="3"/>',
	"motion":'<path d="M4 14h37m-9-8 9 8-9 8M44 34H7m9-8-9 8 9 8"/>',
	"phases":'<path d="M5 8h38v32H5zM5 19q9-5 19 0t19 0M5 31h38M12 35h5m8 0h5m7 0h3"/>',
	"platform":'<path d="M5 12h38v7H5zM9 19v23m30-23v23M10 35h28M5 42h8m22 0h8"/>',
	"beaker":'<path d="M10 7v27q0 4 4 4h20q4 0 4-4V7M7 7h33M11 26h26M32 12h5m-5 6h5"/>',
	"flask":'<path d="M20 5h8v10c1 3 10 6 10 16a14 14 0 0 1-28 0c0-10 9-13 10-16zM18 5h12M13 31q11 5 22 0"/>',
	"tube":'<path d="M18 5h12v29a6 6 0 0 1-12 0zM16 5h16M18 26h12"/>',
	"receiver":'<path d="M18 6h12v9l8 10v12H10V25l8-10zM16 6h16M10 30h28"/>',
	"condenser":'<path d="M5 18h7m24 12h7M12 12l24 12-5 13L7 25zM9 21l24 12M15 12l3-6m12 31-3 6"/>',
	"move":'<path d="M24 7v34M7 24h34m-22-12 5-5 5 5m-5 29-5-5m5 5 5-5M12 19l-5 5 5 5m29-5-5-5m5 5-5 5"/>',
	"connect":'<path d="M19 28l-5 5a8 8 0 0 1-11-11l11-11a8 8 0 0 1 11 0m4 9 5-5a8 8 0 0 1 11 11L34 37a8 8 0 0 1-11 0M18 30l12-12"/>',
	"transfer":'<path d="M7 13h14m-4-4 4 4-4 4M41 35H27m4-4-4 4 4 4M7 21v16h14V21M27 11v16h14V11"/>',
	"play":'<path d="M15 8v32l25-16z"/>',
	"pause":'<path d="M15 8v32h7V8zM28 8v32h7V8z"/>',
	"save":'<path d="M8 5h25l7 7v31H8zM15 5v15h18V5M15 43V30h18v13"/>',
	"reset":'<path d="M9 16h-6V6m0 10A19 19 0 1 1 8 37M3 16l12-9"/>',
	"open":'<path d="M11 22h26v19H11zM17 22V13a8 8 0 0 1 16 0"/>',
	"seal":'<path d="M11 22h26v19H11zM17 22V13a7 7 0 0 1 14 0v9"/>',
	"vacuum":'<path d="M10 12h28v25H10zM24 31V7m-6 6 6-6 6 6"/>',
	"heat":'<path d="M10 38h28M13 33c-7-8 7-10 0-19m11 19c-7-8 7-10 0-19m11 19c-7-8 7-10 0-19"/>',
	"stir":'<path d="M9 13a17 17 0 1 1 0 22m0 0V25m0 10h10M15 22l18 5"/>',
	"trash":'<path d="M8 12h32M15 12l2 28h14l2-28M19 12V7h10v5M21 20v12m6-12v12"/>',
	"molecule":'<circle cx="24" cy="24" r="6"/><circle cx="9" cy="10" r="5"/><circle cx="39" cy="10" r="5"/><circle cx="24" cy="41" r="5"/><path d="M13 14l7 6m15-6-7 6m-4 10v6"/>'
	}
	var svg='<svg xmlns="http://www.w3.org/2000/svg" width="28" height="28" viewBox="0 0 48 48"><g fill="none" stroke="#a9e1ed" stroke-width="2.7" stroke-linecap="round" stroke-linejoin="round">'+str(paths.get(key,""))+'</g></svg>'
	var im=Image.new();im.load_svg_from_string(svg)
	var tex=ImageTexture.create_from_image(im);cache[key]=tex;return tex
