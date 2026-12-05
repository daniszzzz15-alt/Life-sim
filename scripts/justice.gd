class_name Justice
extends RefCounted
## Преступление → розыск → арест → суд → тюрьма. Вероятности зависят от страны: порядок и коррупция,
## суровость (заключённых на 100 тыс.), смертная казнь. Взятки работают там, где коррупция высока.


static func detect_prob(g: Sim, sev: float, victim: Npc, vis: float, digital: bool) -> float:
	var p := g.p
	var order: float = float(g.c["order"])
	var base: float = 0.12 + 0.6 * order
	var stealth: float = clampf(float(p.skills["crime"]) / 160.0 + (float(p.skills["tech"]) / 200.0 if digital else 0.0), 0.0, 0.65)
	var d: float = base * (1.0 - stealth) * (0.55 + 0.9 * vis) * (0.65 + 0.7 * sev)
	if victim != null:
		if victim.role in ["mother", "father", "sibling", "partner", "child", "friend", "neighbor", "classmate"]:
			d += 0.25
		elif victim.alive:
			d += 0.1
		else:
			d += 0.15
	d += p.wanted * 0.2 + float(p.rep["infamy"]) / 500.0
	d += News.detect_bonus(g, sev >= 0.5)       # розыск и паника после новостей
	return clampf(d, 0.02, 0.97)


## Возвращает true, если поймали (дальнейшее — через решение игрока)
static func commit(g: Sim, kind: String, sev: float, victim: Npc, success: bool, loot: float, vis: float, label: String) -> bool:
	var p := g.p
	g.last_caught = false
	if sev < 0.05:
		return false
	p.stats["crimes"] = int(p.stats["crimes"]) + 1
	News.note_commit(g, kind)
	var digital: bool = kind in ["кибератака", "доксинг", "травля/кибербуллинг"]
	var d: float = detect_prob(g, sev * (1.0 if success else 0.7), victim, vis, digital)
	# слабые проступки наказывают, только если страна строгая и порядок хороший
	if sev < 0.2:
		d *= 0.4 + 0.6 * float(g.c["order"])
	if randf() >= d:
		if sev >= 0.5:
			g.say("Полиция ищет виновного, но вас пока не вычислили.", "crime")
			p.wanted = minf(1.0, p.wanted + sev * 0.15)
		News.crime(g, kind, "committed", sev, victim, {"loot": loot, "success": 0.7 if success else 0.3})
		return false
	g.last_caught = true
	if p.age_years() < 14:
		g.say("Взрослые узнали о вашем проступке (%s). Вас отругали, родителей вызвали к школьному психологу." % kind, "bad")
		p.stress += 12.0
		for par in g.npcs_by_role("mother") + g.npcs_by_role("father"):
			par.aff -= 6.0
		return true
	if int(p.flags.get("bribe_credit", 0)) > 0 and randf() < 0.8:
		p.flags["bribe_credit"] = int(p.flags["bribe_credit"]) - 1
		g.say("Дело по статье «%s» замяли благодаря прежнему подкупу." % kind, "crime")
		return true
	_caught(g, kind, sev, victim)
	return true


static func _caught(g: Sim, kind: String, sev: float, victim: Npc) -> void:
	var p := g.p
	var opts: Array = []
	opts.append(["Сдаться полиции", func(): _arrest(g, kind, sev, victim, 0.0)])
	opts.append(["Бежать (скрыться)", func(): _flee(g, kind, sev, victim)])
	var integrity: float = float(g.c["integrity"])
	var bribe_cost: float = g.unit() * (2.0 + 14.0 * sev)
	if integrity < 0.75 and p.money >= bribe_cost:
		opts.append(["Предложить взятку (%s)" % U.money(bribe_cost), func(): _bribe(g, kind, sev, victim, bribe_cost)])
	var txt := "Вас вычислили по делу: «%s». Полиция уже здесь." % kind
	if sev >= 0.9:
		txt = "Вас вычислили по самому тяжкому обвинению: «%s»." % kind
	g.ask("Полиция!", txt, opts)


static func _flee(g: Sim, kind: String, sev: float, victim: Npc) -> void:
	var p := g.p
	var ch: float = clampf(0.25 + float(p.skills["physical"]) / 220.0 + p.g_ath / 330.0 + float(p.skills["crime"]) / 400.0 - float(g.c["order"]) * 0.3, 0.05, 0.8)
	if randf() < ch:
		g.say("Вам удалось скрыться. Теперь вы в розыске.", "crime")
		p.wanted = minf(1.0, p.wanted + 0.3 + sev * 0.4)
		News.crime(g, kind, "escaped", sev, victim)
		p.flags["case_at_large"] = {"kind": kind, "sev": sev, "vic": victim.name if victim != null else ""}
		p.stress += 25.0
	else:
		g.say("Побег не удался: вас задержали (с отягчающими).", "bad")
		_arrest(g, kind, minf(1.0, sev * 1.2 + 0.05), victim, 0.1)


static func _bribe(g: Sim, kind: String, sev: float, victim: Npc, cost: float) -> void:
	var p := g.p
	if p.money < cost:
		g.say("У вас нет таких денег. Приходится сдаться.", "bad")
		_arrest(g, kind, sev, victim, 0.0)
		return
	p.money -= cost
	var ch: float = (1.0 - float(g.c["integrity"])) * 0.9 - 0.15 * sev
	if randf() < ch:
		g.say("Полицейский взял деньги. Дело закрыто.", "crime")
		p.note("Откупился(лась) от полиции.")
	else:
		g.say("Взятка не сработала — вас обвиняют ещё и в её даче.", "bad")
		_arrest(g, kind, minf(1.0, sev + 0.15), victim, 0.1)


static func _arrest(g: Sim, kind: String, sev: float, victim: Npc, ev_bonus: float) -> void:
	var p := g.p
	p.stats["arrests"] = int(p.stats["arrests"]) + 1
	var left: int = 1 + int((1.0 - float(g.c["order"])) * 6.0 * randf()) + int(sev * 3.0)
	var ev: float = clampf(0.45 + (0.25 if victim != null else 0.0) + ev_bonus + 0.2 * randf() - float(p.skills["crime"]) / 400.0, 0.1, 0.98)
	p.case = {"kind": kind, "sev": sev, "left": left, "ev": ev, "vic": victim.name if victim != null else ""}
	p.rep["infamy"] = minf(100.0, float(p.rep["infamy"]) + 8.0 * sev)
	g.say("Вас арестовали: «%s». Назначен суд." % kind, "crime")
	p.note("Арестован(а): %s." % kind)
	News.crime(g, kind, "arrested", sev, victim)
	p.stress += 25.0
	if sev >= 0.6:
		p.jail_months = left + 1
		g.say("До суда вас содержат под стражей.", "crime")


static func report_by(g: Sim, n: Npc, what: String) -> void:
	var p := g.p
	if not p.case.is_empty() or p.jail_months > 0:
		return
	if what.contains("нападение"):
		g.say("%s подал(а) заявление в полицию." % n.name, "info")
		return
	if int(p.stats["crimes"]) > 0 and randf() < float(g.c["order"]) * 0.8:
		var sev: float = clampf(0.2 + 0.1 * float(p.stats["crimes"]), 0.2, 0.7)
		g.say("%s заявил(а) на вас в полицию." % n.name, "crime")
		_arrest(g, "прошлые преступления", sev, n, 0.1)


# ------------------------------------------------------------------ кража, ограбление, киберпреступления
static func property_crime(g: Sim, v: PackedFloat32Array, npc: Npc, label: String, out: Dictionary) -> void:
	var p := g.p
	var u: float = g.unit()
	var kind := "кража"
	var sev := 0.3
	var digital: bool = v[Acts.TEC] > 0.5
	if digital:
		kind = "кибератака"
		sev = 0.5
	elif v[Acts.H] > 0.3:
		kind = "ограбление"
		sev = 0.72
	elif v[Acts.SUB] > 0.5:
		kind = "торговля наркотиками"
		sev = 0.6
	elif v[Acts.GAIN] < 0.2:
		sev = 0.2
	var lab: String = TinyNet.norm(label)
	var loot_mul := 1.0
	for w in ["мошен", "обман", "развест", "лохотрон", "пирамид", "подделать", "подделк", "фальшив", "аферу", "афер", "инсайд", "отмыть", "легализ", "растрат", "присво", "страховк", "пенсионер", "поддельн"]:
		if lab.contains(String(w)):
			kind = "мошенничество"
			sev = maxf(sev, 0.42)
			loot_mul = 1.4
			break
	for w in ["шантаж", "вымог", "рэкет", "крышев"]:
		if lab.contains(String(w)):
			kind = "вымогательство"
			sev = maxf(sev, 0.6)
			break
	for w in ["похит", "заложник", "выкуп"]:
		if lab.contains(String(w)):
			kind = "похищение"
			sev = 0.9
			loot_mul = 3.0
			break
	for w in ["диверс", "саботаж", "взорвать мост", "подорвать"]:
		if lab.contains(String(w)):
			kind = "диверсия"
			sev = maxf(sev, 0.8)
			break
	var ps: float = 0.34 + float(p.skills["crime"]) / 150.0 + p.g_ath / 500.0 - float(g.c["order"]) * 0.2
	if digital:
		ps += float(p.skills["tech"]) / 150.0 - 0.1
	if npc != null:
		ps -= npc.aggr * 0.12
	ps = clampf(ps, 0.08, 0.92)
	var loot: float = u * (1.5 + 40.0 * pow(v[Acts.GAIN], 1.5)) * (0.5 + randf())
	if digital:
		loot *= 0.6 + float(p.skills["tech"]) / 60.0
	loot *= loot_mul
	if p.age_years() < 14:
		loot *= 0.2
	var success: bool = randf() < ps
	p.add_skill("crime", 2.0)
	if success:
		p.money += loot
		out["gain"] = loot
		g.say("%s удалась: вы получили %s." % [kind.capitalize(), U.money(loot)], "crime")
		if npc != null:
			npc.aff -= 40.0
			npc.trust = 0.0
			npc.knows["theft"] = true
			Social.spread(g, "theft", 0.7, npc)
		Social.rep(g, "infamy", sev * 3.0)
		Social.rep(g, "trust", -sev * 5.0)
	else:
		g.say("Попытка (%s) сорвалась." % kind, "bad")
		if v[Acts.H] > 0.3 and randf() < 0.3:
			Health.injure(g, "bruise", 15.0, "Вас ударили при попытке ограбления.")
			out["hurt"] = true
	if commit(g, kind, sev * (1.0 if success else 0.6), npc, success, loot, v[Acts.VIS], label):
		out["caught"] = true


static func petty_crime(g: Sim, v: PackedFloat32Array, npc: Npc, label: String, out: Dictionary) -> void:
	var p := g.p
	if v[Acts.SUB] > 0.45:
		# хранение/употребление запрещённых веществ
		var r: float = 0.01 + float(g.c["harsh"]) * float(g.c["order"]) * 0.03
		if randf() < r:
			g.say("Полиция нашла у вас запрещённые вещества.", "crime")
			if commit(g, "хранение наркотиков", 0.25 * pow(float(g.c["harsh"]), 0.5), null, true, 0.0, 0.6, label):
				out["caught"] = true
		return
	var sev: float = 0.12 + 0.2 * v[Acts.IL]
	var pk := "вандализм/нарушение порядка"
	var pl: String = TinyNet.norm(label)
	for w in ["призыв", "армии", "мобилиз", "откосить", "откос"]:
		if pl.contains(String(w)):
			pk = "уклонение от призыва"
			sev = maxf(sev, 0.3)
			break
	g.say("Вы совершили правонарушение (%s)." % label, "crime")
	if npc != null:
		npc.aff -= 15.0
	Social.rep(g, "infamy", 1.0)
	if commit(g, pk, sev, npc, true, 0.0, v[Acts.VIS], label):
		out["caught"] = true


# ------------------------------------------------------------------ помесячно: суд, тюрьма, розыск
static func month(g: Sim) -> void:
	var p := g.p
	if p.jail_months > 0 and p.case.is_empty():
		_prison_month(g)
	if not p.case.is_empty():
		p.case["left"] = int(p.case["left"]) - 1
		if int(p.case["left"]) <= 0:
			_trial(g)
	if p.wanted > 0.0:
		p.wanted = maxf(0.0, p.wanted - 0.01)
		var ac: Dictionary = p.flags.get("case_at_large", {})
		if not ac.is_empty() and randf() < p.wanted * float(g.c["order"]) * 0.12:
			g.say("Вас нашла и задержала полиция.", "crime")
			p.flags.erase("case_at_large")
			_arrest(g, String(ac["kind"]), float(ac["sev"]), null, 0.0)


static func _trial(g: Sim) -> void:
	var p := g.p
	var cs: Dictionary = p.case
	var sev: float = cs["sev"]
	var opts: Array = []
	var lawyer_cost: float = g.unit() * (3.0 + 12.0 * sev)
	opts.append(["Государственный защитник", func(): _verdict(g, 0.0, false)])
	if p.money >= lawyer_cost:
		opts.append(["Нанять адвоката (%s)" % U.money(lawyer_cost), func():
			p.money -= lawyer_cost
			_verdict(g, 0.22, false)])
	if float(g.c["integrity"]) < 0.7 and p.money >= lawyer_cost * 1.5:
		opts.append(["Подкупить судью (%s)" % U.money(lawyer_cost * 1.5), func():
			p.money -= lawyer_cost * 1.5
			_verdict(g, 0.0, true)])
	News.crime(g, String(cs["kind"]), "trial", sev, null)
	g.ask("Суд", "Заседание по делу «%s». Улики против вас: %d%%." % [cs["kind"], int(float(cs["ev"]) * 100.0)], opts)


static func _verdict(g: Sim, lawyer: float, bribe: bool) -> void:
	var p := g.p
	var cs: Dictionary = p.case
	if cs.is_empty():
		return
	var sev: float = cs["sev"]
	var order: float = float(g.c["order"])
	var harsh: float = float(g.c["harsh"])
	var pc: float = clampf(0.25 + 0.6 * order * float(cs["ev"]) + 0.25 * float(cs["ev"]) - lawyer, 0.03, 0.97)
	if bribe:
		pc *= 1.0 - (1.0 - float(g.c["integrity"])) * 0.9
	p.case = {}
	p.jail_months = 0
	if randf() >= pc:
		g.say("Суд оправдал вас по делу «%s»." % cs["kind"], "good")
		News.crime(g, String(cs["kind"]), "acquitted", sev, null)
		return
	var ay: int = p.age_years()
	p.flags["last_crime"] = String(cs["kind"])
	p.flags["last_sev"] = sev
	p.record = minf(1.0, p.record + sev * 0.6)
	p.rep["infamy"] = minf(100.0, float(p.rep["infamy"]) + 6.0 * sev)
	if cs["kind"] == "убийство" and bool(g.c["dp"]) and randf() < 0.11 * harsh:
		p.note("Приговорён(а) к смертной казни.")
		News.crime(g, String(cs["kind"]), "convicted", sev, null, {"years_text": "смертную казнь"})
		g.die("казнь по приговору суда")
		return
	if sev < 0.22:
		var fine: float = g.unit() * (0.3 + 3.0 * sev) * harsh
		p.money -= fine
		if p.money < 0.0:
			p.debt += -p.money
			p.money = 0.0
		g.say("Приговор: штраф %s (дело «%s»)." % [U.money(fine), cs["kind"]], "crime")
		News.crime(g, String(cs["kind"]), "convicted", sev, null, {"years_text": "штраф"})
		return
	var months: int = int(pow(sev, 1.6) * 100.0 * harsh * (0.5 + randf()))
	if sev >= 0.9:
		months = maxi(months, 96)
	if ay < 18:
		months = int(months * 0.35)
	if sev < 0.45 and months < 12 and randf() < 0.6:
		g.say("Приговор: условное наказание (дело «%s»)." % cs["kind"], "crime")
		p.record = minf(1.0, p.record + 0.05)
		News.crime(g, String(cs["kind"]), "convicted", sev, null, {"years_text": "условный срок"})
		return
	months = maxi(months, 1)
	p.jail_months = months
	p.stats["jail_total"] = int(p.stats.get("jail_total", 0)) + months
	g.say("Приговор: %s лишения свободы (дело «%s»)." % [_dur(months), cs["kind"]], "crime")
	News.crime(g, String(cs["kind"]), "convicted", sev, null, {"months": months})
	p.note("Осуждён(а) на %s: %s." % [_dur(months), cs["kind"]])
	if not p.job.is_empty():
		p.job = {}
	if p.stage in ["school", "college", "uni", "grad"] and months > 6:
		p.stage = "none"
		p.in_school = false
	Social.spread(g, "jail", 1.0, null)
	for n in g.p.npcs:
		var nn: Npc = n
		if nn.role == "partner" and months > 12 and randf() < 0.6:
			nn.aff -= 40.0


static func _dur(m: int) -> String:
	if m >= 24:
		return "%.1f года" % (float(m) / 12.0)
	return "%d мес." % m


static func _prison_month(g: Sim) -> void:
	var p := g.p
	p.jail_months -= 1
	p.add_skill("crime", 0.4)
	p.stress += 8.0
	if randf() < 0.04 * (0.5 + float(g.c["harsh"]) * 0.3 + (1.0 - float(g.c["order"]))):
		Health.injure(g, U.pick(["bruise", "fracture", "stab"]), 15.0 + 30.0 * randf(), "В тюрьме вас избили заключённые.")
	if randf() < 0.05 and not p.gang:
		g.ask("В камере", "Старожилы предлагают «защиту» и связи — взамен на вступление в группировку.",
			[["Согласиться", func():
				p.gang = true
				p.skills["crime"] = minf(100.0, float(p.skills["crime"]) + 8.0)
				Social.rep(g, "fear", 8.0)
				g.say("Вы связались с группировкой.", "crime")],
			["Отказаться", func(): g.say("Вы держитесь особняком.", "info")]])
	if p.jail_months <= 0:
		g.say("Вы вышли на свободу. Судимость будет мешать при поиске работы.", "good")
		p.note("Освободился(лась) из тюрьмы.")
		News.crime(g, String(p.flags.get("last_crime", "убийство")), "released", float(p.flags.get("last_sev", 0.5)), null)
		p.wanted = 0.0
		for nd in p.npcs:
			var n: Npc = nd
			if n.alive and n.knows.has("jail"):
				n.aff -= 3.0
