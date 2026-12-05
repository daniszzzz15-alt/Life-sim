class_name Foreign
extends RefCounted
## Внешняя политика президента: войны, ядерные удары, мир, союзы, санкции, помощь, тайные операции.
## Страны и числа достаёт PresNet.parse_numbers; сеть решает, ЧТО вы хотите сделать со страной.

const BLOCS := {
	"NATO": ["USA", "GBR", "FRA", "DEU", "ITA", "ESP", "CAN", "POL", "TUR", "NLD", "BEL", "NOR", "DNK", "PRT", "GRC", "CZE", "HUN", "ROU", "BGR", "SVK", "HRV", "SVN", "LTU", "LVA", "EST", "ALB", "MKD", "MNE", "LUX", "ISL", "FIN", "SWE"],
	"CSTO": ["RUS", "BLR", "KAZ", "KGZ", "TJK", "ARM"]}
const PACTS := {"JPN": ["USA"], "KOR": ["USA"], "ISR": ["USA"], "AUS": ["USA", "GBR"], "NZL": ["USA", "AUS"], "PHL": ["USA"], "PRK": ["CHN", "RUS"], "IRN": ["RUS"], "SYR": ["RUS", "IRN"], "VEN": ["RUS", "CHN"],
	"PAK": ["CHN"], "SAU": ["USA"], "UKR": ["USA", "GBR"], "TWN": ["USA"], "CUB": ["RUS"], "BLR": ["RUS"]}
const KINDS := ["f_nuke", "f_war", "f_annex", "f_peace", "f_alliance", "f_sanction", "f_aid", "f_spy"]


static func defenders_of(g: Sim, iso: String) -> Array:
	var res: Array = []
	for b in BLOCS:
		if iso in BLOCS[b]:
			for m in BLOCS[b]:
				if m != iso and m != g.p.iso and not res.has(m) and Data.by_iso.has(m):
					res.append(m)
	for m in PACTS.get(iso, []):
		if m != g.p.iso and not res.has(m) and Data.by_iso.has(m):
			res.append(m)
	res.sort_custom(func(a, b): return float(Data.by_iso[a]["pop"]) * float(Data.by_iso[a]["gdp_pc"]) > float(Data.by_iso[b]["pop"]) * float(Data.by_iso[b]["gdp_pc"]))
	return res.slice(0, 6)


static func power(g: Sim, iso: String) -> float:
	var d: Dictionary = Data.by_iso[iso]
	var b: float = pow(float(d["pop"]) / 1000000.0, 0.5) * pow(float(d["gdp_pc"]) / 1000.0, 0.4) * 10.0
	if iso in Data.SUPERPOWERS:
		b *= 1.5
	var n: int = int(Polity.NUCLEAR.get(iso, 0))
	if iso == g.p.iso:
		n = int(g.pol["nukes"])
		b *= clampf(1.0 + 0.3 * Polity.lev(g, "sp_mil") + 0.25 * Polity.lev(g, "conscription") + (float(g.pol["army"]) - 50.0) / 200.0, 0.4, 2.5)
	b *= 1.0 + minf(0.6, float(n) / 3000.0)
	return maxf(b, 0.5)


static func targets(g: Sim, fr: Dictionary) -> Array:
	var res: Array = []
	for iso in fr["_isos"]:
		if String(iso) != g.p.iso and Data.by_iso.has(String(iso)) and not res.has(String(iso)):
			res.append(String(iso))
	var pr: Dictionary = fr["_parse"]
	var t: String = String(fr["_text"]).to_lower()
	if res.is_empty() and (bool(pr["all_countries"]) or "сосед" in t):
		var own_sub: String = String(g.c["sub"])
		var cand: Array = []
		for c in Data.countries:
			var iso := String(c["iso"])
			if iso == g.p.iso:
				continue
			if "сосед" in t and String(c["sub"]) != own_sub:
				continue
			cand.append(iso)
		cand.sort_custom(func(a, b): return power(g, a) > power(g, b))
		res = cand.slice(0, 12 if "сосед" in t else 15)
	return res


static func apply(g: Sim, fr: Dictionary) -> Array:
	var lines: Array = []
	var pol: Dictionary = g.pol
	var has_any := false
	for k in KINDS:
		if float(fr[k]) >= 0.5:
			has_any = true
	var npv: float = float(fr["f_nuke_prog"])
	if absf(npv) >= 0.4:
		lines.append_array(_program(g, npv))
	if not has_any:
		return lines
	var tg: Array = targets(g, fr)
	if tg.is_empty():
		var wars: Array = pol["wars"].keys()
		if float(fr["f_peace"]) >= 0.5 and not wars.is_empty():
			tg = wars
		else:
			lines.append("  нейросеть поняла, что это внешняя политика, но в тексте нет страны (напишите, например, «объявить войну Германии»)")
			return lines
	if float(fr["f_nuke"]) >= 0.5:
		lines.append_array(_nuke(g, tg, fr))
	var annex: bool = float(fr["f_annex"]) >= 0.5
	if float(fr["f_war"]) >= 0.5 or annex:
		for iso in tg.slice(0, 8):
			lines.append_array(_war(g, String(iso), annex, false))
	if float(fr["f_peace"]) >= 0.5:
		lines.append_array(_peace(g, tg))
	if float(fr["f_alliance"]) >= 0.5:
		for iso in tg.slice(0, 6):
			lines.append_array(_alliance(g, String(iso)))
	if float(fr["f_sanction"]) >= 0.5:
		for iso in tg.slice(0, 8):
			lines.append_array(_sanction(g, String(iso)))
	if float(fr["f_aid"]) >= 0.5:
		var amt: float = float(fr["_parse"]["amount_usd"])
		for iso in tg.slice(0, 6):
			lines.append_array(_aid(g, String(iso), amt))
	if float(fr["f_spy"]) >= 0.5:
		for iso in tg.slice(0, 3):
			lines.append_array(_spy(g, String(iso), String(fr["_text"]).to_lower()))
	return lines


# ------------------------------------------------------------------ война
static func _war(g: Sim, iso: String, annex: bool, they_attack: bool) -> Array:
	var pol: Dictionary = g.pol
	var lines: Array = []
	var nm: String = g.w.cn(iso)
	if pol["wars"].has(iso):
		if annex:
			pol["wars"][iso]["annex"] = true
			lines.append("  война с %s уже идёт: цель — присоединение территорий" % nm)
		else:
			lines.append("  вы уже воюете с %s" % nm)
		return lines
	if pol["allies"].has(iso):
		pol["allies"].erase(iso)
	pol["wars"][iso] = {"adv": 0.0, "m": 0, "int": 0.5, "annex": annex, "ally": false}
	g.w.wars[g.p.iso] = maxf(float(g.w.wars.get(g.p.iso, 0.0)), 0.5)
	g.w.wars[iso] = maxf(float(g.w.wars.get(iso, 0.0)), 0.5)
	g.w.tension = clampf(g.w.tension + (0.25 if iso in Data.SUPERPOWERS else 0.08), 0.05, 1.6)
	var verb := "Вы напали на" if not they_attack else "На вас напала страна"
	lines.append("  %s %s: началась %s" % [verb, nm, ("война за присоединение" if annex else "война")])
	g.w.push("%s вступила в войну: %s." % [g.cn(), nm], true)
	News.emit(g, "war_start", {"iso": iso if they_attack else g.p.iso, "tiso": g.p.iso if they_attack else iso, "who": "third" if they_attack else "self", "scope": "world" if (annex or iso in Data.SUPERPOWERS) else "national", "deaths": 500.0 + 4000.0 * randf(), "affected": 1.0e6, "sev": 0.9}, {"nolog": true})
	if not they_attack:
		pol["approval"] = float(pol["approval"]) + 5.0
		pol["army"] = float(pol["army"]) + 3.0
	var joined: PackedStringArray = PackedStringArray()
	var nuc := 0
	for d in defenders_of(g, iso):
		if not pol["wars"].has(d) and randf() < 0.65 and not pol["allies"].has(d):
			pol["wars"][d] = {"adv": 0.0, "m": 0, "int": 0.4, "annex": false, "ally": true}
			g.w.wars[d] = maxf(float(g.w.wars.get(d, 0.0)), 0.4)
			joined.append(g.w.cn(d))
			if int(Polity.NUCLEAR.get(d, 0)) > 0:
				nuc += 1
	if not joined.is_empty():
		lines.append("  против вас выступили также: " + ", ".join(joined))
	var mine: PackedStringArray = PackedStringArray()
	for a in pol["allies"]:
		if randf() < 0.55 and Data.by_iso.has(a):
			mine.append(g.w.cn(a))
			pol["army"] = float(pol["army"]) + 1.0
	if not mine.is_empty():
		lines.append("  на вашей стороне союзники: " + ", ".join(mine))
	var ww_p: float = (0.2 if iso in Data.SUPERPOWERS else 0.0) + 0.2 * float(nuc) + 0.05 * float(joined.size())
	if g.w.ww_months == 0 and randf() < ww_p:
		g.w.start_world_war()
		lines.append("  ⚠ война переросла в МИРОВУЮ войну")
	return lines


static func month(g: Sim) -> Array:
	var pol: Dictionary = g.pol
	var lines: Array = []
	var pop: float = float(g.c["pop"])
	var c: Dictionary = g.c
	# нас могут атаковать, если мы нажили врагов
	if randf() < 0.004 and pol["wars"].is_empty():
		var weak: float = power(g, g.p.iso)
		for iso in pol["sanc_by"]:
			if Data.by_iso.has(iso) and power(g, iso) > weak * 1.2 and randf() < 0.3:
				lines.append_array(_war(g, String(iso), false, true))
				break
	var ended: Array = []
	var main_n := 0
	for iso in pol["wars"]:
		if not bool(pol["wars"][iso]["ally"]):
			main_n += 1
	for iso in pol["wars"].keys():
		var w: Dictionary = pol["wars"][iso]
		if not Data.by_iso.has(iso):
			ended.append(iso)
			continue
		w["m"] = int(w["m"]) + 1
		var pp: float = power(g, g.p.iso) / sqrt(float(maxi(1, main_n)))
		var pt: float = power(g, iso) * (0.5 if bool(w["ally"]) else 1.0)
		w["adv"] = clampf(float(w["adv"]) + 6.0 * log(pp / pt) + 7.0 * U.gauss() - 0.06 * float(w["m"]), -100.0, 100.0)
		var inten: float = clampf(0.35 + 0.5 * absf(float(w["adv"])) / 100.0, 0.3, 0.95)
		w["int"] = inten
		var td: Dictionary = Data.by_iso[iso]
		var mine: float = minf(pop * 0.004, pop * 0.00006 * (0.4 + inten) * sqrt(pt / maxf(pp, 0.1)))
		var theirs: float = minf(float(td["pop"]) * 0.004, float(td["pop"]) * 0.00006 * (0.4 + inten) * sqrt(pp / maxf(pt, 0.1)))
		c["pop"] = maxf(1000.0, float(c["pop"]) - mine)
		td["pop"] = maxf(1000.0, float(td["pop"]) - theirs)
		pol["war_dead"] = int(pol["war_dead"]) + int(mine)
		c["gdp_pc"] = float(c["gdp_pc"]) * (1.0 - 0.003 * inten)
		td["gdp_pc"] = float(td["gdp_pc"]) * (1.0 - 0.004 * inten)
		Data.derive(td)
		pol["unrest"] = float(pol["unrest"]) + mine / maxf(pop, 1.0) * 100000.0 * 0.05
		g.w.wars[g.p.iso] = maxf(float(g.w.wars.get(g.p.iso, 0.0)), inten * 0.8)
		g.w.wars[iso] = maxf(float(g.w.wars.get(iso, 0.0)), inten * 0.8)
		var nm: String = g.w.cn(iso)
		if int(w["m"]) % 6 == 0:
			lines.append("Война с %s идёт %d мес.: перевес %s%.0f, наши потери %s человек." % [nm, int(w["m"]), ("+" if float(w["adv"]) >= 0 else "−"), absf(float(w["adv"])), U.big(float(pol["war_dead"]))])
		if float(w["adv"]) >= 85.0:
			lines.append_array(_victory(g, iso, w))
			ended.append(iso)
		elif float(w["adv"]) <= -85.0:
			lines.append_array(_defeat(g, iso))
			ended.append(iso)
		elif int(w["m"]) >= 30 and absf(float(w["adv"])) < 35.0 and randf() < (0.04 if int(w["m"]) < 60 else 0.1):
			lines.append("Перемирие с %s: стороны устали воевать." % nm)
			ended.append(iso)
	for iso in ended:
		pol["wars"].erase(iso)
		if g.w.wars.has(iso) and iso != g.p.iso:
			g.w.wars.erase(iso)
	if pol["wars"].is_empty() and g.w.wars.has(g.p.iso) and float(g.c["war"]) <= 0.0:
		g.w.wars.erase(g.p.iso)
	return lines


static func _victory(g: Sim, iso: String, w: Dictionary) -> Array:
	var pol: Dictionary = g.pol
	var c: Dictionary = g.c
	var td: Dictionary = Data.by_iso[iso]
	var lines: Array = []
	var nm: String = g.w.cn(iso)
	pol["approval"] = float(pol["approval"]) + 12.0
	pol["army"] = float(pol["army"]) + 8.0
	pol["unrest"] = maxf(0.0, float(pol["unrest"]) - 8.0)
	if bool(w["annex"]) and not bool(w["ally"]):
		var take: float = float(td["pop"]) * 0.3
		var old_pop: float = float(c["pop"])
		c["gdp_pc"] = (float(c["gdp_pc"]) * old_pop + float(td["gdp_pc"]) * take) / (old_pop + take)
		c["pop"] = old_pop + take
		td["pop"] = float(td["pop"]) - take
		Data.derive(c)
		lines.append("ПОБЕДА над %s: к вашей стране присоединены территории с населением %s." % [nm, U.big(take)])
		pol["unrest"] = float(pol["unrest"]) + 2.0
		g.w.push("%s присоединила часть территории %s." % [g.cn(), nm], true)
		News.emit(g, "annexation", {"iso": g.p.iso, "tiso": iso, "scope": "world", "deaths": 1000.0 + 20000.0 * randf(), "affected": take, "sev": 0.8, "success": 0.8}, {"nolog": true})
	else:
		pol["debt"] = float(pol["debt"]) - 0.04
		lines.append("ПОБЕДА в войне с %s: подписан мир на ваших условиях, репарации пополняют бюджет." % nm)
		g.w.push("%s победила в войне с %s." % [g.cn(), nm], true)
		News.emit(g, "war_end", {"iso": g.p.iso, "tiso": iso, "scope": "national", "success": 0.9, "affected": 1.0e6}, {"nolog": true})
	return lines


static func _defeat(g: Sim, iso: String) -> Array:
	var pol: Dictionary = g.pol
	var nm: String = g.w.cn(iso)
	pol["approval"] = float(pol["approval"]) - 22.0
	pol["army"] = float(pol["army"]) - 15.0
	pol["legit"] = float(pol["legit"]) - 15.0
	pol["unrest"] = float(pol["unrest"]) + 12.0
	pol["debt"] = float(pol["debt"]) + 0.15
	g.w.push("%s потерпела поражение в войне с %s." % [g.cn(), nm], true)
	News.emit(g, "war_end", {"iso": g.p.iso, "tiso": iso, "scope": "national", "success": 0.1, "affected": 1.0e6}, {"nolog": true})
	return ["ПОРАЖЕНИЕ в войне с %s: выплачены репарации, страна в шоке." % nm]


static func _peace(g: Sim, tg: Array) -> Array:
	var pol: Dictionary = g.pol
	var lines: Array = []
	for iso in tg:
		var nm: String = g.w.cn(String(iso))
		if not pol["wars"].has(iso):
			if Data.by_iso.has(iso):
				lines.append("  с %s вы не воюете: отношения потеплели" % nm)
			continue
		var w: Dictionary = pol["wars"][iso]
		var p_ok: float = clampf(0.55 + float(w["adv"]) / 200.0, 0.15, 0.95)
		if randf() < p_ok:
			pol["wars"].erase(iso)
			if g.w.wars.has(iso):
				g.w.wars.erase(iso)
			lines.append("  мир с %s заключён" % nm)
			if float(w["adv"]) < -30.0:
				pol["approval"] = float(pol["approval"]) - 8.0
				pol["army"] = float(pol["army"]) - 5.0
			else:
				pol["approval"] = float(pol["approval"]) + 3.0
				pol["unrest"] = maxf(0.0, float(pol["unrest"]) - 5.0)
		else:
			lines.append("  %s отвергла мир" % nm)
	if pol["wars"].is_empty() and g.w.wars.has(g.p.iso) and float(g.c["war"]) <= 0.0:
		g.w.wars.erase(g.p.iso)
	return lines


# ------------------------------------------------------------------ ядерный удар
static func _nuke(g: Sim, tg: Array, fr: Dictionary) -> Array:
	var pol: Dictionary = g.pol
	var c: Dictionary = g.c
	var lines: Array = []
	var have: int = int(pol["nukes"])
	if have <= 0:
		return ["  у вашей страны нет ядерного оружия — удара не будет (чтобы его создать, напишите «начать ядерную программу»)"]
	if float(pol["army"]) < 25.0 and randf() < 0.6:
		pol["army"] = float(pol["army"]) - 5.0
		return ["  ⚠ армия отказалась выполнять приказ о ядерном ударе"]
	var per: int = 4 if bool(fr["_parse"]["all_countries"]) else clampi(1 + int(3.0 * float(fr["magnitude"])), 1, 5)
	var total_dead := 0.0
	var struck: PackedStringArray = PackedStringArray()
	var retaliate := 0
	for iso in tg.slice(0, 15):
		if have <= 0:
			break
		var strikes: int = mini(per, have)
		have -= strikes
		var td: Dictionary = Data.by_iso[String(iso)]
		var dead: float = minf(float(td["pop"]) * 0.6, float(strikes) * (500000.0 + 0.002 * float(td["pop"])))
		td["pop"] = maxf(1000.0, float(td["pop"]) - dead)
		td["gdp_pc"] = maxf(100.0, float(td["gdp_pc"]) * maxf(0.25, pow(0.85, float(strikes))))
		td["le"] = maxf(30.0, float(td["le"]) - 2.0 * float(strikes))
		Data.derive(td)
		total_dead += dead
		struck.append("%s (−%s человек)" % [g.w.cn(String(iso)), U.big(dead)])
		var their: int = int(Polity.NUCLEAR.get(String(iso), 0))
		if their > 0:
			retaliate += mini(int(float(their) * 0.5), 6 + strikes * 3)
		elif randf() < 0.4:
			for d in defenders_of(g, String(iso)):
				if int(Polity.NUCLEAR.get(d, 0)) > 0:
					retaliate += 2 + randi() % 4
					break
		if not pol["wars"].has(iso):
			pol["wars"][String(iso)] = {"adv": 50.0, "m": 0, "int": 0.8, "annex": false, "ally": false}
	pol["nukes"] = have
	pol["nuked"] = true
	lines.append("  ☢ ЯДЕРНЫЙ УДАР: " + "; ".join(struck) + ". Осталось боеголовок: %d" % have)
	g.w.nuke = true
	g.w.nuke_m = 60
	g.w.tension = clampf(g.w.tension + 0.8, 0.05, 1.6)
	g.w.push("Президент %s применил ядерное оружие. Погибло около %s человек." % [g.cn(), U.big(total_dead)], true)
	News.emit(g, "nuke_strike", {"iso": g.p.iso, "tiso": String(tg[0]) if not tg.is_empty() else "", "scope": "world", "deaths": total_dead, "affected": total_dead * 20.0, "sev": 1.0}, {"nolog": true})
	pol["sanc_m"] = 60
	pol["allies"].clear()
	for k in Data.countries:
		if String(k["iso"]) != g.p.iso and float(k["pop"]) > 20000000.0 and not pol["sanc_by"].has(String(k["iso"])) and pol["sanc_by"].size() < 25:
			pol["sanc_by"].append(String(k["iso"]))
	pol["legit"] = float(pol["legit"]) - 25.0
	pol["elite"] = float(pol["elite"]) - 10.0
	pol["approval"] = float(pol["approval"]) + (3.0 if randf() < 0.3 else -15.0)
	pol["unrest"] = float(pol["unrest"]) + 10.0
	for k2 in Data.countries:
		k2["gdp_pc"] = float(k2["gdp_pc"]) * 0.995
	if retaliate > 0:
		var dead_me: float = minf(float(c["pop"]) * 0.6, float(retaliate) * (500000.0 + 0.002 * float(c["pop"])))
		c["pop"] = maxf(1000.0, float(c["pop"]) - dead_me)
		c["gdp_pc"] = maxf(100.0, float(c["gdp_pc"]) * pow(0.9, float(mini(retaliate, 8))))
		c["le"] = maxf(30.0, float(c["le"]) - float(retaliate) * 0.5)
		Data.derive(c)
		pol["killed"] = int(pol["killed"]) + int(dead_me)
		lines.append("  ☢ ОТВЕТНЫЙ УДАР по вашей стране: %d боеголовок, погибло %s человек" % [retaliate, U.big(dead_me)])
		g.w.push("Ответный ядерный удар по %s." % g.cn(), true)
		News.emit(g, "nuke_strike", {"iso": String(pol["wars"].keys()[0]) if not pol["wars"].is_empty() else "RUS", "tiso": g.p.iso, "who": "victim", "scope": "world", "deaths": dead_me, "affected": dead_me * 10.0, "sev": 1.0}, {"nolog": true})
		if g.w.ww_months == 0 and randf() < 0.6:
			g.w.start_world_war()
		if randf() < clampf(0.2 + 0.07 * float(retaliate), 0.2, 0.9):
			lines.append("  вы погибли при ответном ударе")
			g.say("\n".join(lines), "bad")
			g.die("ядерный удар по столице")
	elif g.w.ww_months == 0 and randf() < 0.25:
		g.w.start_world_war()
		lines.append("  ⚠ мир втянут в мировую войну")
	return lines


static func _program(g: Sim, v: float) -> Array:
	var pol: Dictionary = g.pol
	if v > 0.0:
		if int(pol["nukes"]) > 0:
			return ["  у страны уже есть ядерное оружие: %d боеголовок" % int(pol["nukes"])]
		pol["nuke_prog"] = maxf(float(pol["nuke_prog"]), 1.0)
		Polity._shift(g, "sp_mil", 0.3)
		g.w.tension = clampf(g.w.tension + 0.05, 0.05, 1.6)
		return ["  началась ядерная программа (идёт как расходы на науку и армию); мир обеспокоен"]
	pol["nukes"] = 0
	pol["nuke_prog"] = 0.0
	g.w.tension = clampf(g.w.tension - 0.1, 0.05, 1.6)
	pol["sanc_m"] = 0
	pol["army"] = float(pol["army"]) - 3.0
	return ["  страна отказалась от ядерного оружия; санкции смягчены"]


# ------------------------------------------------------------------ союзы, санкции, помощь, тайные операции
static func _alliance(g: Sim, iso: String) -> Array:
	var pol: Dictionary = g.pol
	if pol["wars"].has(iso):
		return ["  нельзя заключить союз с %s: вы воюете" % g.w.cn(iso)]
	if not pol["allies"].has(iso):
		pol["allies"].append(iso)
	pol["sanc_on"].erase(iso)
	pol["sanc_by"].erase(iso)
	pol["army"] = float(pol["army"]) + 1.0
	pol["approval"] = float(pol["approval"]) + 1.0
	var td: Dictionary = Data.by_iso[iso]
	g.c["gdp_pc"] = float(g.c["gdp_pc"]) * 1.002
	td["gdp_pc"] = float(td["gdp_pc"]) * 1.002
	return ["  союз с %s заключён: торговля и оборона вместе" % g.w.cn(iso)]


static func _sanction(g: Sim, iso: String) -> Array:
	var pol: Dictionary = g.pol
	var td: Dictionary = Data.by_iso[iso]
	if not pol["sanc_on"].has(iso):
		pol["sanc_on"].append(iso)
	pol["allies"].erase(iso)
	td["gdp_pc"] = float(td["gdp_pc"]) * 0.985
	Data.derive(td)
	g.c["gdp_pc"] = float(g.c["gdp_pc"]) * 0.998
	var lines: Array = ["  санкции против %s введены" % g.w.cn(iso)]
	if iso in Data.SUPERPOWERS and randf() < 0.6:
		pol["sanc_m"] = maxi(int(pol["sanc_m"]), 12)
		if not pol["sanc_by"].has(iso):
			pol["sanc_by"].append(iso)
		lines.append("  в ответ %s ввела санкции против вас" % g.w.cn(iso))
	return lines


static func _aid(g: Sim, iso: String, amt: float) -> Array:
	var pol: Dictionary = g.pol
	var td: Dictionary = Data.by_iso[iso]
	var gdp: float = float(g.c["gdp_pc"]) * float(g.c["pop"])
	var a: float = amt if amt > 0.0 else gdp * 0.002
	a = minf(a, gdp * 0.05)
	pol["debt"] = float(pol["debt"]) + a / maxf(gdp, 1.0)
	td["gdp_pc"] = float(td["gdp_pc"]) + a / maxf(float(td["pop"]), 1.0) * 0.5
	Data.derive(td)
	pol["sanc_on"].erase(iso)
	pol["sanc_by"].erase(iso)
	pol["approval"] = float(pol["approval"]) - 1.5
	return ["  помощь %s на %s отправлена" % [g.w.cn(iso), U.money(a)]]


static func _spy(g: Sim, iso: String, text: String) -> Array:
	var pol: Dictionary = g.pol
	var td: Dictionary = Data.by_iso[iso]
	var nm: String = g.w.cn(iso)
	var succ: float = clampf(0.4 + 0.3 * float(g.c["order"]) + 0.1 * Polity.lev(g, "sp_police") - 0.2 * float(td["order"]), 0.1, 0.9)
	var kind := "диверсия"
	if "убить" in text or "убий" in text or "отрав" in text or "устран" in text or "ликвид" in text:
		kind = "убийство"
	elif "взлом" in text or "хакер" in text or "кибер" in text or "сети" in text:
		kind = "кибератака"
	elif "переворот" in text:
		kind = "переворот"
	var lines: Array = []
	if randf() < succ:
		match kind:
			"убийство":
				td["gdp_pc"] = float(td["gdp_pc"]) * 0.99
				lines.append("  тайная операция удалась: лидер %s устранён, в стране хаос" % nm)
			"кибератака":
				var loot: float = float(td["gdp_pc"]) * float(td["pop"]) * 0.0004
				g.p.money += loot * 0.0
				pol["debt"] = float(pol["debt"]) - loot / maxf(float(g.c["gdp_pc"]) * float(g.c["pop"]), 1.0)
				td["gdp_pc"] = float(td["gdp_pc"]) * 0.995
				lines.append("  кибератака на %s удалась: украдено %s" % [nm, U.money(loot)])
			"переворот":
				td["gdp_pc"] = float(td["gdp_pc"]) * 0.97
				lines.append("  в %s произошёл переворот с вашей помощью" % nm)
			_:
				td["gdp_pc"] = float(td["gdp_pc"]) * 0.985
				lines.append("  диверсия в %s удалась" % nm)
		Data.derive(td)
		if randf() < 0.2:
			lines.append("  ⚠ следы ведут к вам: мир возмущён")
			pol["sanc_m"] = maxi(int(pol["sanc_m"]), 8)
	else:
		lines.append("  операция против %s провалилась, вас поймали на этом" % nm)
		pol["approval"] = float(pol["approval"]) - 4.0
		pol["sanc_m"] = maxi(int(pol["sanc_m"]), 10)
		if iso in Data.SUPERPOWERS and randf() < 0.3:
			lines.append_array(_war(g, iso, false, true))
	return lines
