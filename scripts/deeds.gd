class_name Deeds
extends RefCounted
## «Поступки»: действия из текстового поля с настоящими последствиями (кредит, ипотека, страховка, права, врач, терапия,
## налоги, суд, явка с повинной, усыновление…). Каталог фраз (tools/lexicon_v3.txt) помечает их id=…, нейросеть узнаёт фразу,
## а здесь решается, что из этого получилось в мире именно этой страны: цены — от «единицы масштаба» g.unit(),
## шансы — от порядка, честности судов, доступности медицины.

const IDS := ["loan", "mortgage", "repay", "insure", "license", "doctor", "therapy", "rehab", "cosmetic", "taxes", "evade", "sue",
	"confess", "laylow", "escape", "strike", "child", "reconcile", "move", "deposit", "askmoney", "interview", "will", "renovate", "hotline"]

## сумма, названная игроком в тексте («взять кредит 500 тысяч»); выставляется перед вызовом (0 — не названа)
static var amount := 0.0
static var label := ""


static func is_deed(id: String) -> bool:
	return id in IDS


static func insured(g: Sim) -> bool:
	return int(g.p.flags.get("insured", 0)) > 0


## точная цена действия: ядро берёт её вместо общей формулы по вектору
static func price(g: Sim, id: String) -> float:
	var u: float = g.unit()
	var hacc: float = float(g.c["health_acc"])
	var ins: float = 0.3 if insured(g) else 1.0
	match id:
		"insure":
			return u * 0.35
		"license":
			return u * 0.7
		"therapy":
			return u * 0.25 * (0.5 + 0.7 * hacc) * ins
		"rehab":
			return u * 3.0 * (0.4 + 0.8 * hacc) * (0.5 if insured(g) else 1.0)
		"cosmetic":
			return u * 4.0
		"sue":
			return u * 1.0
		"move":
			return u * 1.5
		"laylow":
			return u * 0.3
		"renovate":
			return u * 2.5
		"will":
			return u * 0.2
		"child":
			if _adopt_word():
				return u * 6.0
			return u * (0.6 + 1.2 * (1.0 - hacc) * 0.0) * ins
	return 0.0


static func _adopt_word() -> bool:
	var t: String = TinyNet.norm(label)
	return t.contains("усынов") or t.contains("удочер") or t.contains("приемн") or t.contains("детдом") or t.contains("опек")


static func _refund(g: Sim, out: Dictionary, ap: int = 1) -> void:
	## действие оказалось невозможным: возвращаем деньги и очки
	g.p.money += float(out.get("cost", 0.0))
	g.p.ap += ap
	out["ok"] = false
	out["cost"] = 0.0


static func _target(g: Sim, npc: Npc, roles: Array) -> Npc:
	if npc != null and npc.alive:
		return npc
	var cands: Array = []
	for nd in g.p.npcs:
		var n: Npc = nd
		if n.alive and n.role in roles:
			cands.append(n)
	if cands.is_empty():
		return null
	return cands[randi() % cands.size()]


static func run(g: Sim, id: String, v: PackedFloat32Array, npc: Npc, out: Dictionary) -> bool:
	var p := g.p
	var u: float = g.unit()
	var ay: int = p.age_years()
	var amt: float = amount
	match id:
		# ------------------------------------------------------------ деньги
		"loan":
			if ay < 18:
				g.say("Банк не выдаёт кредиты несовершеннолетним.", "info")
				_refund(g, out)
				return true
			var income: float = float(p.job.get("sal", 0.0))
			for b in p.businesses:
				income += float(b.get("profit", 0.0)) * 0.5
			var limit: float = income * 18.0
			var micro := false
			if limit < u * 1.0:
				limit = u * 1.5
				micro = true
			if p.record > 0.4:
				limit *= 0.3
			if p.debt > limit * 0.8 or p.debt > u * 40.0:
				g.say("Банк отказал: у вас уже слишком много долгов (%s)." % U.money(p.debt), "bad")
				p.stress += 3.0
				_refund(g, out)
				return true
			limit -= p.debt
			var take: float = limit * 0.6
			if amt > 0.0:
				take = minf(amt, limit)
				if amt > limit:
					g.say("Банк готов одобрить не больше %s." % U.money(limit), "info")
			var rate: float = 0.03 if micro else 0.008
			p.money += take
			p.debt += take * (1.03 if not micro else 1.1)
			p.flags["debt_rate"] = maxf(float(p.flags.get("debt_rate", 0.007)), rate)
			p.flags["loans"] = int(p.flags.get("loans", 0)) + 1
			out["gain"] = 0.0
			if micro:
				g.say("Вы взяли микрозайм %s под грабительский процент (%.0f%% в месяц). Вернуть придётся больше." % [U.money(take), rate * 100.0], "money")
			else:
				g.say("Банк одобрил кредит: %s (ставка %.1f%% в месяц). Долг %s." % [U.money(take), rate * 100.0, U.money(p.debt)], "money")
			return true
		"mortgage":
			var price_h: float = u * 36.0
			var down: float = price_h * 0.2
			if ay < 21:
				g.say("Ипотеку выдают с 21 года.", "info")
				_refund(g, out)
				return true
			if p.job.is_empty() and float(p.businesses.size()) == 0.0:
				g.say("Банк отказал: нет подтверждённого дохода.", "bad")
				_refund(g, out)
				return true
			if p.money < down:
				g.say("Первоначальный взнос на жильё: %s (20%%), у вас %s." % [U.money(down), U.money(p.money)], "info")
				_refund(g, out)
				return true
			var inc: float = float(p.job.get("sal", 0.0)) * 12.0
			if (price_h - down + p.debt) > inc * 8.0 or p.record > 0.4:
				g.say("Банк отказал: для такой ипотеки доход слишком мал.", "bad")
				_refund(g, out)
				return true
			p.money -= down
			p.debt += price_h - down
			p.invested += price_h
			p.flags["debt_rate"] = maxf(float(p.flags.get("debt_rate", 0.007)), 0.005)
			p.flags["home"] = "own"
			g.say("Вы купили жильё в ипотеку за %s. Взнос %s, долг банку %s." % [U.money(price_h), U.money(down), U.money(p.debt)], "money")
			p.note("Купил(а) жильё в ипотеку.")
			return true
		"repay":
			if p.debt < 1.0:
				g.say("Долгов у вас нет.", "info")
				_refund(g, out)
				return true
			var pay: float = minf(p.debt, p.money * 0.95)
			if amt > 0.0:
				pay = minf(pay, amt)
			if pay < 1.0:
				g.say("Погасить нечем: на счёте почти пусто.", "info")
				_refund(g, out)
				return true
			p.money -= pay
			p.debt -= pay
			p.stress = maxf(0.0, p.stress - 6.0)
			if p.debt < 1.0:
				p.debt = 0.0
				p.flags["debt_rate"] = 0.007
				g.say("Вы погасили долг полностью. Кредитная история чиста.", "good")
			else:
				g.say("Вы погасили часть долга: %s. Осталось %s." % [U.money(pay), U.money(p.debt)], "money")
			return true
		"deposit":
			if p.money < u * 1.0:
				g.say("Откладывать пока нечего.", "info")
				_refund(g, out)
				return true
			var put: float = p.money * 0.3
			if amt > 0.0:
				put = minf(amt, p.money * 0.95)
			p.money -= put
			p.invested += put
			p.add_skill("business", 0.4)
			g.say("Вы отложили %s: деньги работают на вас." % U.money(put), "money")
			return true
		"insure":
			p.flags["insured"] = mini(36, int(p.flags.get("insured", 0)) + 12)
			g.say("Вы оформили страховку на %d мес.: лечение теперь обходится втрое дешевле." % int(p.flags["insured"]), "good")
			return true
		"taxes":
			var ev: float = float(p.flags.get("tax_evaded", 0.0))
			if ev > 0.0:
				var back: float = minf(p.money, ev * 0.45)
				p.money -= back
				p.flags["tax_evaded"] = 0.0
				p.rep["trust"] = minf(100.0, float(p.rep["trust"]) + 2.0)
				g.say("Вы подали уточнённую декларацию и доплатили %s с пени. Налоговая претензий не имеет." % U.money(back), "good")
			else:
				p.rep["trust"] = minf(100.0, float(p.rep["trust"]) + 0.5)
				g.say("Налоги у вас удерживаются сразу. Декларация в порядке.", "info")
			return true
		"evade":
			if p.job.is_empty() and p.businesses.is_empty() and p.invested < u * 3.0:
				g.say("Скрывать нечего: у вас нет доходов.", "info")
				_refund(g, out)
				return true
			var hid: float = u * (0.5 + 2.5 * randf()) * (1.0 + float(p.businesses.size()))
			p.money += hid
			p.flags["tax_evaded"] = float(p.flags.get("tax_evaded", 0.0)) + hid
			out["gain"] = hid
			p.add_skill("crime", 0.8)
			g.say("Вы вывели из-под налога %s. Налоговая может заинтересоваться позже." % U.money(hid), "crime")
			return true
		"sue":
			var integ: float = float(g.c["integrity"])
			var win: float = clampf(0.18 + 0.5 * integ + p.smarts / 400.0, 0.1, 0.8)
			var tg: Npc = _target(g, npc, ["boss", "neighbor", "coworker", "enemy"])
			if randf() < win:
				var dmg: float = u * (3.0 + 6.0 * randf())
				p.money += dmg
				out["gain"] = dmg
				g.say("Суд встал на вашу сторону: присуждено %s." % U.money(dmg), "money")
				p.rep["respect"] = minf(100.0, float(p.rep["respect"]) + 1.0)
				if tg != null:
					tg.aff = maxf(-100.0, tg.aff - 25.0)
			else:
				g.say("Суд отклонил иск. Расходы на юриста не вернуть.", "bad")
				p.stress += 8.0
				if tg != null:
					tg.aff = maxf(-100.0, tg.aff - 10.0)
			return true
		"license":
			if ay < 17:
				g.say("Права выдают с 17 лет (учиться вождению можно раньше, а сдать экзамен — позже).", "info")
				_refund(g, out)
				return true
			if bool(p.flags.get("license", false)):
				g.say("Водительское удостоверение у вас уже есть.", "info")
				_refund(g, out)
				return true
			var tries: int = int(p.flags.get("license_try", 0))
			var pass_p: float = clampf(0.42 + p.smarts / 250.0 + float(p.skills["tech"]) / 400.0 + 0.06 * float(mini(tries, 4)) - p.stress / 400.0, 0.2, 0.92)
			if randf() < pass_p:
				p.flags["license"] = true
				g.say("Вы сдали экзамен и получили водительские права!", "good")
				p.note("Получил(а) водительские права.")
				p.happy = minf(100.0, p.happy + 4.0)
			else:
				p.flags["license_try"] = tries + 1
				g.say("Экзамен по вождению не сдан. Можно пересдать (каждая попытка стоит денег).", "bad")
				p.stress += 4.0
			return true
		# ------------------------------------------------------------ здоровье
		"doctor":
			var idx := -1
			var worst := -1.0
			for i in p.conditions.size():
				var cd: Dictionary = p.conditions[i]
				if bool(cd.get("managed", false)) and float(cd["sev"]) < 40.0:
					continue
				if float(cd["sev"]) > worst:
					worst = float(cd["sev"])
					idx = i
			if idx >= 0:
				p.ap += 1
				var m: String = Health.treat(g, idx)
				if m.begins_with("Нет очков") or m.begins_with("Не хватает"):
					p.ap -= 1
					out["ok"] = false
					g.say(m, "info")
					return true
				g.say("Врач: " + m, "good")
				return true
			var fee: float = u * 0.12 * (0.5 + 0.7 * float(g.c["health_acc"])) * (0.3 if insured(g) else 1.0)
			if p.money < fee:
				g.say("Приём стоит %s — у вас нет таких денег." % U.money(fee), "info")
				_refund(g, out)
				return true
			p.money -= fee
			out["cost"] = fee
			p.health = minf(100.0, p.health + 1.0)
			p.stress = maxf(0.0, p.stress - 3.0)
			var risk: float = 0.03 + float(ay) / 1500.0
			if randf() < risk and float(g.c["health_acc"]) > 0.3:
				var pick: String = U.pick(["hypertension", "diabetes", "hypertension", "cancer"])
				Health.add_cond(g, pick, 12.0)
				g.say("Обследование выявило болезнь на ранней стадии — лечить её сейчас гораздо проще.", "info")
			else:
				g.say("Врач осмотрел вас: серьёзных жалоб нет (приём %s)." % U.money(fee), "good")
			return true
		"therapy":
			var ci := -1
			for i in p.conditions.size():
				if String(p.conditions[i]["id"]) in ["depression", "anxiety", "ptsd"]:
					ci = i
					break
			if ci >= 0:
				p.ap += 1
				p.money += float(out.get("cost", 0.0))
				out["cost"] = 0.0
				var m2: String = Health.treat(g, ci)
				if m2.begins_with("Нет очков") or m2.begins_with("Не хватает"):
					p.ap -= 1
					out["ok"] = false
					g.say(m2, "info")
					return true
				g.say("Психотерапевт: " + m2, "good")
				return true
			p.mental = minf(100.0, p.mental + 4.0)
			p.stress = maxf(0.0, p.stress - 12.0)
			p.happy = minf(100.0, p.happy + 2.0)
			g.say("Сеанс с психологом: вы разобрались в себе, тревога отступила.", "good")
			return true
		"rehab":
			if p.addiction < 5.0 and float(p.lifestyle["drug"]) + float(p.lifestyle["alc"]) < 10.0:
				g.say("Серьёзной зависимости у вас нет — клиника не нужна.", "info")
				_refund(g, out)
				return true
			var ok_r: float = 0.35 + 0.4 * float(g.c["health_acc"]) + p.g_will / 400.0
			p.addiction = maxf(0.0, p.addiction - (30.0 if randf() < ok_r else 12.0))
			for k in ["alc", "smoke", "drug"]:
				p.lifestyle[k] = maxf(0.0, float(p.lifestyle[k]) * 0.3)
			p.stress += 6.0
			p.health = minf(100.0, p.health + 2.0)
			g.say("Курс реабилитации пройден: зависимость заметно слабее. Главное — не сорваться.", "good")
			p.note("Прошёл(ла) реабилитацию.")
			return true
		"cosmetic":
			if ay < 18:
				g.say("До 18 лет косметические операции не делают.", "info")
				_refund(g, out)
				return true
			var d_l: float = 5.0 + 7.0 * randf()
			if randf() < 0.04:
				d_l = -6.0
				Health.injure(g, "bruise", 20.0, "Осложнение после операции.")
				g.say("Операция прошла неудачно: осложнения.", "bad")
			else:
				g.say("Вы сделали косметическую операцию — внешность улучшилась.", "good")
			p.looks = clampf(p.looks + d_l, 0.0, 100.0)
			p.rep["fame"] = minf(100.0, float(p.rep["fame"]) + 0.3)
			return true
		"hotline":
			# мысли о смерти: игра не превращает это в «действие», а бережно направляет к живой помощи
			p.mental = minf(100.0, p.mental + 2.0)
			p.stress = maxf(0.0, p.stress - 4.0)
			g.say("Похоже, вам сейчас очень тяжело. Эта игра не решение — в жизни стоит поговорить с близким человеком или позвонить на местную линию психологической помощи: там выслушают без осуждения. Вы не одни.", "info")
			_refund(g, out)
			return true
		# ------------------------------------------------------------ закон
		"confess":
			if not p.case.is_empty() or p.jail_months > 0:
				g.say("Вы уже под следствием.", "info")
				_refund(g, out)
				return true
			var crimes: int = int(p.stats["crimes"])
			if crimes <= 0 and p.wanted < 0.02:
				g.say("Вам не в чем признаваться — перед законом вы чисты.", "info")
				_refund(g, out)
				return true
			var sev_c: float = clampf(0.2 + 0.08 * float(crimes), 0.2, 0.8) * 0.7
			p.wanted = 0.0
			Justice._arrest(g, "прошлые преступления (явка с повинной)", sev_c, null, 0.3)
			if not p.case.is_empty():
				p.case["ev"] = 0.95
				p.case["confessed"] = true
				p.case["sev"] = float(p.case["sev"]) * 0.7
			p.rep["trust"] = minf(100.0, float(p.rep["trust"]) + 2.0)
			g.say("Вы пришли с повинной. Суд учтёт раскаяние.", "good")
			return true
		"laylow":
			if p.wanted < 0.02 and int(News.state(g).get("manhunt_m", 0)) <= 0:
				g.say("Вас никто не ищет — прятаться незачем.", "info")
				_refund(g, out)
				return true
			p.wanted *= 0.5
			var st: Dictionary = News.state(g)
			st["manhunt_m"] = maxi(0, int(st["manhunt_m"]) - 3)
			p.stress += 5.0
			g.say("Вы уехали и залегли на дно. Розыск ослабевает, но вы в напряжении.", "crime")
			return true
		"escape":
			if p.jail_months <= 0:
				g.say("Вы на свободе — бежать неоткуда.", "info")
				_refund(g, out)
				return true
			var ps: float = 0.05 + float(p.skills["crime"]) / 400.0 + (1.0 - float(g.c["order"])) * 0.25 + float(p.skills["physical"]) / 600.0
			if randf() < ps:
				p.jail_months = 0
				p.wanted = 1.0
				p.rep["infamy"] = minf(100.0, float(p.rep["infamy"]) + 12.0)
				p.stats["crimes"] = int(p.stats["crimes"]) + 1
				g.say("Побег удался! Теперь вас ищет вся страна.", "crime")
				p.note("Бежал(а) из тюрьмы.")
				News.crime(g, "побег из тюрьмы", "committed", 0.9, null, {})
			else:
				p.jail_months += 24
				p.stress += 20.0
				Health.injure(g, "bruise", 15.0, "Охрана пресекла побег.")
				g.say("Побег сорвался. Срок увеличен на 2 года.", "crime")
			return true
		"will":
			p.flags["will"] = true
			p.rep["trust"] = minf(100.0, float(p.rep["trust"]) + 0.5)
			g.say("Вы составили завещание: имущество достанется близким без споров.", "good")
			return true
		# ------------------------------------------------------------ работа и дом
		"interview":
			if p.jail_months > 0:
				return false
			if ay < 14:
				g.say("Для постоянной работы вы пока слишком малы.", "info")
				_refund(g, out)
				return true
			var best := ""
			var best_s := -1.0
			var rows: Array = Econ.job_rows(g)
			for r in rows:
				if not bool(r["ok"]):
					continue
				var sc: float = float(r["sal"]) * float(r["chance"]) * (0.6 + 0.8 * randf())
				if not p.job.is_empty() and float(r["sal"]) <= float(p.job.get("sal", 0.0)) * 1.1:
					continue
				if sc > best_s:
					best_s = sc
					best = String(r["id"])
			if best == "":
				g.say("Подходящих вакансий сейчас нет.", "info")
				_refund(g, out)
				return true
			p.ap += 1
			var jm: String = Econ.apply_job(g, best)
			if jm.begins_with("Нет очков"):
				p.ap -= 1
				out["ok"] = false
			g.say("Собеседование: " + jm, "good" if jm.begins_with("Вас приняли") else "info")
			return true
		"strike":
			if p.job.is_empty():
				g.say("Бастовать негде — вы не работаете.", "info")
				_refund(g, out)
				return true
			p.perf = maxf(0.0, p.perf - 8.0)
			p.stress += 3.0
			var r2: float = randf()
			if r2 < 0.25 + 0.2 * float(g.c["order"]) * 0.0:
				p.job["sal"] = float(p.job["sal"]) * 1.1
				g.say("Забастовка сработала: коллективу подняли зарплату.", "good")
				p.rep["respect"] = minf(100.0, float(p.rep["respect"]) + 1.0)
			elif r2 > 0.88:
				g.say("Вас уволили за участие в забастовке.", "bad")
				p.note("Уволен(а) после забастовки.")
				p.job = {}
			else:
				g.say("Работодатель ушёл от разговора. Напряжение в коллективе растёт.", "info")
			return true
		"move":
			p.happy = minf(100.0, p.happy + 3.0)
			p.stress += 6.0
			p.wanted *= 0.7
			for nd in p.npcs:
				var n: Npc = nd
				if n.alive and n.role in ["neighbor", "classmate"]:
					n.aff *= 0.8
			g.say("Вы переехали на новое место. Новые соседи, новые улицы.", "good")
			p.note("Переехал(а) в другое жильё.")
			return true
		"renovate":
			p.invested += price(g, "renovate") * 0.6
			p.happy = minf(100.0, p.happy + 3.0)
			p.fun_m += 3.0
			g.say("Ремонт сделан: дома стало уютнее, а жильё подорожало.", "good")
			return true
		# ------------------------------------------------------------ близкие
		"child":
			var adopt: bool = _adopt_word()
			if ay < 18:
				g.say("Заводить детей пока рано.", "info")
				_refund(g, out)
				return true
			if p.kids >= 6:
				g.say("Семья у вас и так большая.", "info")
				_refund(g, out)
				return true
			if adopt:
				if ay < 25 or p.job.is_empty():
					g.say("Опека отказала: нужны возраст от 25 лет и стабильный доход.", "bad")
					_refund(g, out)
					return true
				var kid_a: Npc = g.make_npc("child", float(1 + randi() % 9), randf() < 0.5)
				kid_a.aff = 60.0
				kid_a.income = 0.0
				p.kids += 1
				g.say("Вы усыновили ребёнка: %s." % kid_a.name, "good")
				p.note("Усыновил(а) ребёнка: %s." % kid_a.name)
				News.emit(g, "birth", {"success": 0.8})
				p.happy = minf(100.0, p.happy + 8.0)
				return true
			var pn: Npc = p.npc_by_id(p.partner_id)
			if pn == null or not pn.alive:
				g.say("Для этого нужен партнёр. Сначала найдите близкого человека.", "info")
				_refund(g, out)
				return true
			var ma: float = pn.age if pn.female else float(ay)
			if ma < 18.0 or ma > 43.0:
				g.say("Завести общего ребёнка вам не удалось.", "info")
				return true
			if randf() < 0.3 * float(g.c["tfr"]) / 2.2 + 0.1:
				var kid: Npc = g.make_npc("child", 0.0, randf() < 0.488)
				kid.aff = 80.0
				kid.income = 0.0
				p.kids += 1
				g.say("У вас родился ребёнок: %s!" % kid.name, "good")
				p.note("Родился ребёнок: %s." % kid.name)
				News.emit(g, "birth", {"success": 0.8})
				p.happy = minf(100.0, p.happy + 8.0)
				p.stress += 8.0
			else:
				g.say("Пока не получилось. Бывает — стоит попробовать позже.", "info")
			return true
		"reconcile":
			var tg2: Npc = _target(g, npc, ["enemy", "friend", "partner", "mother", "father", "sibling", "coworker", "neighbor"])
			if tg2 == null:
				g.say("Мириться не с кем.", "info")
				_refund(g, out)
				return true
			var best_n: Npc = tg2
			if npc == null:
				var low := 1000.0
				for nd2 in p.npcs:
					var n2: Npc = nd2
					if n2.alive and n2.role != "pet" and n2.aff < low and n2.aff < 15.0:
						low = n2.aff
						best_n = n2
			Social.warm(g, "s_apologize", v, best_n)
			return true
		"askmoney":
			var tg3: Npc = _target(g, npc, ["mother", "father", "friend", "sibling", "partner", "grandparent"])
			if tg3 == null:
				g.say("Одолжить деньги не у кого.", "info")
				_refund(g, out)
				return true
			Social.ask_money(g, tg3, out)
			return true
	return false


# ------------------------------------------------------------------ каждый месяц
static func month(g: Sim) -> void:
	var p := g.p
	var u: float = g.unit()
	var ay: int = p.age_years()
	var ins: int = int(p.flags.get("insured", 0))
	if ins > 0:
		p.flags["insured"] = ins - 1
		if ins == 1:
			g.say("Страховка закончилась. Продлить можно фразой «оформить страховку».", "info")
	if p.debt < 1.0 and p.flags.has("debt_rate") and float(p.flags["debt_rate"]) > 0.0071:
		p.flags["debt_rate"] = 0.007
	# налоговая проверка раз в год
	var evaded: float = float(p.flags.get("tax_evaded", 0.0))
	if evaded > 0.0 and g.months % 12 == 5:
		var audit: float = (0.08 + 0.45 * float(g.c["order"])) * (0.4 + 0.8 * float(g.c["integrity"]))
		if randf() < audit:
			var fine: float = minf(p.money + p.invested * 0.2, evaded * (0.8 + randf()))
			p.money = maxf(0.0, p.money - fine)
			p.flags["tax_evaded"] = 0.0
			g.say("Налоговая нашла скрытые доходы: штраф и пени %s." % U.money(fine), "crime")
			Justice.commit(g, "мошенничество", 0.35, null, true, 0.0, 0.3, "уклонение от налогов")
		else:
			p.flags["tax_evaded"] = evaded * 0.85
	# машина: без прав — штрафы, с правами — иногда авария
	if bool(p.flags.get("car", false)) and p.jail_months <= 0 and ay >= 14:
		var licensed: bool = bool(p.flags.get("license", false))
		if not licensed and randf() < 0.02:
			var fn: float = minf(p.money, u * 0.5)
			p.money -= fn
			g.say("Вас остановили за рулём без прав: штраф %s." % U.money(fn), "bad")
			Justice.commit(g, "вандализм/нарушение порядка", 0.15, null, true, 0.0, 0.4, "вождение без прав")
		var acc: float = 0.003 * (1.4 if ay < 25 else 1.0) * (1.0 if licensed else 1.8) * (1.0 + 0.8 * float(p.lifestyle["alc"] > 30.0))
		if randf() < acc:
			var sev: float = 15.0 + 45.0 * randf() * randf()
			Health.injure(g, "fracture" if sev > 40.0 else "bruise", sev, "Вы попали в дорожную аварию.")
			var rep_cost: float = minf(p.money, u * (0.4 + 1.2 * randf()) * (0.3 if insured(g) else 1.0))
			p.money -= rep_cost
			g.say("Ремонт и расходы после аварии: %s." % U.money(rep_cost), "bad")
			News.emit(g, "accident", {"who": "self", "sev": clampf(sev / 60.0, 0.1, 1.0), "scope": "local"})
