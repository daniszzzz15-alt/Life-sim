class_name Life
extends RefCounted
## Школа и учёба, работа и деньги, семья и окружение (помесячно).


static func edu_name(e: int) -> String:
	return ["нет", "начальное", "среднее", "колледж", "университет", "аспирантура"][clampi(e, 0, 5)]


static func stage_name(p: Person) -> String:
	match p.stage:
		"baby":
			return "малыш"
		"kinder":
			return "детский сад"
		"school":
			return "школа"
		"college":
			return "колледж"
		"uni":
			return "университет"
		"grad":
			return "аспирантура"
		"army":
			return "армия"
	return ""


static func month(g: Sim) -> void:
	var p := g.p
	p.flags["winter"] = g.w.month in [11, 0, 1]
	_school(g)
	_money(g)
	_npcs(g)


# ------------------------------------------------------------------ школа
static func _school(g: Sim) -> void:
	var p := g.p
	var ay: int = p.age_years()
	if p.age_m == 72:
		var enr: float = clampf(0.55 + 0.45 * float(g.c["wealth"]) + 0.15 * p.family_q - 0.3 * g.war_here(), 0.3, 0.99)
		if randf() < enr:
			p.stage = "school"
			p.stage_left = 144
			p.in_school = true
			for i in 5:
				var cm: Npc = g.make_npc("classmate", 6.0 + randf(), randf() < 0.5)
				cm.aff = 15.0 + 20.0 * randf()
				cm.aggr = clampf(0.3 + 0.2 * U.gauss(), 0.0, 1.0)
			g.make_npc("teacher", 28.0 + randf() * 25.0, randf() < 0.7).aff = 20.0
			g.say("Вы пошли в школу. Появились одноклассники и учитель.", "good")
			p.note("Пошёл(ла) в школу.")
		else:
			p.stage = "none"
			g.say("Ваша семья не смогла или не захотела отдать вас в школу.", "bad")
			p.note("Не пошёл(ла) в школу.")
	if p.stage == "none" and ay >= 14 and p.edu < 2 and float(p.flags.get("selfstudy", 0.0)) >= 100.0:
		p.edu = 2
		g.say("Вы сдали экзамены экстерном и получили аттестат.", "good")
		p.note("Получил(а) аттестат экстерном.")
		p.flags["selfstudy"] = 0.0
	if p.stage in ["school", "college", "uni", "grad"]:
		p.in_school = true
		p.stage_left -= 1
		var tg: float = 28.0 + 0.45 * p.smarts + 0.35 * float(p.skills["study"]) + 0.1 * p.mental - float(p.flags.get("skips", 0.0)) * 2.0 + 6.0 * U.gauss()
		p.gpa += (tg - p.gpa) * 0.15
		p.gpa = clampf(p.gpa, 0.0, 100.0)
		p.flags["skips"] = maxf(0.0, float(p.flags.get("skips", 0.0)) - 0.5)
		p.smarts = minf(100.0, p.smarts + 0.03 * (1.0 if ay < 18 else 0.3))
		if p.stage == "school":
			# ранний уход из школы в бедных странах
			if ay >= 11 and ay < 17 and randf() < 0.0025 * (1.1 - float(g.c["wealth"])) * (1.2 - p.family_q) * (1.0 + g.war_here()):
				p.stage = "none"
				p.in_school = false
				g.say("Семья нуждается в деньгах: вам пришлось бросить школу.", "bad")
				p.note("Бросил(а) школу.")
			if p.age_m == 144 and p.edu < 1:
				p.edu = 1
				g.say("Вы закончили начальную школу.", "good")
		if p.stage in ["college", "uni", "grad"]:
			_tuition(g)
			if p.gpa < 22.0:
				p.flags["fail"] = int(p.flags.get("fail", 0)) + 1
				if int(p.flags["fail"]) > 6:
					g.say("Вас отчислили за неуспеваемость.", "bad")
					p.note("Отчислен(а) из %s." % ("университета" if p.stage == "uni" else "колледжа"))
					p.stage = "none"
					p.in_school = false
					p.flags["fail"] = 0
			else:
				p.flags["fail"] = 0
		if p.stage_left <= 0 and p.stage != "none":
			_graduate(g)
	elif p.stage == "none":
		p.in_school = false


static func _tuition(g: Sim) -> void:
	var p := g.p
	var fee: float = float(g.c["gdp_pc"]) * (0.02 + 0.30 * float(g.c["wealth"])) / 12.0
	if p.gpa >= 85.0:
		fee *= 0.3
	if p.stage == "college":
		fee *= 0.5
	var parents_alive := false
	for n in g.npcs_by_role("mother") + g.npcs_by_role("father"):
		parents_alive = true
	if parents_alive and p.family_q > 0.45 and p.age_years() < 25:
		return
	if p.money >= fee:
		p.money -= fee
	else:
		p.debt += fee


static func _graduate(g: Sim) -> void:
	var p := g.p
	match p.stage:
		"school":
			p.stage = "none"
			p.in_school = false
			if p.gpa >= 25.0:
				p.edu = maxi(p.edu, 2)
				g.say("Вы окончили школу (средний балл %d)." % int(p.gpa), "good")
				p.note("Окончил(а) школу.")
			else:
				p.edu = maxi(p.edu, 1)
				g.say("Вы не смогли получить аттестат.", "bad")
			_after_school(g)
		"college":
			p.stage = "none"
			p.in_school = false
			p.edu = maxi(p.edu, 3)
			g.say("Вы окончили колледж и получили профессию.", "good")
			p.note("Окончил(а) колледж.")
		"uni":
			p.stage = "none"
			p.in_school = false
			p.edu = maxi(p.edu, 4)
			g.say("Вы окончили университет (диплом).", "good")
			p.note("Окончил(а) университет.")
			if p.gpa >= 55.0 and p.debt < g.unit() * 60.0:
				g.ask("Аспирантура", "Научный руководитель предлагает остаться в аспирантуре (3 года).",
					[["Поступить в аспирантуру", func(): start_stage(g, "grad", 36)], ["Искать работу", func(): pass]])
		"grad":
			p.stage = "none"
			p.in_school = false
			p.edu = maxi(p.edu, 5)
			g.say("Вы защитили диссертацию.", "good")
			p.note("Защитил(а) диссертацию.")
			p.add_skill("study", 15.0)


static func start_stage(g: Sim, stage: String, months: int) -> void:
	g.p.stage = stage
	g.p.stage_left = months
	g.p.in_school = true
	g.p.gpa = clampf(g.p.gpa, 40.0, 90.0)
	g.say("Вы начали учёбу: %s." % stage_name(g.p), "good")
	g.p.note("Поступил(а): %s." % stage_name(g.p))


static func _after_school(g: Sim) -> void:
	var p := g.p
	var opts: Array = []
	var admit: float = clampf((p.gpa - 30.0) / 55.0 + 0.1 + 0.2 * p.family_q + 0.15 * float(g.c["wealth"]), 0.03, 0.97)
	if p.edu >= 2:
		opts.append(["Поступить в университет (шанс %d%%)" % int(admit * 100.0), func():
			if randf() < admit:
				start_stage(g, "uni", 48)
			else:
				g.say("Вы не прошли по конкурсу в университет.", "bad")
				p.note("Не поступил(а) в университет.")])
		opts.append(["Поступить в колледж", func(): start_stage(g, "college", 24)])
	opts.append(["Сразу искать работу", func(): g.say("Вы вышли во взрослую жизнь без учёбы после школы.")])
	if not p.female and String(p.iso) in ["KOR", "ISR", "RUS", "UKR", "TUR", "IRN", "EGY", "GRC", "FIN", "SGP", "CHE", "AUT", "NOR", "SWE", "TWN", "THA", "BRA", "COL", "ARM", "AZE", "BLR", "VNM", "MYS"] and randf() < 0.9:
		opts.append(["Пойти на срочную службу (12 месяцев)", func(): start_stage(g, "army", 12)])
	g.ask("Школа окончена", "Что дальше? Окончание школы — первая настоящая развилка жизни.", opts)


# ------------------------------------------------------------------ деньги и работа
static func _money(g: Sim) -> void:
	var p := g.p
	var ay: int = p.age_years()
	var u: float = g.unit()
	if p.stage == "army":
		p.money += u * 0.25
		p.add_skill("physical", 0.8)
		if p.stage_left <= 1:
			p.stage = "none"
			g.say("Вы отслужили в армии.", "good")
			p.note("Отслужил в армии.")
	# карманные деньги
	if ay >= 8 and ay < 18 and p.family_q > 0.3 and p.money < u * 0.5 and p.jail_months <= 0:
		p.money += u * 0.03 * (0.3 + p.family_q)
	# работа
	if not p.job.is_empty() and p.jail_months <= 0:
		var j: Dictionary = p.job
		var pay: float = float(j["sal"]) * (0.88 + 0.24 * p.perf / 100.0) * g.w.econ_factor()
		p.money += pay
		p.exp_m += 1
		j["months"] = int(j["months"]) + 1
		var tgt: float = 40.0 + 0.2 * p.smarts + 0.25 * float(p.skills.get(String(j.get("sk", "social")) if String(j.get("sk", "")) != "" else "social", 0.0)) + 0.1 * p.mental - float(p.lifestyle["alc"]) * 0.1
		p.perf += (tgt - p.perf) * 0.1
		p.perf = clampf(p.perf, 0.0, 100.0)
		var def: Dictionary = Actions.job_def(String(j["id"]))
		if String(j.get("sk", "")) != "":
			p.add_skill(String(j["sk"]), 0.25)
		# повышение
		if p.perf > 62.0 and int(j["months"]) > 14 and int(j["months"]) % 12 == 0 and randf() < 0.35:
			j["lvl"] = int(j["lvl"]) + 1
			j["sal"] = float(j["sal"]) * (1.15 + 0.1 * randf())
			g.say("Вас повысили: %s (уровень %d). Зарплата растёт." % [String(j["n"]), int(j["lvl"])], "good")
			p.note("Повышение: %s." % String(j["n"]))
		# увольнение
		var fire: float = 0.003 + (0.012 if g.w.recession > 0 else 0.0) + (0.025 if p.perf < 30.0 else 0.0) + p.record * 0.004
		if p.rep["infamy"] > 50.0:
			fire += 0.01
		if g.war_here() > 0.6:
			fire += 0.01
		if randf() < fire:
			g.say("Вас уволили с работы (%s)." % String(j["n"]), "bad")
			p.note("Потерял(а) работу.")
			p.job = {}
			p.stress += 15.0
	elif p.jail_months <= 0 and ay >= 18:
		p.jobless_months += 1
		if p.stage in ["none", "baby"] or p.stage == "":
			if float(g.c["wealth"]) > 0.6 and p.jobless_months <= 6 and p.exp_m > 6:
				p.money += u * 0.4
			elif ay < 65 and not p.in_school:
				p.money += u * (0.3 if float(g.c["wealth"]) < 0.55 else 0.15) * (0.4 + randf()) * (1.0 if p.health > 40.0 else 0.3)
	# расходы
	var rich_family: bool = p.family_q > 0.35 and ay < 24 and (p.in_school or p.stage == "none")
	var kid_support: bool = ay < 18 or (rich_family and p.stage in ["college", "uni", "grad"])
	var parents: bool = not g.npcs_by_role("mother").is_empty() or not g.npcs_by_role("father").is_empty()
	if ay >= 16 and not parents and ay < 20 and p.job.is_empty():
		kid_support = false
	if p.jail_months <= 0 and p.stage != "army" and not (kid_support and parents) and ay >= 16:
		var exp_: float = u * 0.52
		if p.partner_id >= 0:
			exp_ *= 0.8
		exp_ += u * 0.2 * minf(float(p.kids), 3.0)
		if ay >= 65:
			exp_ *= 0.9
		if String(p.flags.get("home", "")) == "own":
			exp_ *= 0.88
		if p.money >= exp_:
			p.money -= exp_
		else:
			var sh: float = exp_ - p.money
			p.money = 0.0
			# семья, случайные заработки и государство покрывают большую часть нехватки
			sh *= 0.3 if (parents or float(g.c["wealth"]) > 0.55) else 0.5
			var cap_d: float = u * 30.0
			if p.debt + sh > cap_d:
				sh = maxf(0.0, cap_d - p.debt)
				p.health = maxf(0.0, p.health - 0.4)
			p.debt += sh
			p.stress += 4.0
	# долги и инвестиции
	if p.debt > 0.0:
		p.debt *= 1.0 + float(p.flags.get("debt_rate", 0.007))
		if p.money > u * 2.0:
			var rp: float = minf(p.debt, (p.money - u * 2.0) * 0.5)
			p.money -= rp
			p.debt -= rp
		if p.debt < 1.0:
			p.debt = 0.0
	if p.invested > 0.0:
		var mu: float = 0.004 + 0.004 * g.w.cycle - (0.01 if g.w.recession > 0 else 0.0)
		p.invested *= maxf(0.5, 1.0 + mu + 0.04 * U.gauss())
	# пенсия
	if ay >= 63 and p.job.is_empty() and p.jail_months <= 0:
		p.money += u * (0.1 + 0.4 * float(g.c["wealth"])) * clampf(p.exp_m / 240.0, 0.3, 1.0)


# ------------------------------------------------------------------ окружение
static func _npcs(g: Sim) -> void:
	var p := g.p
	var b: float = float(p.flags["b"])
	for nd in p.npcs:
		var n: Npc = nd
		if not n.alive:
			continue
		n.age += 1.0 / 12.0
		n.fear *= 0.99
		if n.role not in ["mother", "father", "sibling", "partner", "child"] and g.months - n.last_met > 18:
			n.aff *= 0.99
		if n.age > 30.0:
			var h: float = Data.hazard(n.age, b, 0.002) * 0.65
			if randf() < 1.0 - exp(-h / 12.0):
				n.alive = false
				if n.role in ["mother", "father", "sibling", "partner", "child", "friend"]:
					g.say("Умер(ла): %s." % n.label(), "bad")
					p.note("Умер(ла) %s." % n.role_ru())
					p.stress += 25.0 if n.aff > 40.0 else 8.0
					if n.role in ["mother", "father"] and p.age_years() >= 18:
						var inh: float = n.income * 0.4
						p.money += inh
						g.say("Вы получили наследство: %s." % U.money(inh), "money")
					if n.id == p.partner_id:
						p.partner_id = -1
				elif randf() < 0.3:
					g.say("Умер(ла): %s." % n.label())
	# если оба родителя умерли, ребёнок остаётся без поддержки
	if p.age_years() < 16 and g.npcs_by_role("mother").is_empty() and g.npcs_by_role("father").is_empty() and not p.flags.get("orphan", false):
		p.flags["orphan"] = true
		p.family_q = minf(p.family_q, 0.1)
		g.say("Вы остались без родителей. Вас воспитывают родственники и государство.", "bad")
		p.note("Остался(лась) сиротой.")
