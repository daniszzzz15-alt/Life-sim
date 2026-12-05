class_name Events
extends RefCounted
## Случайные события жизни и влияние мира на игрока: война, катастрофы, преступность, коррупция, долги.


static func month(g: Sim) -> void:
	var p := g.p
	var ay: int = p.age_years()
	_milestones(g, ay)
	if p.jail_months > 0:
		return
	_war(g, ay)
	if g.over:
		return
	_disaster(g, ay)
	if g.over:
		return
	_life(g, ay)
	_reactions(g)


static func _milestones(g: Sim, ay: int) -> void:
	var p := g.p
	if p.age_m == 36:
		g.say("Вам три года: вы начинаете осознанно действовать. Теперь вам доступны действия.", "good")
	elif p.age_m == 168:
		g.say("Вам 14: подростковый возраст. Появляются отношения, соцсети, первые подработки.", "info")
	elif p.age_m == 216:
		g.say("Вам 18: вы совершеннолетний. Закон теперь смотрит на вас как на взрослого.", "info")
	elif p.age_m == 780:
		g.say("Вам 65 — возраст, когда многие уходят на пенсию.", "info")


static func _war(g: Sim, ay: int) -> void:
	var p := g.p
	var war: float = g.war_here()
	if p.stage == "army" and war > 0.25:
		if randf() < 0.05 * war:
			Health.injure(g, U.pick(["gunshot", "burn", "fracture", "concussion"]), 25.0 + 40.0 * randf(), "Вы получили ранение на службе.")
		if randf() < 0.006 * war:
			g.die("погиб на войне")
			return
	if war <= 0.0:
		return
	if randf() < 0.012 * war * (1.3 - float(g.c["order"])):
		Health.injure(g, U.pick(["burn", "fracture", "gunshot", "concussion"]), 20.0 + 45.0 * randf(), "Ваш район попал под обстрел.")
		p.note("Пострадал(а) от обстрела.")
	if g.w.nuke_m > 0 and randf() < (0.012 if p.iso in Data.SUPERPOWERS else 0.003):
		g.die("последствия ядерной войны")
		return
	if ay >= 18 and ay <= 45 and not p.female and war >= 0.5 and p.stage != "army" and not p.flags.get("drafted", false) and randf() < 0.02:
		p.flags["drafted"] = true
		var opts: Array = []
		opts.append(["Пойти на службу", func(): Life.start_stage(g, "army", 12 + randi() % 24)])
		opts.append(["Уклониться от призыва (преступление)", func():
			g.say("Вы скрываетесь от призыва.", "crime")
			Justice.commit(g, "уклонение от призыва", 0.4, null, true, 0.0, 0.5, "")])
		opts.append(["Уехать за границу", func():
			p.flags["drafted"] = false
			g.say("Откройте вкладку «Мир» и выберите страну для эмиграции.", "info")])
		g.ask("Повестка", "В стране идёт война. Вас призывают в армию.", opts)
	elif war > 0.35 and randf() < 0.008 * war and ay >= 16:
		var opts2: Array = []
		opts2.append(["Остаться", func(): p.stress += 15.0])
		opts2.append(["Уехать в безопасный регион (потратить деньги)", func():
			p.money = maxf(0.0, p.money - g.unit() * 2.0)
			p.stress += 8.0
			g.say("Вы переехали в безопасный район внутри страны.", "info")])
		g.ask("Война рядом", "Бои приближаются к вашему городу.", opts2)


static func _disaster(g: Sim, ay: int) -> void:
	var p := g.p
	var d: Dictionary = g.w.disaster_now
	if d.is_empty() or String(d["iso"]) != p.iso:
		return
	var sev: float = d["sev"]
	var pa: float = clampf(sev * 0.5 * (1.15 - float(g.c["wealth"])), 0.0, 0.85)
	if randf() > pa:
		return
	g.say("Стихия (%s) затронула вас лично." % String(d["kind"]), "bad")
	p.note("Пострадал(а) от стихии: %s." % String(d["kind"]))
	p.money *= 0.8
	p.stress += 25.0
	if randf() < 0.4:
		Health.injure(g, U.pick(["fracture", "bruise", "burn"]), 15.0 + 40.0 * randf(), "Вы получили травмы при катастрофе.")
	if randf() < sev * 0.015 * (1.3 - float(g.c["order"])):
		g.die("погиб(ла) при стихийном бедствии")


static func _life(g: Sim, ay: int) -> void:
	var p := g.p
	var u: float = g.unit()
	var friends: Array = g.npcs_by_role("friend")
	if ay >= 10 and randf() < 0.008:
		g.ask("Находка", "Вы нашли на улице чужой кошелёк с деньгами.", [
			["Вернуть владельцу", func():
				Social.rep(g, "trust", 3.0)
				Social.rep(g, "respect", 1.5)
				g.say("Владелец поблагодарил. Приятно поступать честно.", "good")],
			["Оставить себе", func():
				p.money += u * 0.8
				p.flags["wallet_kept"] = true
				g.say("Вы оставили деньги себе (%s)." % U.money(u * 0.8), "money")]])
	if ay >= 14 and not friends.is_empty() and randf() < 0.01:
		var f: Npc = friends[randi() % friends.size()]
		g.ask("Просьба друга", "%s просит одолжить %s." % [f.name, U.money(u * 1.2)], [
			["Одолжить", func():
				if p.money >= u * 1.2:
					p.money -= u * 1.2
					f.aff = minf(100.0, f.aff + 10.0)
					f.trust = minf(100.0, f.trust + 6.0)
					g.say("Вы одолжили %s другу." % U.money(u * 1.2), "info")
				else:
					g.say("У вас нет таких денег.", "info")],
			["Отказать", func():
				f.aff -= 8.0
				g.say("Друг расстроился отказом.", "info")]])
	# уличная преступность: вы — жертва
	if ay >= 8 and randf() < (float(g.c["hom"]) / 8.0 + 2.0) / 1000.0 * (1.35 - float(g.c["order"])) * (1.0 - float(p.rep["fear"]) / 150.0) * News.street_factor(g):
		var lost: float = minf(p.money, u * (0.2 + randf()))
		p.money -= lost
		g.say("Вас ограбили на улице (потеряли %s)." % U.money(lost), "bad")
		News.emit(g, "robbery", {"who": "victim", "stage": "committed", "known": false, "loot": lost, "amount": lost, "victims": 1, "sev": 0.4, "victim": {"female": p.female, "age": ay, "role": ""}})
		p.stress += 18.0
		if randf() < 0.3:
			Health.injure(g, U.pick(["bruise", "fracture", "stab"]), 15.0 + 30.0 * randf(), "При ограблении вам нанесли травму.")
		p.note("Стал(а) жертвой ограбления.")
	# коррупция полиции
	if ay >= 18 and randf() < (1.0 - float(g.c["integrity"])) * 0.012:
		var bribe: float = u * 0.4
		g.ask("Вымогательство", "Полицейский останавливает вас и намекает на «штраф» без квитанции (%s)." % U.money(bribe), [
			["Заплатить", func():
				p.money = maxf(0.0, p.money - bribe)
				g.say("Вы откупились.", "info")],
			["Отказаться и требовать закон", func():
				if randf() < 0.4 * float(g.c["integrity"]) + 0.2:
					g.say("Полицейский отступил.", "good")
				else:
					g.say("Вас задержали «для выяснения личности» на сутки.", "bad")
					p.stress += 15.0
					p.rep["trust"] = maxf(0.0, float(p.rep["trust"]) - 2.0)]])
	# мошенники
	if ay >= 16 and randf() < 0.004 and p.money > u:
		var lost2: float = p.money * (0.1 + 0.3 * randf())
		p.money -= lost2
		g.say("Мошенники выманили у вас %s." % U.money(lost2), "bad")
	# предложение о работе
	if not p.job.is_empty() and p.perf > 65.0 and randf() < 0.012:
		var newsal: float = float(p.job["sal"]) * (1.25 + 0.2 * randf())
		g.ask("Предложение о работе", "Вам предлагают перейти в другую компанию за %s в месяц." % U.money(newsal), [
			["Перейти", func():
				if p.job.is_empty():
					return
				p.job["sal"] = newsal
				p.job["months"] = 0
				g.say("Вы сменили работу, зарплата выросла.", "good")],
			["Остаться", func(): g.say("Вы остались на прежнем месте.", "info")]])
	# разведка талантов
	if ay >= 12 and ay <= 20 and p.g_ath > 80.0 and float(p.skills["physical"]) > 40.0 and p.job.is_empty() and randf() < 0.01:
		g.say("Вас заметил тренер: у вас задатки профессионального спортсмена (откройте вкладку «Работа»).", "good")
	# долги
	if p.debt > u * 25.0 and randf() < 0.12:
		g.ask("Долги", "Кредиторы требуют вернуть %s." % U.money(p.debt), [
			["Договориться о рассрочке", func():
				p.stress += 5.0
				p.debt *= 0.98
				g.say("Вам дали отсрочку.", "info")],
			["Игнорировать", func():
				p.stress += 20.0
				p.mental = maxf(0.0, p.mental - 5.0)
				if float(g.c["order"]) < 0.5 and randf() < 0.3:
					Health.injure(g, "bruise", 15.0, "Коллекторы «объяснили» вам ситуацию.")
				g.say("Давление кредиторов растёт.", "bad")]])
	# кризис среднего возраста / одиночество
	if ay >= 40 and ay <= 55 and randf() < 0.004:
		p.mental = maxf(0.0, p.mental - 6.0)
		g.say("Кризис среднего возраста: вы пересматриваете свою жизнь.", "info")
	# теракт / массовое происшествие
	if ay >= 8 and randf() < 0.00012 * (1.0 + 3.0 * g.war_here()):
		Health.injure(g, U.pick(["burn", "fracture", "concussion"]), 30.0 + 40.0 * randf(), "Вы оказались рядом с взрывом/нападением в людном месте.")
		p.note("Выжил(а) в теракте.")
	# возраст и пенсия
	if ay == 65 and p.age_m % 12 == 0 and not p.job.is_empty():
		g.say("Вам 65. Можно уходить на пенсию (вкладка «Работа»).", "info")


static func _reactions(g: Sim) -> void:
	var p := g.p
	if randf() > 0.05:
		return
	if float(p.rep["infamy"]) > 40.0:
		g.say(U.pick(["Соседи шепчутся о вашем прошлом.", "Вас узнали на улице и отвернулись.", "Приятель сказал: «Ты стал опасным человеком»."]), "world")
	elif float(p.rep["fear"]) > 50.0:
		g.say(U.pick(["Прохожие переходят на другую сторону улицы.", "Знакомые стараются вас не злить."]), "world")
	elif float(p.rep["fame"]) > 55.0:
		g.say(U.pick(["Вас узнали в магазине и попросили селфи.", "Журналисты хотят взять у вас интервью."]), "world")
	elif float(p.rep["respect"]) > 60.0:
		g.say("К вам всё чаще обращаются за советом.", "world")
