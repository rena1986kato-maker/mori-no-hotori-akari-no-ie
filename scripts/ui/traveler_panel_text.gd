extends RefCounted
## Traveler panel text, extracted from main_controller.gd as
## step 8 of the controller split (2027-01-01 review). These are
## the exact lines and button labels _refresh_traveler_panel
## used to build inline: title, greeting, the per-phase status
## line, and the buttons for each phase (welcome / meal /
## decline while waiting, bento while departing, close always).
## The caller resolves the message lookup, group row, phase,
## night count, stay length and bento flag from the traveler
## system and passes them in, and maps each button action back
## to its Callable, so nothing on screen changes.


static func _line(message: Callable, key: String,
		fallback: String) -> String:
	return str(message.call(key, fallback))


static func panel_content(message: Callable, row: Dictionary,
		phase: String, night: int, stay_nights: int,
		bento_given: bool) -> Dictionary:
	var lines: Array[String] = []
	lines.append(_line(message, "panel_title", "旅人：%s")
		% str(row.get("name", "")))
	lines.append(str(row.get("greeting", "")))
	var buttons: Array[Dictionary] = []
	if phase == "waiting":
		lines.append(_line(message, "waiting_status", ""))
		buttons.append({"action": "welcome",
			"label": _line(message, "welcome_button",
				"迎える（%d泊）") % stay_nights,
			"disabled": false})
		buttons.append({"action": "meal",
			"label": _line(message, "meal_button", "食事だけ"),
			"disabled": false})
		buttons.append({"action": "decline",
			"label": _line(message, "decline_button", "見送る"),
			"disabled": false})
	elif phase == "staying":
		lines.append(_line(message, "staying_status",
			"%sは滞在中。") % [str(row.get("name", "")), night,
			stay_nights])
	elif phase == "departing":
		lines.append(_line(message, "departing_status",
			"%sは出発の朝だ。") % str(row.get("name", "")))
		buttons.append({"action": "bento",
			"label": _line(message, "bento_button",
				"弁当を持たせる"),
			"disabled": bento_given})
	buttons.append({"action": "close",
		"label": _line(message, "close_button", "閉じる"),
		"disabled": false})
	return {"lines": lines, "buttons": buttons}
