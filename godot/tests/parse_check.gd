extends SceneTree
## Compile every GDScript in the project and fail if any of them does not compile.
##
## `godot --import` only does a light parse — it misses compile-time errors like a `:=` whose
## right-hand side can't be type-inferred, or a duplicate variable, which then blow up at runtime
## (GDScript::reload) when a scene loads. load()-ing each script forces a full compile, so those
## surface here and fail the build instead of shipping.
##
## Run: godot --headless --path godot -s res://tests/parse_check.gd  (exit 1 on any failure)

const DIRS := ["res://scripts", "res://engine"]


func _gather(dir: String, out: Array) -> void:
	var da := DirAccess.open(dir)
	if da == null:
		return
	da.list_dir_begin()
	var name := da.get_next()
	while name != "":
		var path := dir + "/" + name
		if da.current_is_dir():
			if not name.begins_with("."):
				_gather(path, out)
		elif name.ends_with(".gd"):
			out.append(path)
		name = da.get_next()
	da.list_dir_end()


func _initialize() -> void:
	var scripts: Array = []
	for d in DIRS:
		_gather(d, scripts)
	scripts.sort()
	var failed := 0
	for path in scripts:
		# this file compiles itself, so skip it to avoid loading the running script again
		if path.ends_with("tests/parse_check.gd"):
			continue
		var res = load(path)
		# a script with a parse error still loads as a GDScript; it just cannot be instantiated
		if res == null or not (res is GDScript) or not res.can_instantiate():
			print("FAIL compile: %s" % path)
			failed += 1
	print("parse_check: %d scripts, %d failed" % [scripts.size(), failed])
	if failed:
		print("A GDScript failed to compile — fix the parse/compile errors printed above.")
	quit(1 if failed else 0)
