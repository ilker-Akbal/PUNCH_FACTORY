extends SceneTree
## Compile only the city map textures. World art and animations remain full size.
const OUT="res://assets/city_tiles/"

func _initialize():
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	for city in 9:
		for n in 5:
			var src="res://assets/city/land_%d_%d.webp"%[city,n]
			if city==0:
				src="res://assets/circuits/race_%d.png"%n
				if n<=1:src="res://assets/track/circuit.png" if n==1 else "res://assets/track/site.png"
			var bytes=FileAccess.get_file_as_bytes(src)
			var tile=Image.new()
			var status=tile.load_png_from_buffer(bytes) if src.ends_with(".png") else tile.load_webp_from_buffer(bytes)
			if status!=OK or tile.is_empty():
				quit(1)
				return
			var height=roundi(320.0*tile.get_height()/tile.get_width())
			tile.resize(320,height,Image.INTERPOLATE_LANCZOS)
			var name=OUT+"site_%d_%d.webp"%[city,n]
			if tile.save_webp(name,true,.96)!=OK:
				quit(1)
				return
	print("45 map tiles baked from the local workshop and city assets")
	quit(0)
