class_name Health
extends RefCounted
## Здоровье: болезни, травмы, пандемии, смертность (Гомпертц–Мейкхем, подогнанная под продолжительность жизни страны).


const RR := {"cancer": 3.5, "heart": 2.5, "diabetes": 1.4, "hypertension": 0.5, "copd": 2.0, "dementia": 1.5, "hiv": 1.5,
	"anxiety": 0.05, "depression": 0.2, "disability": 0.3, "tb": 1.5}
const BASE_SCALE := 0.52


static func age_factor(age: float) -> float:
	return 0.15 + pow(age / 60.0, 2.0) * 2.2


static func add_cond(g: Sim, id: String, sev: float, name_override: String = "", extra: Dictionary = {}) -> void:
	var d: Dictionary = Actions.cond(id)
	if d.is_empty():
		return
	for cd in g.p.conditions:
		var c0: Dictionary = cd
		if c0["id"] == id and not extra.has("pid"):
			c0["sev"] = minf(100.0, float(c0["sev"]) + sev * 0.5)
			return
		if extra.has("pid") and c0.get("pid", "") == extra["pid"]:
			return
	var nm: String = name_override if name_override != "" else String(d["n"])
	var cond := {"id": id, "name": nm, "kind": d["kind"], "sev": minf(100.0, sev), "months": 0, "chronic": d["chronic"],
		"managed": false}
	for k in extra:
		cond[k] = extra[k]
	g.p.conditions.append(cond)
	if d["kind"] == "disease" or d["kind"] == "chronic":
		g.p.stats["diseases"] = int(g.p.stats["diseases"]) + 1
	var k_ := "bad"
	g.say("%s: %s." % ["Травма" if d["kind"] == "injury" else "Заболевание", nm], k_)
	if sev >= 50.0 or id in ["cancer", "hiv", "diabetes", "heart", "stroke", "disability"]:
		g.p.note("%s." % nm)


static func injure(g: Sim, id: String, sev: float, why: String) -> void:
	add_cond(g, id, sev)
	g.say(why, "bad")
	g.p.health = maxf(0.0, g.p.health - sev * 0.45)
	g.p.stress += sev * 0.3


static func month(g: Sim) -> void:
	var p := g.p
	var c := g.c
	var age: float = p.years_f()
	var ay: int = p.age_years()
	var hacc: float = float(c["health_acc"])
	var wealth: float = float(c["wealth"])
	var poor: bool = (p.family_q < 0.2 and ay < 18 and wealth < 0.5) or (p.money <= 0.0 and ay >= 18 and p.debt > g.unit() * 22.0)
	# ---------- течение болезней
	var rem: Array = []
	var death_risk := 0.0
	var worst := ""
	var worst_r := 0.0
	var rr_sum := 0.0
	var rr_top := 0.0
	var rr_name := ""
	for cd in p.conditions:
		var cdd: Dictionary = cd
		var d: Dictionary = Actions.cond(String(cdd["id"]))
		cdd["months"] = int(cdd["months"]) + 1
		var sev: float = cdd["sev"]
		var cure: float = float(cdd.get("cure", d.get("cure", 0.0)))
		if cd["id"] == "pan":
			cure = 0.6
		if not bool(cdd["chronic"]):
			var auto_care: float = 0.0
			if hacc > 0.35 and p.money > g.unit() * 0.5:
				auto_care = float(d.get("treat", 0.5)) * hacc * 0.4
				if randf() < 0.4:
					p.money -= g.unit() * 0.1 * (1.0 - 0.5 * wealth)
			if randf() < cure + auto_care:
				rem.append(cdd)
				continue
			cdd["sev"] = maxf(sev - 5.0 + 1.5 * U.gauss(), 3.0)
			if bool(poor) and cdd["kind"] == "disease":
				cdd["sev"] = minf(100.0, float(cdd["sev"]) + 6.0)
		else:
			if bool(cdd["managed"]) and p.money > g.unit() * 0.2:
				p.money -= g.unit() * 0.1
				cdd["sev"] = maxf(float(cdd["sev"]) - 0.4, 10.0)
			else:
				cdd["sev"] = minf(100.0, float(cdd["sev"]) + 0.12 + (0.15 if ay > 60 else 0.0))
		if bool(cdd["chronic"]) and cdd.get("pid", "") == "":
			var rrv: float = float(RR.get(String(cdd["id"]), 0.3)) * float(cdd["sev"]) / 100.0 * (0.5 if bool(cdd["managed"]) else 1.0) * (1.4 - 0.5 * hacc)
			rr_sum += rrv
			if rrv > rr_top and not String(cdd["id"]) in ["depression", "anxiety", "disability"]:
				rr_top = rrv
				rr_name = String(cdd["name"])
			continue
		var dr: float = float(cdd.get("dr", float(d.get("death", 0.0))))
		var rsk: float = dr * pow(float(cdd["sev"]) / 100.0, 1.3) * 3.0 * age_factor(age) * (1.7 - 0.9 * hacc) * 0.12
		if cdd.get("pid", "") != "":
			rsk = dr * age_factor(age) * (1.7 - 0.9 * hacc) * (1.3 - p.health / 120.0)
		if cdd["managed"]:
			rsk *= 0.4
		if rsk > worst_r:
			worst_r = rsk
			worst = String(cdd["name"])
		death_risk += rsk
	for cd in rem:
		var cdd: Dictionary = cd
		p.conditions.erase(cdd)
		g.say("Вы выздоровели: %s." % String(cdd["name"]), "good")
		if cdd.get("pid", "") != "":
			p.immune[String(cdd["pid"])] = 0.85
	if death_risk > 0.0 and randf() < death_risk:
		g.die(worst if worst != "" else "болезнь")
		return
	# ---------- новые болезни
	_new_diseases(g, age, ay, hacc, wealth, poor)
	_injuries(g, age, ay, wealth)
	_pandemic(g, age, ay)
	# ---------- вещества
	for k in p.lifestyle:
		p.lifestyle[k] = float(p.lifestyle[k]) * 0.96
	if p.addiction > 5.0:
		p.addiction = maxf(0.0, p.addiction - 0.8)
		if p.addiction > 40.0:
			p.money -= g.unit() * 0.25
			p.health = maxf(0.0, p.health - 1.2)
			if randf() < 0.03:
				g.say("Зависимость берёт верх: вы снова тратите деньги и здоровье.", "bad")
	p.fit = maxf(12.0 + 0.2 * p.g_ath, p.fit - 1.2)
	# ---------- фоновая смертность
	var b: float = float(p.flags["b"])
	var imr: float = float(p.flags["imr"])
	var h: float = Data.hazard_inf(age, imr) + Data.hazard_adult(age, b) * BASE_SCALE * (1.0 + rr_sum)
	h *= 1.0 + maxf(0.0, (30.0 - p.health) / 30.0)
	h *= 1.0 - minf(0.25, (p.fit - 30.0) / 300.0)
	h += float(c["hom"]) / 100000.0 * (2.2 if (not p.female and ay >= 15 and ay < 45) else (0.45 if p.female else 0.7)) * (1.0 + 2.5 * p.rep["infamy"] / 100.0)
	var war: float = g.war_here()
	if war > 0.0:
		h += war * 0.004 * (1.3 - float(c["order"]))
	if p.jail_months > 0:
		h *= 1.2
	var mdeath: float = 1.0 - exp(-h / 12.0)
	if randf() < mdeath:
		if rr_name != "" and randf() < rr_sum / (1.0 + rr_sum) + 0.05:
			g.die(rr_name)
		else:
			g.die(_background_cause(g, age, ay, wealth))
		return
	# ---------- здоровье и психика движутся к цели
	var pen := 0.0
	for cd in p.conditions:
		var cdd: Dictionary = cd
		if bool(cdd["chronic"]):
			pen += float(cdd["sev"]) * (0.15 + 0.12 * float(RR.get(String(cdd["id"]), 0.5)))
		else:
			pen += float(cdd["sev"]) * 0.55
	var tgt: float = 93.0 - 0.38 * pow(maxf(0.0, age - 35.0), 1.1) + 0.12 * (p.g_health - 50.0) + 0.1 * (p.fit - 40.0)
	tgt -= minf(pen, 75.0)
	tgt -= p.addiction * 0.2
	tgt -= float(p.lifestyle["smoke"]) * 0.1 + float(p.lifestyle["alc"]) * 0.08
	if poor:
		tgt -= 7.0
	p.health += (tgt - p.health) * 0.3
	p.health = clampf(p.health, 0.0, 100.0)
	if p.health <= 2.0 and randf() < 0.3:
		g.die(worst if worst != "" else (rr_name if rr_name != "" else "истощение организма"))
		return
	p.health = maxf(p.health, 2.0)
	_mental(g, age, ay, poor, war)


static func _mental(g: Sim, age: float, ay: int, poor: bool, war: float) -> void:
	var p := g.p
	var tm: float = 86.0 - p.stress * 0.5 - (10.0 if poor else 0.0) - war * 14.0 - minf(p.abused, 24) * 0.8
	if p.jail_months > 0:
		tm -= 12.0
	if p.online["doxxed"] > 0 and randf() < 0.3:
		tm -= 8.0
	if p.has_cond("depression"):
		tm -= 14.0
	if p.has_cond("anxiety"):
		tm -= 8.0
	var close := 0.0
	var cn_ := 0
	for n in p.npcs:
		var nn: Npc = n
		if nn.alive and nn.aff > 30.0 and nn.role != "enemy":
			close += 1.0
			cn_ += 1
	tm += minf(close, 5.0) * 1.2
	p.mental += (tm - p.mental) * 0.3
	p.mental = clampf(p.mental, 0.0, 100.0)
	if p.mental < 38.0:
		p.flags["low_m"] = int(p.flags.get("low_m", 0)) + 1
		if int(p.flags["low_m"]) > 5 and not p.has_cond("depression") and randf() < 0.2 and ay >= 8:
			add_cond(g, "depression", 40.0)
			p.flags["low_m"] = 0
	else:
		p.flags["low_m"] = 0
	# счастье
	var money_s: float = clampf(log(maxf(p.money + p.invested, 1.0) / (g.unit() * 6.0 + 1.0)) / log(10.0) * 8.0, -10.0, 12.0)
	var th: float = 52.0 + 0.3 * (p.mental - 50.0) + 0.2 * (p.health - 60.0) + money_s + p.fun_m * 1.2 + minf(close, 4.0) * 2.0
	if p.partner_id >= 0:
		th += 6.0
	if p.jail_months > 0:
		th -= 18.0
	if not p.job.is_empty():
		th += 2.0
	elif ay >= 20 and ay < 62:
		th -= 5.0
	th += p.g_will * 0.02 - 1.0
	p.happy += (th - p.happy) * 0.3
	p.happy = clampf(p.happy, 0.0, 100.0)


static func _background_cause(g: Sim, age: float, ay: int, wealth: float) -> String:
	if ay < 1:
		return U.wpick({"осложнения при родах и недоношенность": 4, "врождённая патология": 2, "инфекция": 2.0 * (1.2 - wealth), "внезапная детская смерть": 1})
	if ay < 5:
		return U.wpick({"пневмония": 3.0 * (1.1 - wealth), "кишечная инфекция": 3.0 * (1.1 - wealth), "малярия": 2.0 if g.c["malaria"] else 0.1, "несчастный случай": 2, "врождённая болезнь": 1})
	if ay < 15:
		return U.wpick({"несчастный случай": 4, "инфекция": 2.0 * (1.1 - wealth), "рак": 1, "утопление": 1})
	if ay < 40:
		return U.wpick({"несчастный случай": 4, "насилие": 2.0 + float(g.c["hom"]) * 0.3, "болезнь": 2, "ДТП": 3.0 * (1.2 - wealth) + 1})
	if ay < 70:
		return U.wpick({"болезнь сердца": 4, "рак": 4, "инсульт": 2, "цирроз": 1, "ДТП": 1, "диабет": 1})
	return U.wpick({"остановка сердца в старости": 5, "инсульт": 3, "рак": 2, "деменция": 2, "пневмония": 2})


static func _new_diseases(g: Sim, age: float, ay: int, hacc: float, wealth: float, poor: bool) -> void:
	var p := g.p
	var c := g.c
	var lm := 0.4 if p.flags.get("winter", false) else 0.0
	if randf() < 0.07 + 0.04 * lm and not p.has_cond("cold") and not p.has_cond("flu"):
		add_cond(g, "cold" if randf() < 0.7 else "flu", 12.0 + 20.0 * randf())
	var pov: float = 1.1 - wealth
	if ay < 6 and randf() < 0.012 * pov * (1.5 if poor else 1.0):
		add_cond(g, U.wpick({"diarrhoea": 3, "pneumonia": 2}), 30.0 + 30.0 * randf())
	if c["malaria"] and randf() < 0.004 * (1.4 - hacc):
		add_cond(g, "malaria", 40.0 + 25.0 * randf())
	if randf() < 0.0002 * pov * pov * (1.5 if poor else 1.0):
		add_cond(g, "tb", 40.0 + 20.0 * randf())
	if poor and randf() < 0.02 and wealth < 0.5:
		add_cond(g, "malnutrition", 25.0 + 20.0 * randf())
	if ay >= 35:
		var a: float = (age - 30.0) / 10.0 * 0.55
		var smoke: float = 1.0 + 2.0 * float(p.lifestyle["smoke"]) / 40.0
		var alc: float = 1.0 + float(p.lifestyle["alc"]) / 60.0
		if randf() < 0.0012 * a * alc * (1.0 + (100.0 - p.fit) / 150.0):
			add_cond(g, "hypertension", 25.0)
		if randf() < 0.0004 * a * (1.0 + (100.0 - p.fit) / 120.0):
			add_cond(g, "diabetes", 30.0)
		if ay >= 45 and randf() < 0.00011 * a * a * smoke * alc:
			add_cond(g, "heart", 45.0 + 15.0 * randf())
		if randf() < 0.0001 * exp(0.055 * (age - 35.0)) * smoke:
			add_cond(g, "cancer", 40.0 + 30.0 * randf())
		if ay >= 55 and randf() < 0.0002 * a * smoke * (1.3 if p.has_cond("hypertension") else 1.0):
			add_cond(g, "stroke", 50.0 + 20.0 * randf())
		if smoke > 1.8 and randf() < 0.002 * a:
			add_cond(g, "copd", 40.0)
	if ay >= 70 and randf() < 0.0005 * (age - 65.0) / 5.0:
		add_cond(g, "dementia", 35.0)
	if p.stress > 60.0 and randf() < 0.01 and ay >= 10:
		add_cond(g, "anxiety", 35.0)
	if p.health < 35.0 and randf() < 0.02:
		add_cond(g, "pneumonia", 40.0 + 20.0 * randf())
	# хронические болезни можно «держать под контролем» лекарствами
	for cd in p.conditions:
		var cdd: Dictionary = cd
		if bool(cdd["chronic"]) and not bool(cdd["managed"]) and hacc > 0.5 and p.money > g.unit() and randf() < 0.1 \
				and cdd["id"] in ["diabetes", "hypertension", "heart", "hiv", "copd"]:
			cdd["managed"] = true
			g.say("Врач назначил лечение: %s под контролем." % String(cdd["name"]), "good")


static func _injuries(g: Sim, age: float, ay: int, wealth: float) -> void:
	var p := g.p
	var base: float = 0.0035 + (0.004 if ay < 14 else 0.0) + (0.004 if (ay >= 15 and ay < 30 and not p.female) else 0.0)
	base += 0.004 * (1.0 - wealth)
	if not p.job.is_empty():
		base += float(Actions.job_def(String(p.job.get("id", ""))).get("d", 0.0)) * 0.05
	if randf() < base:
		var kind: String = U.wpick({"sprain": 4, "bruise": 4, "fracture": 2, "concussion": 1, "burn": 1})
		var d: Dictionary = Actions.cond(kind)
		var why: String = U.pick(["Вы неудачно упали.", "Несчастный случай дома.", "Столкновение на улице.", "Вы получили травму на тренировке.",
			"Вас сбил велосипедист."])
		if ay < 5:
			why = "Ребёнок упал и ушибся."
		injure(g, kind, float(d["sev"]) * (0.8 + 0.5 * randf()), why)
	# ДТП
	if ay >= 5 and randf() < 0.0010 * (1.5 - wealth):
		var sv: float = 25.0 + 55.0 * randf()
		injure(g, "fracture" if sv < 55.0 else "concussion", sv, "Вы попали в дорожную аварию.")
		p.note("Дорожная авария.")


static func _pandemic(g: Sim, age: float, ay: int) -> void:
	var p := g.p
	for pa in g.w.active_pandemics():
		var pid: String = pa["id"]
		var i_here: float = g.w.pandemic_i(pa, p.iso)
		if bool(pa["ready"]) and not p.pan_vax.has(pid) and ay >= 1:
			var vx: float = float(pa["vax"].get(p.iso, 0.0))
			if randf() < vx * 0.25:
				p.pan_vax[pid] = true
				p.immune[pid] = 0.92
				g.say("Вы сделали прививку от «%s»." % String(pa["name"]), "good")
		if i_here <= 0.0:
			continue
		var imm: float = float(p.immune.get(pid, 0.0))
		var already := false
		for cd in p.conditions:
			var cdd: Dictionary = cd
			if cdd.get("pid", "") == pid:
				already = true
		if already:
			continue
		var pinf: float = clampf(i_here * 3.5 * (1.0 - imm), 0.0, 0.9)
		if randf() < pinf:
			var sev: float = clampf(25.0 + 35.0 * randf() + age * 0.3, 10.0, 90.0)
			add_cond(g, "pan", sev, String(pa["name"]), {"pid": pid, "dr": float(pa["ifr"]) * 0.8})
			p.note("Переболел(а) «%s»." % String(pa["name"]))
		else:
			p.immune[pid] = imm * 0.99


# ------------------------------------------------------------------ лечение (кнопка игрока)
static func treat_cost(g: Sim, cd: Dictionary) -> float:
	var d: Dictionary = Actions.cond(String(cd["id"]))
	var hacc: float = float(g.c["health_acc"])
	return g.unit() * (0.35 + float(cd["sev"]) / 30.0) * (0.5 + 0.7 * hacc) * (0.3 if Deeds.insured(g) else 1.0)


static func treat(g: Sim, idx: int) -> String:
	var p := g.p
	if idx < 0 or idx >= p.conditions.size():
		return ""
	var cd: Dictionary = p.conditions[idx]
	if p.ap < 1:
		return "Нет очков действий в этом месяце."
	var cost: float = treat_cost(g, cd)
	if p.money < cost:
		return "Не хватает денег на лечение (нужно %s)." % U.money(cost)
	p.money -= cost
	p.ap -= 1
	var d: Dictionary = Actions.cond(String(cd["id"]))
	var hacc: float = float(g.c["health_acc"])
	if cd["id"] == "pan":
		cd["sev"] = maxf(float(cd["sev"]) - 30.0, 3.0)
		cd["dr"] = float(cd["dr"]) * 0.5
		return "Вы получили медицинскую помощь. Состояние стабилизируется."
	var q: float = float(d.get("treat", 0.5)) * (0.25 + 0.75 * hacc)
	if bool(cd["chronic"]):
		if cd["id"] in ["diabetes", "hypertension", "heart", "hiv", "copd"] and q >= 0.0 and hacc > 0.2:
			cd["managed"] = true
			cd["sev"] = maxf(float(cd["sev"]) - 15.0, 10.0)
			return "Назначено постоянное лечение: болезнь под контролем (расходы каждый месяц)."
		if cd["id"] in ["depression", "anxiety"]:
			if randf() < 0.3 + 0.3 * hacc:
				p.conditions.erase(cd)
				return "Терапия помогла. Вы чувствуете себя лучше."
			cd["sev"] = maxf(float(cd["sev"]) - 10.0, 5.0)
			return "Терапия идёт, но результат пока частичный."
		if cd["id"] == "cancer" and randf() < 0.25 + 0.55 * hacc:
			p.conditions.erase(cd)
			p.note("Победил(а) рак.")
			return "Лечение рака удалось: ремиссия."
		cd["sev"] = maxf(float(cd["sev"]) - 8.0, 5.0)
		return "Лечение замедлило болезнь."
	if randf() < q:
		p.conditions.erase(cd)
		return "Лечение помогло: %s пройдено." % String(cd["name"])
	cd["sev"] = maxf(float(cd["sev"]) - 10.0, 3.0)
	return "Лечение облегчило состояние, но болезнь не прошла."
