extends RefCounted
class_name FondoSaveManager

const DEFAULT_PATH := "user://fondo_save_v1.json"


static func save_atomic(state: FondoGameState, path: String = DEFAULT_PATH) -> bool:
	var payload := JSON.stringify(state.to_dict())
	var tmp_path := path + ".tmp"
	var abs_tmp := ProjectSettings.globalize_path(tmp_path)
	var abs_dst := ProjectSettings.globalize_path(path)

	var f := FileAccess.open(tmp_path, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(payload)
	f.flush()
	f.close()

	# Atomic rename so force-closing the app never corrupts progress
	var err := DirAccess.rename_absolute(abs_tmp, abs_dst)
	if err != OK:
		# Fallback: remove destination first if platform rename doesn't overwrite
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(abs_dst)
		err = DirAccess.rename_absolute(abs_tmp, abs_dst)
	return err == OK


static func load_state(state: FondoGameState, path: String = DEFAULT_PATH) -> bool:
	if not FileAccess.file_exists(path):
		return false
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return false
	var parsed = JSON.parse_string(f.get_as_text())
	f.close()
	if typeof(parsed) != TYPE_DICTIONARY:
		return false
	if int(parsed.get("schema_version", 0)) < 1:
		return false
	state.from_dict(parsed)
	return true
