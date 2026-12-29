extends RefCounted
class_name FondoHaptics

static var enabled: bool = true


static func _call_android(method: String, args: Array = []) -> void:
	if not enabled or OS.get_name() != "Android":
		return
	if not Engine.has_singleton("AndroidRuntime"):
		return
	var helper = JavaClassWrapper.wrap("com.stefanensko.fondo.FondoHaptics")
	if helper == null:
		return
	var activity = Engine.get_singleton("AndroidRuntime").getActivity()
	if method == "pulse":
		helper.pulse(activity, int(args[0]), int(args[1]))
	elif method == "doubleTap":
		helper.doubleTap(activity)


static func tap_scoop() -> void:
	_call_android("pulse", [10, 45])


static func tap_launch() -> void:
	_call_android("pulse", [18, 95])


static func tap_gold_or_buy() -> void:
	_call_android("doubleTap")
