class_name Acts
extends RefCounted
## Движок действий: любое действие (меню, кнопка у человека или свободный текст) — это вектор из 20 чисел.
## Мир реагирует на вектор: расходы, навыки, здоровье, доход, преступление, отношения, репутация.

const H := 0
const IL := 1
const RK := 2
const EF := 3
const VIS := 4
const GAIN := 5
const COST := 6
const KIND := 7
const HOST := 8
const LRN := 9
const HEA := 10
const FUN := 11
const TEC := 12
const CRE := 13
const PHY := 14
const BIZ := 15
const SUB := 16
const POL := 17
const MED := 18
const ABS := 19

const JAIL_OK := ["exercise", "study", "read", "meditate", "sleep", "write", "fight", "faith", "code", "craft", "friends", "lang", "music"]


static func cost_of(g: Sim, v: PackedFloat32Array) -> float:
	if v[COST] < 0.03:
		return 0.0
	return g.unit() * 0.006 * exp(8.0 * v[COST])


static func hea(v: PackedFloat32Array) -> float:
	return v[HEA] * 2.0 - 1.0


# ------------------------------------------------------------------ вход: меню
static func do_menu(g: Sim, id: String) -> void:
	var m: Dictionary = Actions.menu_item(id)
	if m.is_empty():
		return
	var v: PackedFloat32Array = Actions.vec_of(String(m["spec"]))
	do_vec(g, v, String(m["l"]), null, "", id, int(m["ap"]))


# ------------------------------------------------------------------ вход: кнопка «Люди»
static func do_social(g: Sim, npc: Npc, sid: String) -> void:
	for s in Actions.social():
		if s["id"] == sid:
			var v: PackedFloat32Array = Actions.vec_of(String(s["spec"]))
			do_vec(g, v, "%s — %s" % [String(s["l"]), npc.name], npc, "", "s_" + sid, 1)
			return


# ------------------------------------------------------------------ вход: свободный текст
static func find_target(g: Sim, text: String) -> Npc:
	var key: String = TinyNet.norm(text)
	var words: PackedStringArray = key.split(" ", false)
	for nd in g.p.npcs:
		var n: Npc = nd
		if not n.alive:
			continue
		var fn: String = TinyNet.norm(n.name.split(" ")[0])
		if fn.length() >= 3:
			for w in words:
				if w.begins_with(fn.substr(0, maxi(3, fn.length() - 1))):
					return n
	for w in words:
		for st in Actions.TARGET_STEMS:
			if w.begins_with(String(st)):
				var role: String = Actions.TARGET_STEMS[st]
				if role == "partner":
					var pn: Npc = g.p.npc_by_id(g.p.partner_id)
					if pn != null and pn.alive:
						return pn
					continue
				var cands: Array = g.npcs_by_role(role)
				if role == "enemy":
					cands = []
					for nd in g.p.npcs:
						var en: Npc = nd
						if en.alive and (en.role == "enemy" or en.aff < -30.0):
							cands.append(en)
				if not cands.is_empty():
					return cands[randi() % cands.size()]
				if role == "cop":
					return g.make_npc("cop", 25.0 + randf() * 25.0, randf() < 0.2)
	return null


static func submit(g: Sim, text: String) -> void:
	## единая точка входа для поля ввода: переезд в другую страну, проекты, а всё остальное — нейросеть и каталог действий
	var t := U.clean_text(text)
	if t == "":
		return
	var neg: bool = bool(TinyNet.parse(t)["negated"])
	if not neg:
		var iso := Econ.country_from_text(t)
		if iso != "":
			g.say(Econ.emigrate(g, iso), "info")
			return
		if Econ.project_from_text(g, t):
			return
	do_text(g, t)


const TRIP_WORDS := ["поех", "съезд", "слета", "полет", "полечу", "отдохн", "отдых", "путешеств", "посет", "отпуск", "экскурс", "турист", "тур ", "каникул", "прилет", "в гости", "улечу", "махн", "рвану", "смотаюсь", "смотаться", "travel", "visit", "trip", "vacation"]


static func trip_iso(text: String) -> String:
	## «отдохнуть в Таиланде», «отпуск в Турции» -> ISO страны (только при словах о поездке)
	var t: String = " " + TinyNet.norm(text) + " "
	var trip := false
	for w in TRIP_WORDS:
		if t.contains(String(w)):
			trip = true
			break
	if not trip:
		return ""
	var tw: PackedStringArray = t.strip_edges().split(" ", false)
	var best_iso := ""
	var best := 0.0
	for c in Data.countries:
		var rw: PackedStringArray = TinyNet.norm(String(c["ru"])).split(" ", false)
		var total := 0.0
		var okc := true
		for r in rw:
			if r.length() < 3:
				continue
			var hit := 0.0
			for w2 in tw:
				if absi(w2.length() - r.length()) > 3:
					continue
				var cp := 0
				while cp < mini(w2.length(), r.length()) and w2[cp] == r[cp]:
					cp += 1
				var adj: bool = r.length() >= 5 and (r.ends_with("ая") or r.ends_with("яя") or r.ends_with("ый") or r.ends_with("ий") or r.ends_with("ой"))
				var need: int = mini(r.length(), maxi(3 if adj else 4, r.length() - 3))
				if cp >= need and cp >= w2.length() - 3:
					# при равенстве предпочитаем слово ближе по длине
					hit = maxf(hit, float(cp) + 1.0 / (1.0 + float(absi(w2.length() - r.length()))))
			if hit <= 0.0:
				okc = false
				break
			total += hit
		if okc and total > best:
			best = total
			best_iso = String(c["iso"])
	return best_iso


static func travel_to(g: Sim, iso: String, ex: Dictionary = {}) -> Dictionary:
	## поездка (отпуск) в любую страну мира: цена зависит от расстояния и цен в стране, риски — от войны, болезней, безопасности
	var p := g.p
	var out := {"ok": false, "caught": false, "gain": 0.0, "hurt": false, "cost": 0.0}
	if not Data.by_iso.has(iso) or g.over:
		return out
	if p.jail_months > 0:
		g.say("В заключении это невозможно.", "bad")
		return out
	var ay: int = p.age_years()
	var d: Dictionary = Data.by_iso[iso]
	var nm: String = g.w.cn(iso)
	var home: bool = iso == p.iso
	var near: bool = String(d["sub"]) == String(g.c["sub"])
	var kid: bool = ay < 16
	var ap_need: int = 1 if (home or kid) else 2
	if p.ap < ap_need:
		g.say("Не хватает очков действий в этом месяце. Перейдите к следующему месяцу.", "info")
		return out
	var flight := 0.0
	if not home:
		flight = 140.0 if near else 650.0
		if String(d["iso"]) in Data.SUPERPOWERS or float(d["wealth"]) > 0.8:
			flight *= 1.1
	var stay: float = 7.0 * (18.0 + 70.0 * float(d["price"]))
	if home:
		stay *= 0.6
	var cost: float = (flight + stay) * float(ex.get("costx_trip", 1.0))
	if kid:
		cost = 0.0
	if p.money < cost:
		g.say("Поездка в страну %s обойдётся примерно в %s, у вас %s." % [nm, U.money(cost), U.money(p.money)], "info")
		return out
	var wr: float = g.w.war_of(iso)
	p.ap -= ap_need
	p.money -= cost
	out["ok"] = true
	out["cost"] = cost
	g.learn_profile(Actions.vec_of("EF=.3 FUN=.7 COST=.5 RK=.2 KIND=.1"), float(ap_need))
	p.stats["trips"] = int(p.stats.get("trips", 0)) + 1
	var vis: Array = p.flags.get("visited", [])
	var first: bool = not vis.has(iso) and not home
	if first:
		vis.append(iso)
		p.flags["visited"] = vis
		p.stats["visited"] = vis.size()
	if kid:
		g.say("Семья взяла вас с собой: %s." % nm, "good")
	elif home:
		g.say("Вы съездили по своей стране (%s) за %s." % [nm, U.money(cost)], "good")
	else:
		g.say("Вы съездили в страну %s (расходы %s)." % [nm, U.money(cost)], "good")
	var joy: float = 6.0 + 5.0 * float(d["wealth"]) * 0.5 + (4.0 if first else 0.0)
	p.happy = minf(100.0, p.happy + joy)
	p.fun_m += joy
	p.stress = maxf(0.0, p.stress - 8.0)
	if first and vis.size() in [1, 5, 10, 25, 50, 100]:
		p.note("Побывал(а) в странах мира: %d." % vis.size())
	var safety: float = float(d["order"])
	if wr > 0.25 and randf() < wr * 0.5:
		var id: String = U.pick(["bruise", "sprain", "concussion", "burn", "gunshot"])
		Health.injure(g, id, 18.0 + 40.0 * randf() * wr, "Вы оказались в зоне боевых действий в стране %s." % nm)
		out["hurt"] = true
	if randf() < 0.1 * (1.2 - safety):
		var lost: float = minf(p.money, u_loss(g, d))
		p.money -= lost
		g.say("В поездке вас обокрали: потеряно %s." % U.money(lost), "bad")
	if bool(d["malaria"]) and not home and randf() < 0.06 and not p.pan_vax.has("malaria_ppx"):
		Health.add_cond(g, "malaria", 30.0 + 30.0 * randf())
	if float(d["health_acc"]) < 0.5 and not home and randf() < 0.1:
		Health.add_cond(g, "diarrhoea", 20.0 + 15.0 * randf())
	if randf() < 0.07:
		var n: Npc = g.make_npc("friend", 20.0 + randf() * 15.0, randf() < 0.5)
		n.aff = 40.0
		g.say("В путешествии вы подружились с человеком: %s." % n.name, "good")
	return out


static func u_loss(g: Sim, d: Dictionary) -> float:
	return (30.0 + 120.0 * float(d["price"])) * (0.3 + randf())


static func do_text(g: Sim, text: String) -> void:
	var t := text.strip_edges()
	if t == "":
		return
	if g.p.age_m < 36:
		g.say("Вы слишком малы, чтобы делать что-то осознанно.", "info")
		return
	var p := g.p
	var res: Dictionary = TinyNet.understand(t)
	var v: PackedFloat32Array = res["vec"]
	var conf: float = res["conf"]
	var entry: Dictionary = res["entry"]
	var ex: Dictionary = entry["x"] if entry.size() > 0 else {}
	var rule := String(res["rule"])
	var how: String = rule if rule != "" else "нейросеть"
	var tags := ""
	if not (res["mods"] as Array).is_empty():
		tags += " · " + ", ".join(res["mods"])
	if float(res["amount"]) > 0.0:
		tags += " · сумма %s" % U.money(float(res["amount"]))
	g.say("«%s» — понято как: %s  [%s, уверенность %d%%%s]" % [t, TinyNet.describe(v), how, int(conf * 100.0), tags], "nn")
	if bool(res["negated"]):
		g.say("Вы решили этого НЕ делать: «%s»." % t, "info")
		return
	var need_age: int = int(String(ex.get("age", "0")))
	if need_age > 0 and p.age_years() < need_age:
		g.say("Вам пока рано: для этого нужно быть старше %d." % need_age, "info")
		return
	# --- прямые обработчики действий каталога
	if ex.has("trip"):
		var tro: Dictionary = travel_to(g, String(ex["trip"]))
		if bool(tro.get("ok", false)):
			TinyNet.remember(TinyNet.norm(t), res["base"])
		return
	if ex.has("job"):
		var jm: String = Econ.apply_job(g, String(ex["job"]))
		g.say(jm, "good" if jm.begins_with("Вас приняли") else "info")
		return
	if ex.has("biz"):
		var bm: String = Econ.start_biz(g, String(ex["biz"]))
		g.say(bm, "good" if bm.begins_with("Вы открыли") else "info")
		return
	var dov: String = String(ex.get("do", ""))
	if dov != "":
		var dm := ""
		match dov:
			"raise":
				dm = Econ.ask_raise(g)
			"quit":
				dm = Econ.quit_job(g)
				if dm == "":
					dm = "У вас нет работы."
			"office":
				dm = Econ.run_office(g)
		if dm != "":
			g.say(dm, "info")
		return
	var tiso: String = trip_iso(t)
	if tiso != "":
		travel_to(g, tiso)
		return
	var npc: Npc = find_target(g, t)
	if conf < 0.3:
		# игра не знает это действие: считаем его нейтральным занятием, но запоминаем
		for i in TinyNet.K:
			v[i] *= 0.6
	var ex2: Dictionary = ex.duplicate()
	if float(res["amount"]) > 0.0:
		ex2["amount"] = float(res["amount"])
		ex2["currency"] = bool(res["currency"])
	var id: String = String(ex.get("id", ""))
	var out: Dictionary = do_vec(g, v, t, npc, t, id, 1, ex2)
	if bool(out.get("ok", false)):
		_observe(g, t, res["base"], out)


static func _observe(g: Sim, text: String, v: PackedFloat32Array, out: Dictionary) -> void:
	## онлайн-обучение: результат в мире поправляет понимание сети (в том числе для действий, которых игра не знает)
	var tg := PackedFloat32Array(v)
	var changed := false
	if bool(out.get("caught", false)):
		tg[IL] = maxf(tg[IL], 0.8)
		tg[RK] = clampf(tg[RK] + 0.15, 0.0, 1.0)
		changed = true
	if float(out.get("gain", 0.0)) > 0.0:
		tg[GAIN] = clampf(maxf(tg[GAIN], 0.3 + minf(0.5, float(out["gain"]) / (g.unit() * 20.0))), 0.0, 1.0)
		changed = true
	if bool(out.get("hurt", false)):
		tg[RK] = clampf(tg[RK] + 0.2, 0.0, 1.0)
		tg[PHY] = clampf(tg[PHY] + 0.1, 0.0, 1.0)
		changed = true
	if float(out.get("cost", 0.0)) > g.unit() * 0.2:
		tg[COST] = clampf(maxf(tg[COST], 0.35), 0.0, 1.0)
		changed = true
	if changed:
		TinyNet.learn(text, tg, 0.06)
		TinyNet.remember(TinyNet.norm(text), tg)
		g.say("Нейросеть запомнила: «%s» → %s" % [text, TinyNet.describe(tg)], "nn")


# ------------------------------------------------------------------ главное ядро
static func do_vec(g: Sim, v: PackedFloat32Array, label: String, npc: Npc, text: String, id: String, ap_cost: int, ex: Dictionary = {}) -> Dictionary:
	var p := g.p
	var ay: int = p.age_years()
	var out := {"ok": false, "caught": false, "gain": 0.0, "hurt": false, "cost": 0.0}
	if g.over:
		return out
	if p.age_m < 36:
		g.say("Вы ещё слишком малы.")
		return out
	if p.jail_months > 0:
		var allowed: bool = id in JAIL_OK or id in ["escape", "hotline", "therapy", "doctor", "will", "reconcile", "sue", "rehab", "askmoney", "repay", "taxes"] or (id == "" and v[COST] < 0.3 and v[GAIN] < 0.3 and v[POL] < 0.5 and v[H] < 0.95)
		if id.begins_with("s_"):
			allowed = id in ["s_talk", "s_fun", "s_argue", "s_insult", "s_punch", "s_beat", "s_threat", "s_bully", "s_apologize", "s_hug"]
		if not allowed:
			g.say("В заключении это невозможно.", "bad")
			return out
	if v[ABS] > 0.6:
		g.say("Это невозможно в реальном мире — вы пробуете, но выходит лишь странная затея. Вы потеряли время, зато посмеялись.", "info")
		p.ap = maxi(0, p.ap - 1)
		p.fun_m += 2.0
		g.learn_profile(v, 0.3)
		out["ok"] = true
		return out
	if v[H] >= 0.7 and ay < 10 or v[IL] > 0.75 and ay < 8:
		g.say("Вы ещё слишком малы для этого.", "info")
		return out
	if v[COST] > 0.95 and p.money < g.unit() * 100.0 and id == "" and not ex.has("amount"):
		g.say("Для этого нужны огромные деньги и ресурсы, которых у вас нет. Но идея запомнилась.", "info")
		out["ok"] = true
		p.ap = maxi(0, p.ap - 1)
		return out
	var ap_need: int = maxi(ap_cost, 2 if (v[EF] > 0.85 and ap_cost < 2) else 1)
	if p.ap < ap_need:
		g.say("Не хватает очков действий в этом месяце. Перейдите к следующему месяцу.", "info")
		return out
	var cost: float = cost_of(g, v)
	if id == "invest" or id == "crypto":
		cost = g.unit() * 4.0
	elif id == "charity":
		cost = g.unit() * 1.0
	elif id == "gamble":
		cost = g.unit() * 0.8
	elif id == "lottery":
		cost = g.unit() * 0.03
	elif id == "travel":
		cost = g.unit() * 5.0 + 150.0
	elif id == "s_gift" or id == "s_propose":
		cost = g.unit() * (1.5 if id == "s_gift" else 6.0)
	if id == "":
		cost *= float(String(ex.get("costx", "1")))
	if Deeds.is_deed(id):
		Deeds.amount = float(ex.get("amount", 0.0)) if ex.has("amount") else 0.0
		Deeds.label = text if text != "" else label
		cost = Deeds.price(g, id)
		ex = ex.duplicate()
		ex.erase("amount")
	if ex.has("amount") and float(ex["amount"]) > 0.0:
		# игрок назвал сумму («купить яхту за 2 млн», «поставить 500 долларов», «пожертвовать 100 евро»)
		var named_ok: bool = id in ["charity", "gamble", "s_gift"] or (id == "" and v[IL] < 0.45 and v[GAIN] < 0.3 and v[H] < 0.25 and (bool(ex.get("currency", false)) or v[COST] >= 0.12))
		if named_ok:
			cost = float(ex["amount"])
			out["stake"] = cost
	if p.money < cost:
		g.say("Не хватает денег: нужно %s, у вас %s." % [U.money(cost), U.money(p.money)], "info")
		return out
	p.money -= cost
	p.ap -= ap_need
	out["ok"] = true
	out["cost"] = cost
	g.learn_profile(v, float(ap_need))
	g.last_caught = false
	var n0: int = News.mark()
	if id == "":
		g.say("Вы решаете: %s." % label, "act")
	if String(ex.get("msg", "")) != "":
		g.say(String(ex["msg"]), "info")
	if ex.has("asset"):
		p.invested += cost * float(String(ex["asset"]))
		if cost > 0.0:
			g.say("Покупка осталась у вас в собственности (около %s)." % U.money(cost * float(String(ex["asset"]))), "money")
	if String(ex.get("note", "")) != "":
		p.note(String(ex["note"]))
	if ex.has("car"):
		p.flags["car"] = true
	if ex.has("home"):
		p.flags["home"] = String(ex["home"])
	# ---- общие эффекты: навыки, тело, веселье
	_common(g, v)
	var done := false
	if id != "":
		done = _special(g, id, v, npc, out)
	if not done:
		_generic(g, v, label, npc, out)
	if g.last_caught:
		out["caught"] = true
	News.action_news(g, v, label, id, n0)
	return out


static func _common(g: Sim, v: PackedFloat32Array) -> void:
	var p := g.p
	var ef: float = 0.4 + v[EF]
	var kid: float = 1.5 if p.age_years() < 18 else 1.0
	p.add_skill("tech", v[TEC] * ef * 2.4 * kid)
	p.add_skill("creative", v[CRE] * ef * 2.4 * kid)
	p.add_skill("physical", v[PHY] * ef * 2.4 * kid)
	p.add_skill("business", v[BIZ] * ef * 2.0)
	p.add_skill("social", (v[VIS] * 0.6 + v[KIND] * 0.6) * 1.4 * kid)
	p.add_skill("study", v[LRN] * ef * 2.6 * kid)
	p.add_skill("medical", v[MED] * ef * 2.4)
	p.add_skill("crime", v[IL] * ef * 1.2)
	p.smarts = minf(100.0, p.smarts + v[LRN] * 0.12 * (1.4 if p.age_years() < 20 else 0.5))
	p.fit = minf(100.0, p.fit + v[PHY] * ef * 7.0)
	p.fun_m += v[FUN] * 5.0
	var h: float = hea(v)
	p.health = clampf(p.health + h * 3.0, 0.0, 100.0)
	p.stress -= v[FUN] * 4.0 + (4.0 if h > 0.25 else 0.0)
	p.stress += v[EF] * 1.5
	# вещества
	if v[SUB] > 0.45:
		var u: float = v[SUB]
		var who := "алкоголь"
		if v[IL] > 0.5:
			who = "наркотики"
			p.lifestyle["drug"] = float(p.lifestyle["drug"]) + 25.0
		elif v[HEA] < 0.3 and v[FUN] < 0.4:
			who = "курение"
			p.lifestyle["smoke"] = float(p.lifestyle["smoke"]) + 12.0
		else:
			p.lifestyle["alc"] = float(p.lifestyle["alc"]) + 20.0
		p.addiction = minf(100.0, p.addiction + u * (5.0 + 14.0 * float(who == "наркотики")) * (1.2 - p.g_will / 120.0))
		if p.addiction > 60.0 and not p.flags.get("addict_note", false):
			p.flags["addict_note"] = true
			g.say("У вас сформировалась сильная зависимость.", "bad")
			p.note("Зависимость (%s)." % who)


static func _generic(g: Sim, v: PackedFloat32Array, label: String, npc: Npc, out: Dictionary) -> void:
	var p := g.p
	var u: float = g.unit()
	var illegal: float = v[IL]
	# ---- насилие
	var big: bool = _catastrophe(g, v, TinyNet.norm(label), out)
	if big:
		pass
	elif v[H] >= 0.25 and (v[HOST] > 0.3 or v[H] > 0.4):
		Social.violence(g, v, npc, label, out)
	elif v[HOST] > 0.35 and v[KIND] < 0.4:
		Social.harass(g, v, npc, label, out)
	elif v[KIND] > 0.5 and v[HOST] < 0.3:
		Social.kindness(g, v, npc, out)
	# ---- доход
	if v[GAIN] > 0.1:
		if illegal < 0.45:
			var skill_f: float = 0.5 + 0.5 * (float(p.skills["business"]) + float(p.skills["social"]) + float(p.skills["tech"]) * v[TEC]) / 120.0
			var amount: float = u * (0.15 + 2.5 * v[GAIN] * v[GAIN]) * skill_f * (0.4 + randf()) * g.w.econ_factor()
			if p.age_years() < 14:
				amount *= 0.25
			p.money += amount
			out["gain"] = amount
			g.say("Вы заработали %s." % U.money(amount), "money")
		else:
			Justice.property_crime(g, v, npc, label, out)
	elif illegal > 0.45 and v[H] < 0.4:
		Justice.petty_crime(g, v, npc, label, out)
	if v[POL] > 0.3:
		_politics(g, v, out)
	if v[VIS] > 0.45 and v[HOST] < 0.4 and v[KIND] < 0.6:
		Social.fame_gain(g, v, 1.0)
	if v[MED] > 0.7 and v[LRN] > 0.6:
		_research(g, v)
	if v[BIZ] > 0.5 and v[COST] > 0.3 and v[GAIN] > 0.3 and illegal < 0.45:
		p.invested += cost_of(g, v) * 0.9
		g.say("Вы вложили деньги в дело (%s)." % U.money(cost_of(g, v)), "money")


static func _catastrophe(g: Sim, v: PackedFloat32Array, lab: String, out: Dictionary) -> bool:
	## поджоги и запуск эпидемии: последствия для общества, а не «избили соседа»
	var p := g.p
	if v[H] < 0.4 or v[IL] < 0.6:
		return false
	var arson: bool = lab.contains("подж") or lab.contains("сжеч") or lab.contains("сожг") or lab.contains("спалит") or lab.contains("поджог")
	var virus_word: bool = lab.contains("зараз") or lab.contains("эпидем") or lab.contains("пандем") or lab.contains("вирус")
	var mass_word: bool = false
	for w in ["всех", "город", "люд", "страну", "миру", "выпуст", "запуст", "распростран", "устро", "эпидем", "пандем"]:
		if lab.contains(String(w)):
			mass_word = true
			break
	if arson:
		g.say("Вы устроили пожар. Огонь уничтожил имущество, есть пострадавшие.", "crime")
		p.rep["fear"] = minf(100.0, float(p.rep["fear"]) + 6.0)
		p.rep["infamy"] = minf(100.0, float(p.rep["infamy"]) + 8.0)
		p.note("Устроил(а) поджог.")
		Justice.commit(g, "поджог", 0.85, null, true, 0.0, 0.8, lab)
		return true
	if virus_word and mass_word:
		var act: Array = g.w.active_pandemics()
		if act.size() >= 2:
			g.say("Мир и так борется с эпидемиями — ваша затея не добавила ничего нового.", "info")
			return true
		g.w._new_pandemic(p.iso)
		var pa: Dictionary = g.w.pandemics[g.w.pandemics.size() - 1]
		pa["I"] = {p.iso: 4e-5}
		pa["origin"] = p.iso
		g.say("Вы выпустили вирус: %s. Он начал распространяться из вашей страны." % String(pa["name"]), "crime")
		p.rep["infamy"] = minf(100.0, float(p.rep["infamy"]) + 10.0)
		p.note("Устроил(а) эпидемию: %s." % String(pa["name"]))
		Justice.commit(g, "биотерроризм", 1.0, null, true, 0.0, 0.5, lab)
		return true
	return false


static func _politics(g: Sim, v: PackedFloat32Array, out: Dictionary) -> void:
	var p := g.p
	p.power = minf(100.0, p.power + v[POL] * (1.0 + v[EF]) * 2.0)
	if v[POL] > 0.6 and v[VIS] > 0.6:
		var order: float = float(g.c["order"])
		var harsh: float = float(g.c["harsh"])
		p.rep["fame"] = minf(100.0, float(p.rep["fame"]) + 2.0)
		if randf() < order * 0.3 * v[IL] * harsh:
			g.say("Полиция задержала вас на акции протеста.", "crime")
			p.stats["arrests"] = int(p.stats["arrests"]) + 1
			p.rep["infamy"] = minf(100.0, float(p.rep["infamy"]) + 3.0)
			out["caught"] = true
			if v[IL] > 0.6 and v[H] > 0.5:
				Justice.commit(g, "терроризм/мятеж", 1.0, null, true, 0.0, v[VIS], "")
		else:
			g.say("Вы выступили публично. Вас заметили.", "good")
	elif v[POL] > 0.9 and v[H] > 0.8:
		Justice.commit(g, "терроризм", 1.0, null, true, 0.0, 0.9, "")


static func _research(g: Sim, v: PackedFloat32Array) -> void:
	var p := g.p
	var acts: Array = g.w.active_pandemics()
	if acts.is_empty():
		g.say("Вы занялись медицинскими исследованиями. Прорыв пока впереди.", "good")
		return
	var skill: float = (float(p.skills["medical"]) + float(p.skills["study"]) + p.smarts) / 300.0
	for pa in acts:
		if not bool(pa["ready"]):
			pa["boost"] = float(pa["boost"]) + 0.05 * skill * (1.0 if p.job.get("id", "") in ["scientist", "doctor", "nurse"] else 0.5)
	g.say("Вы работаете над борьбой с вирусом: ускорена разработка вакцины.", "good")
	p.rep["respect"] = minf(100.0, float(p.rep["respect"]) + 1.0)
	p.rep["trust"] = minf(100.0, float(p.rep["trust"]) + 0.5)


# ------------------------------------------------------------------ особые действия меню
static func _special(g: Sim, id: String, v: PackedFloat32Array, npc: Npc, out: Dictionary) -> bool:
	var p := g.p
	var u: float = g.unit()
	match id:
		"quit":
			p.addiction = maxf(0.0, p.addiction - (18.0 + 0.3 * p.g_will))
			for k in ["alc", "smoke", "drug"]:
				p.lifestyle[k] = maxf(0.0, float(p.lifestyle[k]) * 0.5 - 5.0)
			p.stress += 3.0
			g.say("Вы держитесь: зависимость слабеет.", "good")
			return true
		"vaccinate":
			var got := false
			for pa in g.w.active_pandemics():
				if bool(pa["ready"]) and not p.pan_vax.has(pa["id"]):
					p.pan_vax[pa["id"]] = true
					p.immune[pa["id"]] = 0.92
					g.say("Вы сделали прививку от «%s»." % String(pa["name"]), "good")
					got = true
			if not got:
				g.say("Плановые прививки и осмотр: вы в порядке.", "good")
				p.flags["vacc_child"] = true
			return true
		"work":
			if p.job.is_empty():
				g.say("У вас нет работы.", "info")
				p.ap += 1
				out["ok"] = false
				return true
			p.perf = minf(100.0, p.perf + 8.0 + 6.0 * randf())
			p.add_skill(String(p.job.get("sk", "social")) if String(p.job.get("sk", "")) != "" else "social", 1.2)
			g.say("Вы поработали усерднее: результативность выросла.", "good")
			return true
		"proj":
			Econ.work_project(g)
			return true
		"study":
			if p.stage in ["school", "college", "uni", "grad"]:
				p.gpa = minf(100.0, p.gpa + 3.0 + 2.0 * randf())
				g.say("Вы хорошо подготовились: успеваемость %d." % int(p.gpa), "good")
			elif p.age_years() >= 14 and p.edu < 2:
				p.flags["selfstudy"] = float(p.flags.get("selfstudy", 0.0)) + 6.0 + p.smarts / 25.0
				g.say("Вы готовитесь к экзаменам за школу (%d%%)." % int(minf(100.0, float(p.flags["selfstudy"]))), "good")
			else:
				g.say("Вы учитесь самостоятельно и становитесь умнее.", "good")
				p.smarts = minf(100.0, p.smarts + 0.15)
			return true
		"skip":
			p.flags["skips"] = float(p.flags.get("skips", 0.0)) + 1.0
			g.say("Вы прогуляли. Весело, но придётся ответить.", "info")
			if p.stage == "school" and randf() < 0.2:
				p.gpa = maxf(0.0, p.gpa - 3.0)
				g.say("Учитель заметил прогулы.", "bad")
			elif not p.job.is_empty() and randf() < 0.2:
				p.perf = maxf(0.0, p.perf - 6.0)
				g.say("Начальник недоволен вашим отсутствием.", "bad")
			return true
		"cheat":
			var caught: bool = randf() < 0.3 - p.skills["crime"] / 400.0
			if caught:
				p.gpa = maxf(0.0, p.gpa - 6.0)
				p.rep["trust"] = maxf(0.0, float(p.rep["trust"]) - 3.0)
				g.say("Вас поймали на списывании!", "bad")
				out["caught"] = true
			else:
				p.gpa = minf(100.0, p.gpa + 3.0)
				g.say("Списать удалось.", "info")
			return true
		"gamble":
			var stake: float = float(out.get("stake", u * 0.8))
			var pw: float = 0.46
			if randf() < pw:
				p.money += stake * 2.0
				g.say("Азарт сработал: вы выиграли %s." % U.money(stake), "money")
				out["gain"] = stake
			else:
				g.say("Вы проиграли %s." % U.money(stake), "bad")
			p.addiction = minf(100.0, p.addiction + 3.0)
			p.flags["gambled"] = int(p.flags.get("gambled", 0)) + 1
			return true
		"lottery":
			var r: float = randf()
			if r < 0.0000008:
				var pr: float = u * 400.0
				p.money += pr
				g.say("ДЖЕКПОТ! Вы выиграли в лотерею %s!" % U.money(pr), "money")
				p.note("Выиграл(а) джекпот в лотерею.")
			elif r < 0.12:
				p.money += u * 0.1
				g.say("Небольшой выигрыш в лотерее.", "money")
			else:
				g.say("Билет не выиграл.", "info")
			return true
		"invest":
			p.invested += u * 3.8
			g.say("Вы инвестировали %s." % U.money(u * 3.8), "money")
			p.add_skill("business", 1.0)
			return true
		"crypto":
			p.invested += u * 3.7
			p.flags["crypto"] = float(p.flags.get("crypto", 0.0)) + u * 3.7
			g.say("Вы купили криптовалюту на %s. Курс прыгает." % U.money(u * 3.7), "money")
			return true
		"travel":
			p.stats["trips"] = int(p.stats.get("trips", 0)) + 1
			p.happy = minf(100.0, p.happy + 6.0)
			p.fun_m += 6.0
			g.say("Вы съездили в путешествие. Мир шире, чем кажется.", "good")
			if randf() < 0.1:
				g.say("В поездке у вас украли кошелёк.", "bad")
				p.money = maxf(0.0, p.money - u * 0.5)
			if randf() < 0.05:
				Health.add_cond(g, "diarrhoea", 25.0)
			if randf() < 0.07:
				var n: Npc = g.make_npc("friend", 20.0 + randf() * 15.0, randf() < 0.5)
				n.aff = 40.0
				g.say("В путешествии вы подружились с человеком: %s." % n.name, "good")
			return true
		"sell":
			var amt: float = u * (0.1 + 0.3 * randf())
			p.money += amt
			out["gain"] = amt
			g.say("Вы продали вещи и получили %s." % U.money(amt), "money")
			return true
		"oddjob":
			var f: float = (0.5 + p.skills["physical"] / 200.0 + p.skills["social"] / 300.0) * (0.5 + randf())
			var amt2: float = u * 0.2 * f * g.w.econ_factor() * (0.4 if p.age_years() < 14 else 1.0)
			p.money += amt2
			out["gain"] = amt2
			g.say("Подработка принесла %s." % U.money(amt2), "money")
			return true
		"meet":
			Social.meet(g, false)
			return true
		"dating":
			Social.meet(g, true)
			return true
		"friends":
			Social.hangout(g)
			return true
		"post":
			Social.fame_gain(g, v, 1.0)
			return true
		"stream":
			Social.fame_gain(g, v, 2.0)
			p.add_skill("creative", 0.5)
			return true
		"help":
			Social.kindness(g, v, npc, out)
			return true
		"volunteer":
			Social.kindness(g, v, null, out)
			p.rep["respect"] = minf(100.0, float(p.rep["respect"]) + 1.5)
			_research_if_pandemic(g)
			return true
		"blood":
			p.health = maxf(0.0, p.health - 1.0)
			p.rep["trust"] = minf(100.0, float(p.rep["trust"]) + 1.0)
			g.say("Вы сдали кровь — это может спасти чью-то жизнь.", "good")
			return true
		"defend":
			Social.defend(g, out)
			return true
		"pet":
			if p.flags.get("pet", false):
				g.say("Питомец у вас уже есть. Вы провели с ним время.", "good")
			else:
				p.flags["pet"] = true
				var pet: Npc = g.make_npc("pet", 1.0, randf() < 0.5)
				pet.name = U.pick(["Барсик", "Шарик", "Рекс", "Мурка", "Луна", "Тузик", "Банди"])
				pet.aff = 80.0
				g.say("У вас появился питомец: %s." % pet.name, "good")
			p.stress -= 6.0
			return true
		"charity":
			var amt3: float = float(out.get("stake", u * 1.0))
			p.rep["trust"] = minf(100.0, float(p.rep["trust"]) + 2.0)
			p.rep["respect"] = minf(100.0, float(p.rep["respect"]) + 1.5)
			g.say("Вы пожертвовали %s. Это приятно." % U.money(amt3), "good")
			p.happy = minf(100.0, p.happy + 3.0)
			return true
		"faith":
			p.mental = minf(100.0, p.mental + 2.0)
			g.say("Вы нашли спокойствие.", "good")
			return true
		"partyjoin":
			if p.party:
				p.power = minf(100.0, p.power + 4.0)
				g.say("Вы активно работаете в партии.", "good")
			else:
				p.party = true
				p.power += 4.0
				g.say("Вы вступили в политическую партию.", "good")
			return true
		"gang":
			if p.gang:
				g.say("Вы выполняете задание банды.", "crime")
				Justice.petty_crime(g, v, npc, "задание банды", out)
			else:
				p.gang = true
				p.skills["crime"] = minf(100.0, float(p.skills["crime"]) + 6.0)
				p.rep["fear"] = minf(100.0, float(p.rep["fear"]) + 6.0)
				p.rep["infamy"] = minf(100.0, float(p.rep["infamy"]) + 4.0)
				g.say("Вы вступили в банду. Теперь у вас есть «защита» и новые враги.", "crime")
				p.note("Вступил(а) в банду.")
			return true
		"dealing":
			p.flags["dealer"] = true
			Justice.property_crime(g, v, npc, "торговля наркотиками", out)
			return true
		"bribe":
			if float(g.c["integrity"]) < 0.55 or randf() < 0.2:
				p.flags["bribe_credit"] = int(p.flags.get("bribe_credit", 0)) + 1
				g.say("Чиновник взял деньги и закрыл глаза на следующие проблемы.", "crime")
			else:
				g.say("Попытка дать взятку провалилась: честный чиновник сообщил в органы.", "bad")
				Justice.commit(g, "дача взятки", 0.45, null, true, 0.0, 0.6, "")
			return true
		"vandal", "shoplift", "pickpocket", "burglary", "robbery", "carjack", "scam", "hack", "push", "fight", "bully", "troll", "dox", "threaten", "insult":
			return false
		"s_romance":
			Social.romance(g, npc)
			return true
		"s_propose":
			Social.propose(g, npc)
			return true
		"s_breakup":
			Social.breakup(g, npc)
			return true
		"s_askmoney":
			Social.ask_money(g, npc, out)
			return true
		"s_gift":
			npc.aff = minf(100.0, npc.aff + 7.0 + 5.0 * randf())
			npc.last_met = g.months
			g.say("%s рад(а) подарку." % npc.name, "good")
			return true
		"s_talk", "s_hug", "s_fun", "s_helpn", "s_apologize":
			Social.warm(g, id, v, npc)
			return true
		"s_argue", "s_insult", "s_threat", "s_bully", "s_troll", "s_dox", "s_stalk", "s_blackmail", "s_steal", "s_punch", "s_beat", "s_kill":
			npc.last_met = g.months
			_generic(g, v, id, npc, out)
			return true
	if Deeds.is_deed(id):
		return Deeds.run(g, id, v, npc, out)
	return false


static func _research_if_pandemic(g: Sim) -> void:
	for pa in g.w.active_pandemics():
		if not bool(pa["ready"]):
			pa["boost"] = float(pa["boost"]) + 0.01
