extends SceneTree
func _initialize():
	var args=OS.get_cmdline_user_args()
	if args.size()!=1:
		quit(1)
		return
	var data=JSON.parse_string(FileAccess.get_file_as_string(args[0]))
	if not data is Dictionary or not data.get("settings") is Dictionary or not data.get("board") is Dictionary:
		quit(1)
		return
	var levels=JSON.parse_string(FileAccess.get_file_as_string("res://data/levels.json"))
	var store=SaveStore.new("user://verify-unused.json",false,false,false,true)
	store.load_profile(levels)
	var board=store._normalize_numbers(data.board)
	var ok=store._sanitize_profile({"settings":data.settings}).settings==data.settings
	if not board.is_empty():
		var n=board.get("level_id")
		ok=ok and n is int and n>=1 and n<=mini(data.completed.size()+1,300) and store._valid_active(board,levels[n-1])
	if ok:print("PF_SNAPSHOT_VALID")
	quit(0 if ok else 1)
