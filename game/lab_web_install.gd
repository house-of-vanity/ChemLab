extends VBoxContainer
## Browser-managed, opt-in Android installation; no native APK or automatic prompt.
var install_button:Button
var status:Label
var refresh_time:float=0.
var last_state:String=""

static func browser_state()->String:
	if not OS.has_feature("web"):return "unsupported"
	return str(JavaScriptBridge.eval("typeof window.chemlabInstallState === 'function' ? window.chemlabInstallState() : 'unsupported'"))

func _ready():
	add_theme_constant_override("separation",8)
	install_button=Button.new()
	install_button.custom_minimum_size=Vector2(0,40)
	install_button.pressed.connect(request_install)
	add_child(install_button)
	status=Label.new()
	status.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	status.custom_minimum_size.x=230.
	status.add_theme_font_size_override("font_size",13)
	status.modulate=Color("bacbd1")
	add_child(status)
	update_state()

func _process(delta:float):
	if not get_window().visible:return
	refresh_time+=delta
	if refresh_time<.4:return
	refresh_time=0.
	update_state()

func request_install():
	if not OS.has_feature("web"):return
	# Call the captured browser event synchronously from the actual button.
	JavaScriptBridge.eval("window.chemlabRequestAndroidInstall && window.chemlabRequestAndroidInstall()")
	update_state()

func update_state():
	var state=browser_state()
	if state==last_state:return
	last_state=state
	install_button.visible=state!="android-installed" and state!="unsupported"
	install_button.disabled=state in ["desktop","android-prompting"]
	status.show()
	if state=="desktop":
		install_button.text="Download Desktop Client"
		status.text="Coming soon."
		return
	install_button.text="Add to Android Home Screen"
	match state:
		"android-installed":status.text="Already added to the home screen."
		"android-prompting":status.text="Complete installation in the browser."
		"android-manual":status.text="Open your browser menu and choose Install app or Add to Home screen."
		"android-ready":status.hide()
		"android-waiting":status.hide()
		_:status.text="No installation option for this device."
