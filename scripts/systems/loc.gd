class_name Loc
extends RefCounted

## Переклад для текстів, які складаються в коді. Готові написи (Label, Button,
## Label3D, підказки) Godot перекладає сам, а склеєні чи відформатовані треба
## пропускати через Loc.t(). У коді мова українська, англійська — в i18n/en.po.

static func t(text: String) -> String:
	if text.is_empty():
		return ""
	return String(TranslationServer.translate(text))

static func english() -> bool:
	return TranslationServer.get_locale().begins_with("en")
