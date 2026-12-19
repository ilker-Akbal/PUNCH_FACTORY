class_name FactoryLocale
extends RefCounted

var language: String = "en"
var strings: Dictionary = {}

func _init() -> void:
	strings = JSON.parse_string(FileAccess.get_file_as_string("res://data/translations.json"))
	strings.merge(JSON.parse_string(FileAccess.get_file_as_string("res://data/mode_translations.json")),true)
	strings.merge(JSON.parse_string(FileAccess.get_file_as_string("res://data/presentation_translations.json")),true)
	strings.merge(JSON.parse_string(FileAccess.get_file_as_string("res://data/phase6_translations.json")),true)
	strings.merge(JSON.parse_string(FileAccess.get_file_as_string("res://data/store_translations.json")),true)
	strings.merge(JSON.parse_string(FileAccess.get_file_as_string("res://data/rc2_translations.json")),true)
	strings.merge(JSON.parse_string(FileAccess.get_file_as_string("res://data/workshop_translations.json")),true)
	strings.merge(JSON.parse_string(FileAccess.get_file_as_string("res://data/track_translations.json")),true)
	for level: Dictionary in JSON.parse_string(FileAccess.get_file_as_string("res://data/levels.json")):
		strings[str(level.title_key)]={"tr":str(level.title_tr),"en":str(level.title_en)}
		strings["objective_%02d"%int(level.id)]={"tr":str(level.objective_tr),"en":str(level.objective_en)}
	for product_id in ["robot","car","rocket","train","plane","sailboat","helicopter","firetruck","crane"]:
		strings["product_"+product_id]=strings[product_id]

func text(key: String, args: Array = []) -> String:
	var entry: Dictionary = strings.get(key, {})
	var value: String = entry.get(language, entry.get("en", key))
	return value % args if not args.is_empty() else value
