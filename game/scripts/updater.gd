extends Node
class_name FondoUpdater

signal status_changed(text: String)
signal update_available(remote_build: int, download_url: String)
signal download_progress(percent: int)
signal permission_needed(apk_path: String)
signal update_error(reason: String)

var current_build: int = 1
var github_repo: String = "stefanensko/Grain-by-Grain"
var apk_asset_name: String = "fondo.apk"
var auto_download: bool = true

var _api_req: HTTPRequest
var _dl_req: HTTPRequest
var _downloading: bool = false
var _pending_apk_path: String = ""
var _last_pct: int = -1


func _ready() -> void:
	_api_req = HTTPRequest.new()
	_api_req.timeout = 15.0
	add_child(_api_req)
	_api_req.request_completed.connect(_on_api_completed)

	_dl_req = HTTPRequest.new()
	_dl_req.timeout = 120.0
	_dl_req.use_threads = true
	add_child(_dl_req)
	_dl_req.request_completed.connect(_on_download_completed)


func configure(cfg_app: Dictionary) -> void:
	current_build = int(cfg_app.get("build_number", 1))
	github_repo = str(cfg_app.get("github_repo", "stefanensko/Grain-by-Grain"))
	apk_asset_name = str(cfg_app.get("apk_asset_name", "fondo.apk"))


func check_for_updates() -> void:
	var url := "https://api.github.com/repos/%s/releases/latest" % github_repo
	var headers := PackedStringArray([
		"User-Agent: FONDO-Android-Updater",
		"Accept: application/vnd.github+json",
	])
	status_changed.emit(tr("UPD_CHECKING"))
	var err := _api_req.request(url, headers, HTTPClient.METHOD_GET)
	if err != OK:
		update_error.emit("HTTP %d" % err)


static func parse_build_number(tag_name: String) -> int:
	# Accepts "build-2", "v0.1.0-build.2", or bare integer
	var s := tag_name.strip_edges().to_lower()
	var idx := s.rfind("build-")
	if idx >= 0:
		var tail := s.substr(idx + 6)
		if tail.is_valid_int():
			return int(tail)
	idx = s.rfind("build.")
	if idx >= 0:
		var tail := s.substr(idx + 6)
		if tail.is_valid_int():
			return int(tail)
	if s.is_valid_int():
		return int(s)
	return -1


var _checked_fallback: bool = false


func _request_fallback_manifest() -> void:
	_checked_fallback = true
	var url := "https://raw.githubusercontent.com/%s/releases/latest.json" % github_repo
	var headers := PackedStringArray(["User-Agent: FONDO-Android-Updater"])
	var err := _api_req.request(url, headers, HTTPClient.METHOD_GET)
	if err != OK:
		update_error.emit("HTTP %d" % err)


func _on_api_completed(result: int, response_code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if result != HTTPRequest.RESULT_SUCCESS or response_code != 200:
		if not _checked_fallback:
			_request_fallback_manifest()
			return
		if response_code == 404:
			status_changed.emit(tr("UPD_UP_TO_DATE") % current_build)
		else:
			update_error.emit("HTTP %d (%d)" % [response_code, result])
		return

	var json := JSON.new()
	if json.parse(body.get_string_from_utf8()) != OK or typeof(json.data) != TYPE_DICTIONARY:
		update_error.emit("JSON")
		return

	var data: Dictionary = json.data
	var remote_build := -1
	var download_url := ""

	if data.has("build_number") and data.has("apk_url"):
		remote_build = int(data.get("build_number", -1))
		download_url = str(data.get("apk_url", ""))
	else:
		var tag := str(data.get("tag_name", ""))
		remote_build = parse_build_number(tag)
		var assets: Array = data.get("assets", [])
		for a in assets:
			if typeof(a) == TYPE_DICTIONARY and str(a.get("name", "")) == apk_asset_name:
				download_url = str(a.get("browser_download_url", ""))
				break
		if download_url.is_empty():
			for a in assets:
				if typeof(a) == TYPE_DICTIONARY and str(a.get("name", "")).ends_with(".apk"):
					download_url = str(a.get("browser_download_url", ""))
					break

	if download_url.is_empty() and not _checked_fallback:
		_request_fallback_manifest()
		return

	if remote_build <= current_build:
		status_changed.emit(tr("UPD_UP_TO_DATE") % current_build)
		return

	if download_url.is_empty():
		update_error.emit("APK mancante")
		return

	update_available.emit(remote_build, download_url)
	status_changed.emit(tr("UPD_AVAILABLE") % remote_build)
	if auto_download:
		start_download(download_url)


func start_download(download_url: String) -> void:
	var user_path := "user://fondo-update.apk"
	_pending_apk_path = ProjectSettings.globalize_path(user_path)
	if FileAccess.file_exists(user_path):
		DirAccess.remove_absolute(_pending_apk_path)
	_dl_req.download_file = user_path
	_downloading = true
	_last_pct = -1
	var headers := PackedStringArray(["User-Agent: FONDO-Android-Updater"])
	var err := _dl_req.request(download_url, headers, HTTPClient.METHOD_GET)
	if err != OK:
		_downloading = false
		update_error.emit("DL %d" % err)


func _process(_delta: float) -> void:
	if not _downloading:
		return
	var total := _dl_req.get_body_size()
	var got := _dl_req.get_downloaded_bytes()
	var pct := 0
	if total > 0:
		pct = clampi(int(round(100.0 * float(got) / float(total))), 0, 100)
	if pct != _last_pct:
		_last_pct = pct
		download_progress.emit(pct)
		status_changed.emit(tr("UPD_DOWNLOADING") % pct)


func _on_download_completed(result: int, response_code: int, _headers: PackedStringArray, _body: PackedByteArray) -> void:
	_downloading = false
	if result != HTTPRequest.RESULT_SUCCESS or response_code != 200:
		update_error.emit("Download HTTP %d (%d)" % [response_code, result])
		return
	if not FileAccess.file_exists("user://fondo-update.apk"):
		update_error.emit("File mancante")
		return
	trigger_install(_pending_apk_path)


func trigger_install(apk_abs_path: String = "") -> void:
	var path := apk_abs_path if not apk_abs_path.is_empty() else _pending_apk_path
	if path.is_empty():
		return
	if OS.get_name() != "Android":
		status_changed.emit(tr("UPD_INSTALLING"))
		return
	if not Engine.has_singleton("AndroidRuntime"):
		update_error.emit("AndroidRuntime non disponibile")
		return
	var runtime = Engine.get_singleton("AndroidRuntime")
	var activity = runtime.getActivity()
	var helper = JavaClassWrapper.wrap("com.stefanensko.fondo.FondoUpdater")
	if helper == null:
		update_error.emit("FondoUpdater Java non trovato")
		return
	if not helper.canInstall(activity):
		permission_needed.emit(path)
		status_changed.emit(tr("UPD_PERM_NEEDED"))
		helper.openInstallPermissionSettings(activity)
		return
	status_changed.emit(tr("UPD_INSTALLING"))
	helper.installApk(activity, path)
