# Autoload "Loc": 24 UI languages. Strings live in res://i18n/<code>.json (generated from tools/i18n/*.json).
# Use Loc.t("key") or Loc.t("key", [arg1, arg2]) — %s placeholders are filled in order. Missing keys fall back to English.
extends Node

signal changed

const LANGS := [
	{"code": "th", "name": "ไทย", "en": "Thai", "flag": "th"},
	{"code": "en", "name": "English", "en": "English", "flag": "gb"},
	{"code": "zh-CN", "name": "简体中文", "en": "Chinese (Simplified)", "flag": "cn"},
	{"code": "zh-TW", "name": "繁體中文", "en": "Chinese (Traditional)", "flag": "tw"},
	{"code": "ja", "name": "日本語", "en": "Japanese", "flag": "jp"},
	{"code": "ko", "name": "한국어", "en": "Korean", "flag": "kr"},
	{"code": "vi", "name": "Tiếng Việt", "en": "Vietnamese", "flag": "vn"},
	{"code": "id", "name": "Bahasa Indonesia", "en": "Indonesian", "flag": "id"},
	{"code": "ms", "name": "Bahasa Melayu", "en": "Malay", "flag": "my"},
	{"code": "fil", "name": "Filipino", "en": "Filipino", "flag": "ph"},
	{"code": "hi", "name": "हिन्दी", "en": "Hindi", "flag": "in"},
	{"code": "ar", "name": "العربية", "en": "Arabic", "flag": "sa", "rtl": true},
	{"code": "fr", "name": "Français", "en": "French", "flag": "fr"},
	{"code": "de", "name": "Deutsch", "en": "German", "flag": "de"},
	{"code": "es", "name": "Español", "en": "Spanish", "flag": "es"},
	{"code": "pt-BR", "name": "Português (Brasil)", "en": "Portuguese (Brazil)", "flag": "br"},
	{"code": "it", "name": "Italiano", "en": "Italian", "flag": "it"},
	{"code": "ru", "name": "Русский", "en": "Russian", "flag": "ru"},
	{"code": "nl", "name": "Nederlands", "en": "Dutch", "flag": "nl"},
	{"code": "tr", "name": "Türkçe", "en": "Turkish", "flag": "tr"},
	{"code": "pl", "name": "Polski", "en": "Polish", "flag": "pl"},
	{"code": "sv", "name": "Svenska", "en": "Swedish", "flag": "se"},
	{"code": "uk", "name": "Українська", "en": "Ukrainian", "flag": "ua"},
	{"code": "el", "name": "Ελληνικά", "en": "Greek", "flag": "gr"},
]

var code := "th"
# Font with every script, for places that mix languages (the language picker).
var all_font: FontVariation
var _fonts := {}
var _strings := {}
var _en := {}


func _ready() -> void:
	_fonts = {
		"latin": load("res://assets/fonts/NotoSans-Regular.ttf"),
		"ar": load("res://assets/fonts/NotoSansArabic-Regular.ttf"),
		"hi": load("res://assets/fonts/NotoSansDevanagari-Regular.ttf"),
		"cjk": load("res://assets/fonts/NotoSansCJKsc-Regular.otf"),
	}
	all_font = FontVariation.new()
	all_font.base_font = load("res://assets/fonts/Kanit-Regular.ttf")
	all_font.fallbacks = [_fonts["latin"], _fonts["ar"], _fonts["hi"], _fonts["cjk"]]
	_en = _load("en")
	set_language("th")


func _load(c: String) -> Dictionary:
	var f := FileAccess.open("res://i18n/%s.json" % c, FileAccess.READ)
	if f == null:
		return {}
	var d = JSON.parse_string(f.get_as_text())
	return d if d is Dictionary else {}


func set_language(c: String) -> void:
	if info(c).is_empty():
		c = "en"
	code = c
	_apply_fonts(c)
	_strings = _load(c)
	TranslationServer.set_locale(c.replace("-", "_"))
	changed.emit()


# Kanit covers Thai + Latin + Vietnamese. Extra scripts are added only for the active language,
# because every fallback font raises the line height of all text.
func _apply_fonts(c: String) -> void:
	var fb := [_fonts["latin"]]
	if c == "ar":
		fb.append(_fonts["ar"])
	elif c == "hi":
		fb.append(_fonts["hi"])
	elif c in ["zh-CN", "zh-TW", "ja", "ko"]:
		fb.append(_fonts["cjk"])
	for p in ["res://assets/fonts/Kanit-Regular.ttf", "res://assets/fonts/Kanit-SemiBold.ttf"]:
		var f: FontFile = load(p)
		if f:
			f.fallbacks = fb


func info(c: String = "") -> Dictionary:
	if c == "":
		c = code
	for l in LANGS:
		if l["code"] == c:
			return l
	return {}


func is_rtl() -> bool:
	return bool(info().get("rtl", false))


func flag(c: String) -> Texture2D:
	var l := info(c)
	if l.is_empty():
		return null
	return load("res://assets/flags/%s.svg" % l["flag"])


func t(key: String, args: Array = []) -> String:
	var s: String = _strings.get(key, _en.get(key, key))
	for a in args:
		var i := s.find("%s")
		if i < 0:
			break
		s = s.substr(0, i) + str(a) + s.substr(i + 2)
	return s.replace("%%", "%")
