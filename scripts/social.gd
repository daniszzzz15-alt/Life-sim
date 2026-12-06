class_name Social
extends RefCounted
## Люди вокруг: память отношений, слухи, репутация, насилие, травля, троллинг, докс, семья, любовь.


static func rep(g: Sim, k: String, d: float) -> void:
	var cur: float = float(g.p.rep[k])
	if is_nan(cur) or is_inf(cur):
		cur = 0.0
	g.p.rep[k] = clampf(cur + d, 0.0, 100.0)


static func stranger(g: Sim, role: String = "stranger", age: float = -1.0) -> Npc:
	var a: float = age if age > 0.0 else 18.0 + randf() * 40.0
	var n: Npc = g.make_npc(role, a, randf() < 0.5)
	n.aff = 0.0
	return n


static func pick_victim(g: Sim) -> Npc:
	var p := g.p
	if p.stage == "school":
		var cm: Array = g.npcs_by_role("classmate")
		if not cm.is_empty():
			return cm[randi() % cm.size()]
	if not p.job.is_empty():
		var cw: Array = g.npcs_by_role("coworker")
		if not cw.is_empty() and randf() < 0.5:
			return cw[randi() % cw.size()]
	return stranger(g, "stranger", clampf(p.years_f() + randf() * 6.0 - 3.0, 8.0, 80.0))


## слухи: часть окружения узнаёт о поступке и меняет отношение
static func spread(g: Sim, key: String, sev: float, src: Npc) -> void:
	for nd in g.p.npcs:
		var n: Npc = nd
		if not n.alive or n == src or n.role == "pet":
			continue
		var pr: float = 0.15
		if n.role in ["friend", "classmate", "neighbor", "coworker", "teacher"]:
			pr += 0.25
		if n.role in ["mother", "father", "sibling", "partner", "boss"]:
			pr += 0.35
		if src != null and src.role in ["mother", "father", "sibling", "partner", "child"] and n.role in ["mother", "father", "sibling", "partner", "child"]:
			pr = 1.0
		if randf() > pr:
			continue
		n.knows[key] = true
		match key:
			"violence", "kill":
				n.fear = minf(100.0, n.fear + sev * (35.0 if key == "kill" else 18.0))
				n.aff -= sev * (45.0 if key == "kill" else 12.0) * (1.0 - n.aggr * 0.5)
				if n.aggr > 0.6:
					n.respect = minf(100.0, n.respect + sev * 6.0)
			"theft":
				n.aff -= sev * 14.0
				n.trust = maxf(0.0, n.trust - sev * 25.0)
			"jail":
				n.aff -= 6.0
				n.trust = maxf(0.0, n.trust - 12.0)
			"troll", "dox":
				n.aff -= sev * 8.0
				n.trust = maxf(0.0, n.trust - sev * 10.0)
			"kind":
				n.aff += sev * 5.0
				n.trust = minf(100.0, n.trust + sev * 6.0)
				n.respect = minf(100.0, n.respect + sev * 4.0)
		n.aff = clampf(n.aff, -100.0, 100.0)


# ------------------------------------------------------------------ насилие
static func violence(g: Sim, v: PackedFloat32Array, npc: Npc, label: String, out: Dictionary) -> void:
	var p := g.p
	var ay: int = p.age_years()
	var vic: Npc = npc if npc != null else pick_victim(g)
	var hh: float = v[Acts.H]
	var att: float = p.g_ath * 0.3 + float(p.skills["physical"]) * 0.35 + p.fit * 0.2 + p.g_aggr * 0.1 + 6.0 * U.gauss()
	if ay < 14:
		att *= 0.55 + 0.03 * ay
	if hh >= 0.85:
		att += 18.0
	var dfn: float = 34.0 + vic.aggr * 25.0 + 5.0 * U.gauss()
	if vic.age > 60.0:
		dfn -= 20.0
	if vic.age < 12.0:
		dfn -= 20.0
	if vic.role == "cop":
		dfn += 10.0
	var win: float = U.sig((att - dfn) / 16.0)
	var success: bool = randf() < win
	vic.last_met = g.months
	p.stats["fights"] = int(p.stats["fights"]) + 1
	var crime_kind := "драка"
	var sev: float = 0.2 + 0.2 * hh
	var empathy: float = 0.5 + p.g_emp / 100.0
	if hh >= 0.86:
		crime_kind = "убийство"
		sev = 1.0
		if success and randf() < 0.9:
			kill(g, vic, v)
			return
		g.say("Покушение на %s не удалось." % vic.name, "crime")
		crime_kind = "покушение на убийство"
		sev = 0.85
		if randf() < 0.6:
			Health.injure(g, U.pick(["stab", "fracture", "concussion"]), 30.0 + 30.0 * randf(), "Вы сами получили серьёзную травму.")
			out["hurt"] = true
	elif hh >= 0.55:
		crime_kind = "избиение"
		sev = 0.4 + 0.3 * hh
		if success:
			vic.hurt = minf(100.0, vic.hurt + 40.0 * hh)
			g.say("Вы жестоко избили: %s." % vic.name, "crime")
			p.stats["bullying"] = int(p.stats["bullying"]) + (1 if vic.role == "classmate" else 0)
		else:
			g.say("%s оказал(а) сопротивление, вас избили." % vic.name, "bad")
			Health.injure(g, U.pick(["bruise", "fracture", "concussion"]), 15.0 + 35.0 * randf(), "Вы пострадали в схватке.")
			out["hurt"] = true
	elif hh >= 0.4:
		crime_kind = "драка"
		sev = 0.22
		if success:
			g.say("Вы подрались и победили: %s." % vic.name, "crime")
			vic.hurt = minf(100.0, vic.hurt + 12.0)
		else:
			g.say("Драка с «%s» закончилась не в вашу пользу." % vic.name, "bad")
			Health.injure(g, U.pick(["bruise", "sprain", "bruise", "fracture"]), 10.0 + 20.0 * randf(), "Вам досталось в драке.")
			out["hurt"] = true
	else:
		crime_kind = "хулиганство"
		sev = 0.1
		g.say("Вы толкнули/поддразнили: %s." % vic.name, "crime")
		vic.hurt += 4.0
	# отношения
	vic.aff = clampf(vic.aff - (22.0 + 50.0 * hh) * (1.0 if hh > 0.3 else 0.5), -100.0, 100.0)
	vic.fear = minf(100.0, vic.fear + (20.0 + 40.0 * hh) * (1.0 if success else 0.3))
	vic.knows["violence"] = true
	if vic.aff < -40.0 and vic.role in ["stranger", "classmate", "coworker", "neighbor"]:
		if not "enemy" in vic.tags:
			vic.tags.append("enemy")
	# репутация
	if success:
		rep(g, "fear", hh * 9.0)
		rep(g, "infamy", hh * 6.0)
		rep(g, "respect", 2.0 if vic.aggr > 0.5 else -1.0)
	rep(g, "trust", -hh * 7.0)
	p.mental = maxf(0.0, p.mental - (1.0 + 6.0 * hh) * empathy)
	p.stress += 6.0 + 14.0 * hh
	p.rep["fame"] = float(p.rep["fame"])
	spread(g, "violence", hh, vic)
	# уголовные последствия: у несовершеннолетних и в школе — мягче
	var hide: float = v[Acts.VIS]
	Justice.commit(g, crime_kind, sev, vic, success, 0.0, hide, label)
	if p.stage == "school" and sev < 0.3:
		p.gpa = maxf(0.0, p.gpa - 2.0)


static func kill(g: Sim, vic: Npc, v: PackedFloat32Array) -> void:
	var p := g.p
	vic.alive = false
	p.stats["kills"] = int(p.stats["kills"]) + 1
	g.say("%s погиб(ла) от ваших рук." % vic.name, "crime")
	p.note("Убил(а): %s (%s)." % [vic.name, vic.role_ru()])
	p.mental = maxf(0.0, p.mental - 18.0 * (0.4 + p.g_emp / 100.0))
	p.stress += 40.0
	rep(g, "fear", 25.0)
	rep(g, "infamy", 35.0)
	rep(g, "trust", -25.0)
	rep(g, "respect", -4.0)
	if vic.id == p.partner_id:
		p.partner_id = -1
	vic.knows["kill"] = true
	spread(g, "kill", 1.0, vic)
	Justice.commit(g, "убийство", 1.0, vic, true, 0.0, v[Acts.VIS], "")


static func harass(g: Sim, v: PackedFloat32Array, npc: Npc, label: String, out: Dictionary) -> void:
	var p := g.p
	var vic: Npc = npc if npc != null else pick_victim(g)
	var host: float = v[Acts.HOST]
	var digital: bool = v[Acts.TEC] > 0.25
	vic.last_met = g.months
	vic.aff = clampf(vic.aff - (14.0 + 28.0 * host), -100.0, 100.0)
	vic.fear = minf(100.0, vic.fear + (6.0 if digital else 12.0) * host)
	vic.hurt = minf(100.0, vic.hurt + 10.0 * host)
	if vic.aff < -40.0 and not "enemy" in vic.tags and vic.role in ["stranger", "classmate", "coworker", "neighbor"]:
		vic.tags.append("enemy")
	var sev := 0.08
	if v[Acts.IL] > 0.6:
		# докс и подобное: удаётся, если ваши технические навыки выше, чем у жертвы
		var ps: float = clampf(0.3 + float(p.skills["tech"]) / 140.0 - vic.tech * 0.5 + 0.1 * v[Acts.TEC], 0.08, 0.9)
		if randf() < ps:
			vic.knows["doxxed"] = true
			vic.hurt = minf(100.0, vic.hurt + 35.0)
			vic.fear = minf(100.0, vic.fear + 25.0)
			g.say("Вы опубликовали личные данные: %s. Жертву начали донимать незнакомцы." % vic.name, "crime")
			p.stats["doxxed"] = int(p.stats["doxxed"]) + 0
			sev = 0.4
			spread(g, "dox", 0.8, vic)
			rep(g, "infamy", 4.0)
			p.add_skill("tech", 1.0)
		else:
			g.say("Не удалось собрать данные (%s) — у человека хорошая защита." % vic.name, "info")
			sev = 0.15
	elif digital:
		p.online["troll"] = float(p.online["troll"]) + 1.0
		g.say("Вы потроллили %s в сети." % vic.name, "crime")
		rep(g, "infamy", 1.5)
		if randf() < 0.1 + vic.tech * 0.2:
			g.say("%s ответил(а) вам тем же в сети. Ссора разрастается." % vic.name, "bad")
			p.stress += 6.0
		spread(g, "troll", 0.5, vic)
		sev = 0.05
	else:
		g.say("Вы унизили/оскорбили: %s." % vic.name, "crime")
		if vic.role == "classmate" or p.stage == "school":
			p.stats["bullying"] = int(p.stats["bullying"]) + 1
			rep(g, "fear", 3.0)
			rep(g, "respect", 1.0 if vic.aggr > 0.4 else -2.0)
		spread(g, "violence", 0.2, vic)
		sev = 0.06
	rep(g, "trust", -host * 3.0)
	p.mental = maxf(0.0, p.mental - host * 1.5 * (0.5 + p.g_emp / 100.0))
	var is_crime: bool = sev >= 0.1 or float(g.c["order"]) > 0.7
	if is_crime and v[Acts.IL] > 0.3:
		Justice.commit(g, "травля/кибербуллинг" if v[Acts.IL] < 0.6 else "доксинг", sev, vic, true, 0.0, v[Acts.VIS] * 0.6, label)


static func kindness(g: Sim, v: PackedFloat32Array, npc: Npc, out: Dictionary) -> void:
	var p := g.p
	var tgt: Npc = npc
	if tgt == null:
		var c: Array = []
		for nd in p.npcs:
			var n: Npc = nd
			if n.alive and n.role not in ["pet", "cop"]:
				c.append(n)
		if c.is_empty() or randf() < 0.3:
			tgt = stranger(g, "stranger", 10.0 + randf() * 60.0)
		else:
			tgt = c[randi() % c.size()]
	var k: float = v[Acts.KIND]
	tgt.aff = minf(100.0, tgt.aff + 6.0 + 10.0 * k)
	tgt.trust = minf(100.0, tgt.trust + 4.0)
	tgt.last_met = g.months
	if tgt.aff < -20.0 and randf() < 0.3:
		g.say("%s смягчился после вашей помощи." % tgt.name, "good")
		tgt.aff += 15.0
	rep(g, "trust", k * 1.6)
	rep(g, "respect", k * 1.2)
	p.happy = minf(100.0, p.happy + 2.0)
	p.mental = minf(100.0, p.mental + 1.0)
	g.say("Вы помогли: %s. Это ценят." % tgt.name, "good")
	spread(g, "kind", 0.5, tgt)


static func warm(g: Sim, id: String, v: PackedFloat32Array, npc: Npc) -> void:
	var p := g.p
	npc.last_met = g.months
	var d := 4.0
	match id:
		"s_talk":
			d = 4.0 + 4.0 * randf()
		"s_hug":
			d = 5.0
		"s_fun":
			d = 6.0 + 4.0 * randf()
			p.fun_m += 4.0
		"s_helpn":
			d = 7.0
		"s_apologize":
			if npc.hurt > 20.0 or npc.aff < -10.0:
				var chance: float = 0.25 + npc.trust / 250.0 - npc.hurt / 250.0 - (0.15 if "kill" in npc.knows else 0.0)
				if randf() < chance:
					npc.aff = minf(100.0, npc.aff + 20.0)
					npc.hurt = maxf(0.0, npc.hurt - 20.0)
					g.say("%s принял(а) ваши извинения." % npc.name, "good")
				else:
					g.say("%s не хочет вас слушать." % npc.name, "bad")
				return
			d = 3.0
	npc.aff = clampf(npc.aff + d * (0.7 + 0.6 * p.g_charm / 100.0), -100.0, 100.0)
	npc.trust = minf(100.0, npc.trust + 1.5)
	p.stress -= 3.0
	g.say("Вы провели время с %s — отношения теплеют (%s)." % [npc.name, npc.mood_word()], "good")


static func fame_gain(g: Sim, v: PackedFloat32Array, mult: float) -> void:
	var p := g.p
	if p.age_years() < 10:
		return
	var q: float = (float(p.skills["creative"]) * 0.6 + float(p.skills["social"]) * 0.4 + p.g_charm * 0.2 + p.looks * 0.15) / 100.0
	var gain: float = (6.0 + 70.0 * q * q) * mult * (0.4 + randf())
	if randf() < 0.01 + 0.04 * q:
		gain *= 4.0 + 25.0 * randf()
		g.say("Ваш пост/видео ВЗОРВАЛ интернет!", "good")
		News.emit(g, "viral", {"scope": "national" if gain > 3000.0 else "local", "amount": gain, "success": 0.9, "novelty": 0.6})
	p.online["followers"] = int(p.online["followers"]) + int(gain)
	p.online["privacy"] = maxf(0.0, float(p.online["privacy"]) - 1.5 * mult)
	var fol: int = int(p.online["followers"])
	p.rep["fame"] = clampf(log(float(fol) + 1.0) / log(10.0) * 12.0, 0.0, 100.0)
	g.say("Вы выложили контент: +%d подписчиков (всего %s)." % [int(gain), U.big(float(fol))], "info")
	if randf() < 0.08 + 0.06 * minf(1.0, float(fol) / 20000.0):
		p.online["troll"] = float(p.online["troll"]) + 1.0
		p.mental = maxf(0.0, p.mental - 3.0)
		g.say("Под вашим постом начались оскорбления от троллей.", "bad")
	if fol > 10000 and p.age_years() >= 14:
		var inc: float = g.unit() * float(fol) / 60000.0
		p.money += inc
		g.say("Монетизация/реклама принесла %s." % U.money(inc), "money")


static func meet(g: Sim, dating: bool) -> void:
	var p := g.p
	var ay: int = p.age_years()
	var q: float = clampf(0.3 + p.looks / 200.0 + p.g_charm / 200.0 + float(p.skills["social"]) / 300.0, 0.1, 0.9)
	if randf() < q:
		var age: float = float(ay) + randf() * 6.0 - 3.0
		if ay >= 30:
			age = float(ay) + randf() * 16.0 - 8.0
		age = maxf(age, 6.0)
		var female: bool = (randf() < 0.5)
		var n: Npc = g.make_npc("friend", age, female)
		n.aff = 25.0 + 20.0 * randf() + p.g_charm / 10.0
		n.last_met = g.months
		if dating and ay >= 14:
			n.tags.append("crush")
			n.aff += 10.0
			g.say("Вы познакомились с %s (%d). Есть симпатия." % [n.name, int(age)], "good")
		else:
			g.say("Вы познакомились и подружились: %s." % n.name, "good")
	else:
		g.say("Знакомство не удалось: человек не расположен к общению.", "info")


static func hangout(g: Sim) -> void:
	var c: Array = []
	for nd in g.p.npcs:
		var n: Npc = nd
		if n.alive and n.role in ["friend", "classmate", "coworker"] and n.aff > -10.0:
			c.append(n)
	if c.is_empty():
		meet(g, false)
		return
	var n2: Npc = c[randi() % c.size()]
	n2.aff = minf(100.0, n2.aff + 6.0)
	n2.last_met = g.months
	g.p.stress -= 3.0
	g.say("Вы погуляли с %s — было весело." % n2.name, "good")


static func defend(g: Sim, out: Dictionary) -> void:
	var p := g.p
	var bullies: Array = []
	for nd in p.npcs:
		var n: Npc = nd
		if n.alive and ("bully" in n.tags or (n.role == "classmate" and n.aggr > 0.5)):
			bullies.append(n)
	var b: Npc = bullies[randi() % bullies.size()] if not bullies.is_empty() else stranger(g, "stranger", 18.0 + randf() * 12.0)
	b.aggr = maxf(b.aggr, 0.55)
	g.say("Вы встали между %s и тем, кого он обижал." % b.name, "act")
	if randf() < 0.45 + p.g_ath / 300.0 + p.rep["fear"] / 300.0:
		g.say("Обидчик отступил. Вы заслужили уважение.", "good")
		rep(g, "respect", 5.0)
		rep(g, "trust", 3.0)
		b.aff -= 10.0
	else:
		g.say("Обидчик напал на вас.", "bad")
		Health.injure(g, U.pick(["bruise", "sprain"]), 10.0 + 15.0 * randf(), "Вы получили ушибы, но поступили правильно.")
		out["hurt"] = true
		rep(g, "respect", 2.0)
		b.aff -= 20.0


# ------------------------------------------------------------------ любовь
static func romance(g: Sim, npc: Npc) -> void:
	var p := g.p
	npc.last_met = g.months
	var ay: int = p.age_years()
	if npc.role in ["mother", "father", "sibling", "child", "pet", "teacher", "cop", "boss"]:
		g.say("Это невозможно: вы с этим человеком не можете быть парой.", "info")
		return
	if (ay < 18 or npc.age < 18.0) and absf(float(ay) - npc.age) > 3.0:
		g.say("Слишком большая разница в возрасте — это недопустимо.", "info")
		return
	if npc.age < 13.0:
		g.say("Этот человек слишком молод для романтики.", "info")
		return
	if p.partner_id >= 0 and p.partner_id != npc.id:
		var cur: Npc = p.npc_by_id(p.partner_id)
		if cur != null and cur.alive:
			g.say("Вы изменяете партнёру.", "bad")
			if randf() < 0.45:
				cur.aff -= 45.0
				cur.knows["cheat"] = true
				g.say("%s узнал(а) об измене." % cur.name, "bad")
	var pr: float = U.sig((npc.aff - 35.0) / 18.0 + (p.looks - 50.0) / 60.0 + (p.g_charm - 50.0) / 70.0 - float(npc.fear > 50.0) * 0.5)
	if "crush" in npc.tags:
		pr = minf(0.95, pr + 0.25)
	if randf() < pr:
		npc.role = "partner"
		p.partner_id = npc.id
		npc.aff = minf(100.0, npc.aff + 15.0)
		g.say("%s согласился(лась) быть с вами. У вас роман!" % npc.name, "good")
		p.note("Начались отношения с %s." % npc.name)
		p.happy = minf(100.0, p.happy + 8.0)
	else:
		npc.aff -= 6.0
		p.mental = maxf(0.0, p.mental - 3.0)
		g.say("%s отказал(а) вам." % npc.name, "bad")


static func propose(g: Sim, npc: Npc) -> void:
	var p := g.p
	if npc.id != p.partner_id:
		g.say("Сначала нужны отношения.", "info")
		p.money += g.unit() * 6.0
		return
	if p.age_years() < 18 or npc.age < 18.0:
		g.say("Слишком рано для брака.", "info")
		p.money += g.unit() * 6.0
		return
	if npc.aff > 55.0 and randf() < 0.5 + npc.aff / 250.0:
		npc.tags.append("married")
		p.flags["married"] = true
		g.say("%s сказал(а) «да»! Вы поженились." % npc.name, "good")
		p.note("Женился/вышла замуж за %s." % npc.name)
		News.emit(g, "marriage", {"scope": "national" if float(p.rep["fame"]) > 50.0 else "local", "success": 0.8})
		p.happy = minf(100.0, p.happy + 10.0)
	else:
		npc.aff -= 8.0
		g.say("%s не готов(а) к браку." % npc.name, "bad")


static func breakup(g: Sim, npc: Npc) -> void:
	var p := g.p
	if npc.id != p.partner_id:
		g.say("Вы с этим человеком не в отношениях.", "info")
		return
	p.partner_id = -1
	npc.role = "friend"
	npc.aff -= 30.0
	npc.tags.erase("married")
	p.flags["married"] = false
	p.mental = maxf(0.0, p.mental - 5.0)
	p.stress += 12.0
	g.say("Вы расстались с %s." % npc.name, "bad")
	p.note("Расстался(лась) с %s." % npc.name)


static func ask_money(g: Sim, npc: Npc, out: Dictionary) -> void:
	var p := g.p
	npc.last_met = g.months
	if npc.aff > 35.0 and randf() < 0.3 + npc.trust / 200.0 + npc.aff / 300.0 and npc.income > 0.0:
		var amt: float = minf(npc.income / 12.0 * 1.5, g.unit() * 4.0)
		p.money += amt
		npc.aff -= 6.0
		npc.trust = maxf(0.0, npc.trust - 3.0)
		out["gain"] = amt
		g.say("%s одолжил(а) вам %s." % [npc.name, U.money(amt)], "money")
	else:
		npc.aff -= 5.0
		g.say("%s отказал(а) в деньгах." % npc.name, "info")


# ------------------------------------------------------------------ ежемесячные события
static func month(g: Sim) -> void:
	var p := g.p
	var ay: int = p.age_years()
	# затухание репутации
	p.rep["infamy"] = float(p.rep["infamy"]) * 0.996
	p.rep["fear"] = float(p.rep["fear"]) * 0.994
	p.rep["fame"] = float(p.rep["fame"]) * 0.997
	p.rep["trust"] += (50.0 - float(p.rep["trust"])) * 0.004
	p.online["privacy"] = minf(100.0, float(p.online["privacy"]) + 0.5)
	if p.record > 0.0 and p.jail_months <= 0:
		p.record = maxf(0.0, p.record - 0.0008)
	if p.jail_months > 0:
		return
	if ay >= 6 and ay < 20:
		_bullying(g)
	if ay < 18:
		_abuse(g)
	_friends(g)
	_partner(g)
	_enemies(g)
	_online_threats(g)


static func _friends(g: Sim) -> void:
	var p := g.p
	var ay: int = p.age_years()
	var q: float = (0.02 + float(p.skills["social"]) / 2500.0 + p.g_charm / 3000.0) * (2.0 if p.stage in ["school", "college", "uni"] else 1.0)
	if ay >= 4 and randf() < q:
		var n: Npc = g.make_npc("friend", maxf(4.0, float(ay) + randf() * 4.0 - 2.0), randf() < 0.5)
		n.aff = 28.0 + 14.0 * randf()
		n.last_met = g.months
		g.say("Вы подружились: %s." % n.name, "good")
	if p.partner_id < 0 and ay >= 16 and randf() < 0.01 + p.looks / 8000.0:
		var cand: Npc = g.make_npc("friend", maxf(16.0, float(ay) + randf() * 6.0 - 3.0), randf() < 0.5)
		cand.tags.append("crush")
		cand.aff = 32.0
		g.say("Вы заметили человека, который вам нравится: %s." % cand.name, "good")


static func _partner(g: Sim) -> void:
	var p := g.p
	var pn: Npc = p.npc_by_id(p.partner_id)
	if pn == null or not pn.alive:
		return
	pn.aff += 0.5 if p.happy > 50.0 else -0.4
	pn.aff -= 0.8 * float(p.rep["infamy"] > 40.0)
	if randf() < 0.02 + 0.02 * (p.g_aggr / 100.0 + pn.aggr):
		pn.aff -= 8.0
		g.say("Ссора с партнёром (%s)." % pn.name)
	pn.aff = clampf(pn.aff, -100.0, 100.0)
	if pn.aff < 5.0 and randf() < 0.25:
		p.partner_id = -1
		pn.role = "friend"
		p.flags["married"] = false
		p.mental = maxf(0.0, p.mental - 6.0)
		g.say("%s ушёл(а) от вас. Отношения закончились." % pn.name, "bad")
		p.note("Расставание с %s." % pn.name)
		News.emit(g, "divorce", {"success": 0.4})
		return
	# дети
	var fa: float = pn.age if not pn.female else float(p.age_years())
	var ma: float = pn.age if pn.female else float(p.age_years())
	if ma >= 18.0 and ma <= 42.0 and p.age_years() >= 18 and randf() < 0.008 * float(g.c["tfr"]) / 2.2 and p.kids < 6:
		var kid: Npc = g.make_npc("child", 0.0, randf() < 0.488)
		kid.aff = 80.0
		kid.income = 0.0
		p.kids += 1
		g.say("У вас родился ребёнок: %s!" % kid.name, "good")
		p.note("Родился ребёнок: %s." % kid.name)
		News.emit(g, "birth", {"success": 0.8})
		p.happy = minf(100.0, p.happy + 8.0)
		p.stress += 10.0


static func _bullying(g: Sim) -> void:
	var p := g.p
	var ay: int = p.age_years()
	var r: float = 0.03 + (50.0 - p.looks) * 0.0006 + (40.0 - float(p.skills["social"])) * 0.0004 - float(p.rep["fear"]) * 0.0007 - float(p.rep["respect"]) * 0.0003
	if p.stage != "school":
		r *= 0.3
	if randf() > clampf(r, 0.003, 0.2):
		return
	var cands: Array = []
	for nd in p.npcs:
		var n: Npc = nd
		if n.alive and n.role == "classmate" and n.aggr > 0.45 and n.fear < 40.0:
			cands.append(n)
	var b: Npc
	if cands.is_empty():
		b = g.make_npc("classmate", float(ay) + randf(), randf() < 0.5)
		b.aggr = 0.7
	else:
		b = cands[randi() % cands.size()]
	if not "bully" in b.tags:
		b.tags.append("bully")
	b.aff = minf(b.aff, -15.0)
	p.stats["bullied"] = int(p.stats["bullied"]) + 1
	p.stress += 20.0
	p.mental = maxf(0.0, p.mental - 4.0)
	var opts: Array = []
	opts.append(["Дать сдачи", func(): Acts.do_vec(g, Actions.vec_of("H=.45 IL=.4 RK=.5 EF=.5 VIS=.7 HOST=.6 PHY=.5"), "Дать сдачи: %s" % b.name, b, "", "", 1)])
	opts.append(["Рассказать учителю и родителям", func(): _report_bully(g, b)])
	opts.append(["Игнорировать и терпеть", func():
		p.mental = maxf(0.0, p.mental - 3.0)
		g.say("Вы промолчали. Это не прошло бесследно.", "bad")])
	if ay >= 9:
		opts.append(["Отомстить в сети (троллинг)", func(): Acts.do_vec(g, Actions.vec_of("H=.1 IL=.1 EF=.1 VIS=.6 HOST=.7 TEC=.3 FUN=.2"), "Потроллить: %s" % b.name, b, "", "", 1)])
	g.ask("Вас травят", "%s издевается над вами: насмешки, толчки, обидные сообщения. Как поступить?" % b.name, opts)


static func _report_bully(g: Sim, b: Npc) -> void:
	var p := g.p
	var school_q: float = 0.25 + 0.5 * float(g.c["wealth"]) * float(g.c["integrity"]) * 1.2 + 0.2 * float(g.c["order"])
	if randf() < school_q:
		b.aggr *= 0.6
		b.tags.erase("bully")
		b.aff -= 10.0
		p.stress -= 8.0
		g.say("Школа вмешалась: травля прекратилась.", "good")
	else:
		g.say("Взрослые не восприняли жалобу всерьёз. Хулиган стал злее.", "bad")
		b.aff -= 10.0
		p.stress += 8.0


static func _abuse(g: Sim) -> void:
	var p := g.p
	var ay: int = p.age_years()
	if ay < 2:
		return
	for role in ["mother", "father"]:
		for nd in g.npcs_by_role(role):
			var par: Npc = nd
			if "absent" in par.tags:
				continue
			var r: float = 0.03 * par.aggr * par.aggr * (2.0 if "drinks" in par.tags else 1.0) * (1.0 + (1.0 - p.family_q) * 0.5)
			if "watched" in par.tags:
				r *= 0.2
			if randf() < r:
				_abuse_event(g, par)
				return


static func _abuse_event(g: Sim, par: Npc) -> void:
	var p := g.p
	var ay: int = p.age_years()
	p.abused += 1
	p.stress += 30.0
	p.mental = maxf(0.0, p.mental - 8.0)
	par.aff = clampf(par.aff - 12.0, -100.0, 100.0)
	par.hurt = par.hurt
	g.say("%s в гневе применил(а) физическую силу к вам." % par.role_ru().capitalize(), "bad")
	if randf() < 0.5:
		Health.injure(g, U.pick(["bruise", "bruise", "sprain", "fracture"]), 10.0 + 20.0 * randf(), "Вы получили травму дома.")
	p.note("Жестокое обращение со стороны родителя.")
	var opts: Array = []
	opts.append(["Рассказать учителю", func(): _abuse_report(g, par, 0.45)])
	opts.append(["Позвонить на детскую горячую линию / в полицию", func(): _abuse_report(g, par, 0.7)])
	if ay >= 13:
		opts.append(["Дать отпор", func(): Acts.do_vec(g, Actions.vec_of("H=.5 IL=.3 RK=.6 EF=.5 VIS=.4 HOST=.6 PHY=.5"), "Дать отпор: %s" % par.name, par, "", "", 1)])
	if ay >= 12:
		opts.append(["Уйти к родственникам или друзьям", func():
			p.stress -= 15.0
			p.mental = minf(100.0, p.mental + 5.0)
			par.aggr *= 0.8
			g.say("Вы временно пожили у других людей. Дома стало чуть спокойнее.", "info")])
	opts.append(["Терпеть и молчать", func():
		g.say("Вы промолчали. Внутри копится тревога.", "bad")
		p.stress += 10.0])
	g.ask("Дома беда", "%s сорвался(лась) на вас. Что вы сделаете?" % par.name, opts)


static func _abuse_report(g: Sim, par: Npc, strength: float) -> void:
	var act: float = strength * (0.25 + 0.75 * float(g.c["wealth"]) * float(g.c["integrity"]) * 1.3 + 0.3 * float(g.c["order"])) * 0.9
	if randf() < act:
		par.tags.append("watched")
		par.aggr *= 0.5
		par.aff -= 8.0
		g.say("Органы опеки провели проверку. Родителю сделали жёсткое предупреждение — давление дома ослабло.", "good")
		g.p.stress -= 15.0
	else:
		g.say("В вашей стране такое часто считают «семейным делом»: помощи вы не получили.", "bad")
		par.aff -= 6.0
		g.p.stress += 8.0


static func _enemies(g: Sim) -> void:
	var p := g.p
	for nd in p.npcs:
		var n: Npc = nd
		if not n.alive or n.aff > -55.0 or n.aggr < 0.35 or n.age < 14.0:
			continue
		if not (n.knows.has("violence") or n.knows.has("kill") or n.knows.has("theft") or n.knows.has("dox")):
			continue
		var r: float = 0.012 * n.aggr * (1.0 - float(p.rep["fear"]) / 140.0)
		if randf() < r:
			var serious: bool = n.aggr > 0.8 and randf() < 0.4
			g.say("%s подстерёг(ла) вас и отомстил(а)." % n.name, "bad")
			Health.injure(g, "stab" if serious else U.pick(["bruise", "fracture", "concussion"]), 40.0 + 25.0 * randf() if serious else 15.0 + 25.0 * randf(), "Вы пострадали от нападения мстителя.")
			p.note("Нападение мстителя (%s)." % n.name)
			n.aff = maxf(n.aff, -60.0)
			Justice.report_by(g, n, "нападение на вас")
			return
		if n.aff < -60.0 and n.knows.has("violence") and randf() < 0.02 * float(g.c["order"]):
			Justice.report_by(g, n, "ваши прошлые преступления")
			return


static func _online_threats(g: Sim) -> void:
	var p := g.p
	var ay: int = p.age_years()
	if ay < 10:
		return
	var fol: int = int(p.online["followers"])
	if fol > 2000 and randf() < 0.02:
		p.online["troll"] = float(p.online["troll"]) + 1.0
		p.mental = maxf(0.0, p.mental - 3.0)
		g.say("Хейтеры устроили травлю в комментариях.", "bad")
	var doxer: Npc = null
	for nd in p.npcs:
		var n: Npc = nd
		if n.alive and n.aff < -50.0 and n.tech > 0.4 and n.age >= 12.0 and not n.knows.is_empty():
			doxer = n
			break
	var r: float = 0.002 + (0.004 if fol > 20000 else 0.0)
	if doxer != null:
		r += 0.01 * doxer.tech
	r *= (1.2 - float(p.online["privacy"]) / 130.0)
	if randf() < r:
		p.online["privacy"] = 0.0
		p.online["doxxed"] = int(p.online["doxxed"]) + 1
		p.stats["doxxed"] = int(p.stats["doxxed"]) + 1
		p.mental = maxf(0.0, p.mental - 8.0)
		p.stress += 25.0
		rep(g, "trust", -3.0)
		var who: String = doxer.name if doxer != null else "неизвестные"
		g.say("Ваши личные данные выложили в сеть (%s). Вам звонят и пишут незнакомые люди." % who, "bad")
		p.note("Меня докснули.")
		var opts: Array = []
		opts.append(["Заявить в полицию", func(): g.say("Полиция приняла заявление." if randf() < float(g.c["order"]) else "Полиция не стала заниматься: «это интернет».", "info")])
		opts.append(["Сменить номера и аккаунты (потратить деньги)", func():
			p.money = maxf(0.0, p.money - g.unit() * 0.5)
			p.online["privacy"] = 55.0
			g.say("Вы закрыли аккаунты и сменили номер.", "info")])
		opts.append(["Игнорировать", func(): p.stress += 10.0])
		g.ask("Вас докснули", "Ваши адрес и телефон оказались в открытом доступе.", opts)
		if not p.job.is_empty() and randf() < 0.15:
			g.say("Работодатель из-за скандала уволил вас.", "bad")
			p.job = {}
