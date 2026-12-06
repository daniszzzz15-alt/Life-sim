class_name Admin
extends RefCounted
## Админ-меню («читы»). Включается переключателем в меню (☰ Меню → «Админ-режим»); тогда в правой панели появляется вкладка «Админ».
## Каждое действие меняет игру напрямую и возвращает строку-отчёт. Первое же использование ставит на жизнь метку flags["admin"]
## (она попадает в итоги жизни и сохраняется), так что честную и «админскую» жизнь можно различить.

const SKILLS := ["tech", "creative", "physical", "business", "social", "study", "crime", "medical"]


static func sections(g: Sim) -> Array:
	var pres: bool = Polity.is_pres(g)
	var god: bool = bool(g.p.flags.get("god", false))
	var s: Array = []
	s.append({"t": "Власть", "items": [
		["president", "Стать президентом" if not pres else "Вы уже президент"],
		["adult30", "Повзрослеть до 30 лет (нужно для выборов)"],
		["resign", "Сложить полномочия"],
		["support", "Максимальная поддержка (народ, армия, элиты, законность)"],
		["econ_fix", "Починить экономику: нулевая инфляция и малый госдолг"],
		["dictator", "Диктатура: без выборов и сроков"],
		["nukes", "+100 ядерных боеголовок"]]})
	s.append({"t": "Деньги", "items": [
		["m1k", "+ $1 тыс"], ["m1m", "+ $1 млн"], ["m1b", "+ $1 млрд"], ["m1t", "+ $1 трлн"], ["mx10", "Деньги × 10"], ["debt0", "Списать все долги"]]})
	s.append({"t": "Репутация и слава", "items": [
		["rep_good", "Уважение, доверие и слава на максимум"], ["rep_fame", "Слава +30"], ["rep_fear", "Страх на максимум"],
		["rep_clean", "Стереть позор и страх"], ["rep_zero", "Сбросить репутацию (слава 0, позор 0)"], ["friends", "Все знакомые вас обожают"]]})
	s.append({"t": "Тело и разум", "items": [
		["heal", "Здоровье, психика, счастье на 100; убрать болезни"], ["stats", "Ум, внешность, форма на 100"], ["skills", "Все навыки на 100"],
		["edu", "Образование: аспирантура"], ["ap", "+10 очков действий"],
		["god", "Бессмертие: ВКЛ — вы не умираете" if god else "Бессмертие: выкл"]]})
	s.append({"t": "Закон", "items": [
		["clean_law", "Очистить судимость, розыск, дело; выйти из тюрьмы"], ["gang", "Вступить в банду" if not g.p.gang else "Выйти из банды"]]})
	s.append({"t": "Мир", "items": [
		["pandemic", "Начать пандемию"], ["ww", "Начать мировую войну"], ["peace", "Мир во всём мире (прекратить все войны)"], ["tension0", "Снять напряжение в мире"]]})
	return s


static func mark(g: Sim) -> void:
	if not bool(g.p.flags.get("admin", false)):
		g.p.flags["admin"] = true
		g.p.note("Воспользовался(ась) админ-меню.")


static func run(g: Sim, id: String, arg: String = "") -> String:
	var p: Person = g.p
	mark(g)
	var msg := ""
	match id:
		"president":
			msg = _president(g)
		"adult30":
			if p.age_years() >= 30:
				msg = "Вам уже %d." % p.age_years()
			else:
				var gained: float = float(30 * 12 - p.age_m) / 12.0
				p.age_m = 30 * 12
				p.birth_year = g.w.year - 30
				for nd in p.npcs:                  # близкие тоже взрослеют, иначе родители окажутся моложе вас
					var n: Npc = nd
					if n.alive:
						n.age += gained
						if n.age > (25.0 if n.role == "pet" else 95.0):
							n.alive = false
				p.stage = "none"
				p.stage_left = 0
				p.in_school = false
				p.edu = maxi(p.edu, 2)
				p.ap = maxi(p.ap, 4)
				msg = "Вам теперь 30 лет."
		"resign":
			if Polity.is_pres(g):
				Polity.leave_office(g, "админ-меню")
				msg = "Вы сложили полномочия."
			else:
				msg = "Вы не президент."
		"support":
			if not Polity.is_pres(g):
				return "Сначала станьте президентом."
			for k in ["approval", "army", "elite", "legit"]:
				g.pol[k] = 100.0
			g.pol["unrest"] = 0.0
			msg = "Поддержка народа, армии и элит — 100, недовольства нет."
		"econ_fix":
			if not Polity.is_pres(g):
				return "Сначала станьте президентом."
			g.pol["infl"] = 0.0
			g.pol["debt"] = minf(float(g.pol["debt"]), 0.3)
			g.pol["growth"] = maxf(float(g.pol.get("growth", 0.0)), 2.0)
			msg = "Инфляции нет, госдолг мал, экономика растёт."
		"dictator":
			if not Polity.is_pres(g):
				return "Сначала станьте президентом."
			g.pol["dictator"] = true
			g.pol["term_limit"] = 0
			g.pol["next_election"] = 99999
			msg = "Вы правите без выборов и ограничения сроков."
		"nukes":
			if not Polity.is_pres(g):
				return "Сначала станьте президентом."
			g.pol["nukes"] = int(g.pol["nukes"]) + 100
			msg = "Боеголовок в арсенале: %d." % int(g.pol["nukes"])
		"m1k":
			p.money += 1e3
			msg = "+$1 тыс."
		"m1m":
			p.money += 1e6
			msg = "+$1 млн."
		"m1b":
			p.money += 1e9
			msg = "+$1 млрд."
		"m1t":
			p.money += 1e12
			msg = "+$1 трлн."
		"mx10":
			p.money = maxf(p.money, 100.0) * 10.0
			msg = "Теперь у вас %s." % U.money(p.money)
		"debt0":
			p.debt = 0.0
			p.flags.erase("debt_rate")
			p.flags.erase("loans")
			msg = "Все долги списаны."
		"rep_good":
			for k in ["respect", "trust", "fame"]:
				p.rep[k] = 100.0
			msg = "Уважение, доверие и слава — 100."
		"rep_fame":
			p.rep["fame"] = minf(100.0, float(p.rep["fame"]) + 30.0)
			msg = "Слава: %d." % int(p.rep["fame"])
		"rep_fear":
			p.rep["fear"] = 100.0
			msg = "Вас боятся все."
		"rep_clean":
			p.rep["infamy"] = 0.0
			p.rep["fear"] = 0.0
			msg = "Позор и страх стёрты."
		"rep_zero":
			p.rep["fame"] = 0.0
			p.rep["infamy"] = 0.0
			p.rep["fear"] = 0.0
			p.rep["respect"] = 10.0
			p.rep["trust"] = 50.0
			msg = "Репутация сброшена."
		"friends":
			for n in p.npcs:
				if n.alive:
					n.aff = 100.0
					n.trust = 100.0
					n.respect = maxf(n.respect, 80.0)
					n.fear = 0.0
			msg = "Все знакомые (%d) вас обожают." % p.npcs.size()
		"heal":
			p.health = 100.0
			p.mental = 100.0
			p.happy = 100.0
			p.stress = 0.0
			p.addiction = 0.0
			p.conditions.clear()
			msg = "Вы здоровы, спокойны и счастливы."
		"stats":
			p.smarts = 100.0
			p.looks = 100.0
			p.fit = 100.0
			msg = "Ум, внешность и форма — 100."
		"skills":
			for k in SKILLS:
				p.skills[k] = 100.0
			msg = "Все навыки — 100."
		"edu":
			p.edu = 5
			p.in_school = false
			msg = "Образование: аспирантура."
		"ap":
			p.ap += 10
			msg = "Очков действий: %d." % p.ap
		"god":
			var on: bool = not bool(p.flags.get("god", false))
			p.flags["god"] = on
			msg = "Бессмертие включено." if on else "Бессмертие выключено."
		"clean_law":
			p.record = 0.0
			p.wanted = 0.0
			p.jail_months = 0
			p.case = {}
			p.flags.erase("case_at_large")
			msg = "Судимость, розыск и дело стёрты, вы на свободе."
		"gang":
			p.gang = not p.gang
			msg = "Вы в банде." if p.gang else "Вы вышли из банды."
		"pandemic":
			g.w._new_pandemic(p.iso)
			msg = "Новая пандемия началась."
		"ww":
			if g.w.ww_months > 0:
				msg = "Мировая война уже идёт."
			else:
				g.w.start_world_war()
				msg = "Началась мировая война."
		"peace":
			for iso in g.w.wars.keys():
				g.w.wars[iso] = 0.0
			g.w.ww_months = 0
			if Polity.is_pres(g):
				g.pol["wars"] = {}
			msg = "Все войны прекращены."
		"tension0":
			g.w.tension = 0.0
			msg = "Напряжение в мире снято."
		"move":
			msg = move_to(g, arg)
		"rename":
			var nm: String = U.clean_text(arg, 40)
			if nm == "":
				return "Имя пустое."
			p.name = nm
			msg = "Теперь вас зовут %s." % nm
		_:
			return "Неизвестная команда."
	g.say("[админ] " + msg, "info")
	return msg


static func _president(g: Sim) -> String:
	if Polity.is_pres(g):
		return "Вы уже глава страны."
	var p: Person = g.p
	if p.age_years() < 18:
		return "Слишком молоды: сначала «Повзрослеть до 30 лет»."
	p.jail_months = 0
	p.wanted = 0.0
	p.office = 5
	p.note("Стал(а) главой страны (админ-меню).")
	Polity.take_office(g, "админ-меню")
	return "Вы президент страны %s." % g.cn()


static func move_to(g: Sim, iso: String) -> String:
	## мгновенный переезд без стоимости, визы и очков действий
	var p: Person = g.p
	if not Data.by_iso.has(iso):
		return "Нет такой страны."
	if iso == p.iso:
		return "Вы уже здесь."
	if Polity.is_pres(g):
		Polity.leave_office(g, "переезд")
	var old: String = p.iso
	p.iso = iso
	g.c = Data.by_iso[iso]
	p.lang = maxf(p.lang, 0.5)
	p.job = {}
	p.stats["countries"] = int(p.stats["countries"]) + 1
	p.flags.erase("case_at_large")
	p.wanted = 0.0
	if p.flags.has("e0"):
		var e0: float = float(g.c["le"])
		p.flags["b"] = Data.calib_b(clampf(e0 * 0.5 + float(p.flags["e0"]) * 0.5, 40.0, 90.0))
	p.note("Переехал(а) (админ-меню): %s → %s." % [g.w.cn(old), g.w.cn(iso)])
	return "Вы переехали: %s → %s." % [g.w.cn(old), g.w.cn(iso)]
