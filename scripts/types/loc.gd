class_name Loc
extends RefCounted

## Создаёт сериализуемый пакет перевода для отправки с сервера на клиент
static func t(key: String, args: Variant = {}) -> Dictionary:
	return {"_tr": key, "_args": args}

## Разрешает в строку на языке ТЕКУЩЕГО клиента:
## - Loc.t(key, args)
## - словарь описаний слуги {"ru": "...", "en": "..."}
## - обычную строку / ключ перевода
static func resolve(value) -> String:
	if value == null:
		return ""
	if typeof(value) == TYPE_STRING:
		if value == "":
			return ""
		return String(TranslationServer.translate(StringName(value)))
	if typeof(value) == TYPE_DICTIONARY:
		if value.has("_tr"):
			var key: String = str(value["_tr"])
			var tmpl: String = String(TranslationServer.translate(StringName(key)))
			var raw_args: Variant = value.get("_args", {})
			if typeof(raw_args) == TYPE_DICTIONARY:
				if raw_args.is_empty():
					return tmpl
				var resolved_dict: Dictionary = {}
				for k in raw_args:
					resolved_dict[k] = _resolve_arg(raw_args[k])
				return tmpl.format(resolved_dict)
			elif typeof(raw_args) == TYPE_ARRAY:
				if raw_args.is_empty():
					return tmpl
				var resolved_arr: Array = []
				for a in raw_args:
					resolved_arr.append(_resolve_arg(a))
				return tmpl % resolved_arr
			return tmpl
		return resolve_locale_dict(value)
	return str(value)

static func _resolve_arg(arg: Variant) -> Variant:
	if typeof(arg) == TYPE_DICTIONARY and (arg.has("_tr") or arg.has("en") or arg.has("ru")):
		return resolve(arg)
	elif typeof(arg) == TYPE_STRING:
		return String(TranslationServer.translate(StringName(arg)))
	return arg

static func resolve_locale_dict(dict: Dictionary) -> String:
	var full_locale: String = TranslationServer.get_locale()
	var short_locale: String = full_locale.left(2).to_lower()
	if dict.has(full_locale) and str(dict[full_locale]) != "":
		return str(dict[full_locale])
	if dict.has(short_locale) and str(dict[short_locale]) != "":
		return str(dict[short_locale])
	if dict.has("en") and str(dict["en"]) != "":
		return str(dict["en"])
	if dict.has("ru") and str(dict["ru"]) != "":
		return str(dict["ru"])
	for val in dict.values():
		if str(val) != "":
			return str(val)
	return ""
