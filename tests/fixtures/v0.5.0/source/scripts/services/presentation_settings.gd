class_name PresentationSettings
extends RefCounted

static func normalize(value: Dictionary) -> Dictionary:
	var result={"language":"en","sound":true,"haptics":true,"text_size":"normal","high_contrast":false,
		"reduced_motion":false,"effects":"standard","music_volume":0.35,"sfx_volume":0.7}
	if value.get("language") in ["tr","en"]: result.language=value.language
	for key in ["sound","haptics","high_contrast","reduced_motion"]:
		if value.get(key) is bool: result[key]=value[key]
	if value.get("text_size") in ["normal","large"]: result.text_size=value.text_size
	if value.get("effects") in ["standard","low"]: result.effects=value.effects
	for key in ["music_volume","sfx_volume"]:
		if (value.get(key) is float or value.get(key) is int) and is_finite(float(value[key])):
			result[key]=clampf(float(value[key]),0,1)
	return result
