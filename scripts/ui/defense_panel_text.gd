extends RefCounted
## Defence panel text, extracted from main_controller.gd as step 5
## of the controller split (2027-01-01 review). These are the exact
## lines _refresh_defense_panel used to build inline: the title,
## the raid state line (OFF / omen / still far off), one line per
## defence element, the broken-fence note and the total. The
## caller resolves the message lookup, raid state, defence context
## and breakdown from their systems and passes them in, so nothing
## on screen changes. Buttons stay in the controller.


static func _line(message: Callable, key: String,
		fallback: String) -> String:
	return str(message.call(key, fallback))


static func panel_lines(message: Callable, raid_enabled: bool,
		state: Dictionary, context: Dictionary,
		breakdown: Dictionary) -> Array[String]:
	var lines: Array[String] = []
	lines.append(_line(message, "panel_title", "備え（防衛値）"))
	if not raid_enabled:
		lines.append(_line(message, "panel_off",
			"襲撃はOFFになっている。"))
	elif int(state.get("omen_for_day", -1)) \
			== int(state.get("next_day", -2)) \
			and int(state.get("next_day", -1)) >= 0:
		lines.append(_line(message, "panel_omen",
			"今夜、脅威度%dの襲撃が来そうだ。")
			% int(state.get("threat", 1)))
	else:
		lines.append(_line(message, "panel_next",
			"次の襲撃はまだ先のようだ。"))
	if int(context["fence_count"]) > 0:
		lines.append(_line(message,
			"panel_fence_enclosed" if bool(context["fence_enclosed"])
			else "panel_fence_partial", "柵がある。"))
	else:
		lines.append(_line(message, "panel_fence_none", "柵がない。"))
	if bool(context["campfire_present"]):
		lines.append(_line(message,
			"panel_campfire" if float(breakdown["campfire"]) > 0.0
			else "panel_campfire_short", "焚き火。"))
	else:
		lines.append(_line(message, "panel_campfire_none",
			"焚き火がない。"))
	if int(context["ward_lamp_count"]) > 0:
		lines.append(_line(message, "panel_ward_lamp",
			"魔除けの灯り%d基：+%.1f")
			% [int(context["ward_lamp_count"]),
				float(breakdown["ward_lamp"])])
	else:
		lines.append(_line(message, "panel_ward_lamp_none",
			"魔除けの灯りがない。"))
	lines.append(_line(message,
		"panel_watchtower" if bool(context["watchtower_present"])
		else "panel_watchtower_none", "見張り台。"))
	lines.append(_line(message, "panel_residents",
		"住人%d人：+%.1f") % [int(context["residents"]),
		float(breakdown["people"])])
	if bool(context["dog_present"]):
		lines.append(_line(message, "panel_dog", "犬：+1.0"))
	if bool(context["solo_path"]):
		lines.append(_line(message, "panel_solo",
			"一人の道：設備の防衛値×1.5"))
	var broken_count: int = (state.get("broken_fences", []) as Array).size()
	if broken_count > 0:
		lines.append(_line(message, "panel_broken",
			"壊れた柵が%dか所ある。") % broken_count)
	lines.append(_line(message, "panel_total", "防衛値の合計：%.1f")
		% float(breakdown["total"]))
	return lines
