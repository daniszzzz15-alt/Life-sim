class_name Econ
extends RefCounted
## Работа, бизнес (от киоска до корпорации), проекты (игры, книги, наука), политика, эмиграция.

const PROJ := {
	"game": {"n": "Игра", "months": 10, "sk": ["tech", "creative"], "scale": 6.0, "tail": 1.1},
	"app": {"n": "Приложение", "months": 6, "sk": ["tech", "business"], "scale": 5.0, "tail": 1.0},
	"book": {"n": "Книга", "months": 10, "sk": ["creative", "study"], "scale": 2.5, "tail": 1.2},
	"film": {"n": "Фильм", "months": 14, "sk": ["creative", "social"], "scale": 8.0, "tail": 1.1},
	"album": {"n": "Музыкальный альбом", "months": 8, "sk": ["creative", "social"], "scale": 3.0, "tail": 1.2},
	"research": {"n": "Научное исследование", "months": 18, "sk": ["study", "tech"], "scale": 2.0, "tail": 0.9},
	"invention": {"n": "Изобретение", "months": 24, "sk": ["tech", "study"], "scale": 10.0, "tail": 1.4},
}
const NAME_A := ["Тёмный", "Последний", "Тихий", "Забытый", "Алый", "Далёкий", "Ржавый", "Зимний", "Хрупкий", "Безымянный", "Вечный", "Дикий"]
const NAME_B := ["город", "путь", "сигнал", "остров", "ключ", "сад", "маршрут", "ветер", "архив", "рубеж", "поезд", "оркестр"]
const OFFICES := ["", "Местный депутат", "Мэр / губернатор", "Член парламента", "Министр", "Лидер страны"]


static func _name() -> String:
	return "«%s %s»" % [String(U.pick(NAME_A)), String(U.pick(NAME_B))]


# ------------------------------------------------------------------ работа
static func job_rows(g: Sim) -> Array:
	var rows: Array = []
	var p := g.p
	var ay: int = p.age_years()
	for jd in Actions.jobs():
		var j: Dictionary = jd
		var ok := true
		var why := ""
		if ay < int(j["age"]):
			ok = false
			why = "с %d лет" % int(j["age"])
		elif p.edu < int(j["edu"]):
			ok = false
			why = "нужно: %s" % Life.edu_name(int(j["edu"]))
		elif String(j["sk"]) != "" and float(p.skills[String(j["sk"])]) < float(j["skm"]):
			ok = false
			why = "навык %d" % int(float(j["skm"]))
		elif p.in_school and p.stage in ["school"] and ay < 16:
			ok = false
			why = "школа"
		rows.append({"id": j["id"], "n": j["n"], "sal": float(j["m"]) * g.unit(), "ok": ok, "why": why, "chance": hire_chance(g, j)})
	return rows


static func hire_chance(g: Sim, j: Dictionary) -> float:
	var p := g.p
	var sk := 0.0
	if String(j["sk"]) != "":
		sk = float(p.skills[String(j["sk"])]) / 200.0
	var unemp: float = float(g.c["unemp"])
	var ch: float = 0.62 - float(j["pr"]) / 200.0 + (p.smarts - 50.0) / 160.0 + sk + float(p.edu - int(j["edu"])) * 0.05 - p.record * 0.4 \
		- float(p.rep["infamy"]) / 300.0 + (p.looks - 50.0) / 500.0 - unemp / 120.0 - (0.1 if g.w.recession > 0 else 0.0)
	return clampf(ch * (0.4 + 0.6 * p.lang), 0.02, 0.97)


static func apply_job(g: Sim, id: String) -> String:
	var p := g.p
	var j: Dictionary = Actions.job_def(id)
	if j.is_empty():
		return ""
	if p.jail_months > 0:
		return "Вы в заключении."
	if p.ap < 1:
		return "Нет очков действий в этом месяце."
	for r in job_rows(g):
		if r["id"] == id and not bool(r["ok"]):
			return "Вы не подходите: %s." % String(r["why"])
	p.ap -= 1
	if randf() < hire_chance(g, j):
		var sal: float = float(j["m"]) * g.unit() * (0.85 + 0.3 * randf()) * (0.5 + 0.5 * p.lang)
		p.job = {"id": id, "n": String(j["n"]), "sal": sal, "lvl": 1, "months": 0, "sk": String(j["sk"])}
		p.jobless_months = 0
		p.perf = 55.0
		p.stats["jobs"] = int(p.stats["jobs"]) + 1
		var boss: Npc = g.make_npc("boss", 30.0 + randf() * 25.0, randf() < 0.4)
		boss.aff = 15.0
		for i in 3:
			g.make_npc("coworker", 20.0 + randf() * 30.0, randf() < 0.5).aff = 20.0
		p.note("Устроился(лась): %s." % String(j["n"]))
		if p.stage == "school" and p.age_years() >= 14:
			pass
		return "Вас приняли: %s. Зарплата ~%s в месяц." % [String(j["n"]), U.money(sal)]
	p.stress += 4.0
	return "Вам отказали (%s)." % String(j["n"])


static func quit_job(g: Sim) -> String:
	if g.p.job.is_empty():
		return ""
	var n: String = String(g.p.job["n"])
	g.p.job = {}
	g.p.note("Уволился(лась): %s." % n)
	return "Вы уволились: %s." % n


static func ask_raise(g: Sim) -> String:
	var p := g.p
	if p.job.is_empty():
		return "У вас нет работы."
	if p.ap < 1:
		return "Нет очков действий в этом месяце."
	p.ap -= 1
	var ch: float = clampf(0.1 + (p.perf - 50.0) / 120.0 + float(p.skills["social"]) / 400.0, 0.03, 0.6)
	if randf() < ch:
		p.job["sal"] = float(p.job["sal"]) * (1.08 + 0.1 * randf())
		return "Начальник согласился: вам повысили зарплату."
	return "Начальник отказал. «Сейчас не время»."


# ------------------------------------------------------------------ бизнес
static func start_biz(g: Sim, id: String) -> String:
	var p := g.p
	var d: Dictionary = Actions.biz_def(id)
	if d.is_empty():
		return ""
	if p.age_years() < 16:
		return "Для бизнеса нужно быть старше 16."
	if p.jail_months > 0:
		return "Вы в заключении."
	var cap: float = float(d["cap"]) * float(g.c["gdp_pc"]) * (0.8 + 0.4 * float(g.c["price"]) * 0.0 + 0.2)
	if p.money < cap:
		return "Не хватает капитала: нужно %s." % U.money(cap)
	if p.ap < 2:
		return "Нужно 2 очка действий."
	p.ap -= 2
	p.money -= cap
	var b := {"id": id, "n": "%s %s" % [String(d["n"]), _name()], "cap": cap, "value": cap, "age": 0, "rev": 0.0, "profit": 0.0, "size": 1, "q": 0.4, "ipo": false}
	p.businesses.append(b)
	p.note("Открыл(а) бизнес: %s." % String(b["n"]))
	p.add_skill("business", 3.0)
	return "Вы открыли бизнес: %s." % String(b["n"])


static func biz_size_name(s: int) -> String:
	return ["", "малый бизнес", "компания (десятки сотрудников)", "крупная компания (сотни)", "корпорация (тысячи)", "международная корпорация", "мегакорпорация"][clampi(s, 0, 6)]


static func biz_improve(g: Sim, idx: int) -> String:
	var p := g.p
	if idx < 0 or idx >= p.businesses.size():
		return ""
	if p.ap < 1:
		return "Нет очков действий."
	p.ap -= 1
	var b: Dictionary = p.businesses[idx]
	b["q"] = minf(1.0, float(b["q"]) + 0.06 + float(p.skills["business"]) / 1500.0)
	p.add_skill("business", 0.8)
	return "Вы занялись управлением: качество бизнеса растёт."


static func biz_invest(g: Sim, idx: int) -> String:
	var p := g.p
	if idx < 0 or idx >= p.businesses.size():
		return ""
	var amt: float = maxf(g.unit() * 3.0, p.money * 0.5)
	if p.money < g.unit() * 3.0:
		return "Нечего вкладывать."
	p.money -= amt
	var b: Dictionary = p.businesses[idx]
	b["cap"] = float(b["cap"]) + amt
	return "Вы вложили в бизнес %s." % U.money(amt)


static func biz_sell(g: Sim, idx: int) -> String:
	var p := g.p
	if idx < 0 or idx >= p.businesses.size():
		return ""
	var b: Dictionary = p.businesses[idx]
	var val: float = float(b["value"]) * 0.8
	p.money += val
	p.businesses.remove_at(idx)
	p.note("Продал(а) бизнес за %s." % U.money(val))
	return "Бизнес продан за %s." % U.money(val)


static func _biz_month(g: Sim) -> void:
	var p := g.p
	var u12: float = g.unit() * 12.0
	var dead: Array = []
	for bd in p.businesses:
		var b: Dictionary = bd
		var d: Dictionary = Actions.biz_def(String(b["id"]))
		b["age"] = int(b["age"]) + 1
		var skf: float = (float(p.skills[String(d["sk"])]) + float(p.skills["business"]) * 0.6) / 100.0
		var cap: float = float(b["cap"])
		var rev: float = cap * float(d["rev"]) * (0.45 + skf) * (0.6 + 0.6 * float(b["q"])) * g.w.econ_factor() * maxf(0.2, 1.0 + 0.35 * float(d["vol"]) * U.gauss())
		var profit: float = rev * float(d["mar"]) - (0.0 if p.job.is_empty() else 0.0)
		b["rev"] = rev
		b["profit"] = profit
		if profit > 0.0:
			p.money += profit * 0.6
			b["cap"] = cap + profit * 0.4
		else:
			b["cap"] = maxf(0.0, cap + profit)
		b["value"] = float(b["cap"]) * 1.2
		# банкротство: ~20% в первый год, ~50% к пятому
		var hz: float = (0.0185 if int(b["age"]) <= 12 else 0.0098) * (1.7 - skf * 0.8) * (0.6 + float(d["vol"])) * (1.0 + (0.8 if g.w.recession > 0 else 0.0)) * (1.25 - float(g.c["integrity"]) * 0.4)
		hz /= (1.0 + 0.7 * float(int(b["size"]) - 1))
		if g.war_here() > 0.5:
			hz *= 2.0
		if randf() < hz or float(b["cap"]) < u12 * 0.01:
			dead.append(b)
			continue
		# прорыв: контракт, инвестор или вирусный продукт
		if randf() < 0.004 + 0.02 * float(d["vol"]) * clampf(skf, 0.0, 1.2) * float(b["q"]):
			b["cap"] = float(b["cap"]) * (1.8 + 2.5 * randf())
			g.say("Прорыв в «%s»: крупный контракт или инвестор!" % String(b["n"]), "good")
		# рост размера
		var val: float = float(b["value"])
		var sz: int = int(b["size"])
		var thr: Array = [0.0, 20.0, 100.0, 1000.0, 10000.0, 100000.0, 1e12]
		if sz < 6 and val > u12 * float(thr[sz]):
			b["size"] = sz + 1
			g.say("Ваш бизнес вырос: «%s» — %s!" % [String(b["n"]), biz_size_name(sz + 1)], "good")
			p.note("Бизнес вырос до уровня «%s»." % biz_size_name(sz + 1))
			p.rep["fame"] = minf(100.0, float(p.rep["fame"]) + 4.0 * float(sz))
		if int(b["size"]) >= 3 and not b["ipo"] and String(b["id"]) in ["software", "gamestudio", "online"] and randf() < 0.01:
			b["ipo"] = true
			var ipo: float = float(b["value"]) * 0.35
			p.money += ipo
			b["cap"] = float(b["cap"]) * 1.3
			g.say("IPO! Вы продали долю компании и получили %s." % U.money(ipo), "money")
			p.note("IPO компании «%s»." % String(b["n"]))
	for b in dead:
		p.businesses.erase(b)
		var loss: float = float(b["value"]) * 0.2
		p.debt += loss
		g.say("Бизнес «%s» обанкротился (%d мес.). Долги: %s." % [String(b["n"]), int(b["age"]), U.money(loss)], "bad")
		p.note("Бизнес «%s» разорился." % String(b["n"]))
		p.stress += 30.0


# ------------------------------------------------------------------ проекты
static func start_project(g: Sim, kind: String) -> String:
	var p := g.p
	if not PROJ.has(kind):
		return ""
	if p.age_years() < 8:
		return "Рано для проектов."
	if p.projects.size() > 0:
		for pr in p.projects:
			if not bool(pr["done"]):
				return "Сначала завершите текущий проект."
	var d: Dictionary = PROJ[kind]
	var pr2 := {"kind": kind, "name": "%s %s" % [String(d["n"]), _name()], "prog": 0.0, "done": false, "roy": 0.0, "result": ""}
	p.projects.append(pr2)
	p.note("Начал(а) проект: %s." % String(pr2["name"]))
	return "Вы начали проект: %s. Работайте над ним каждый месяц." % String(pr2["name"])


static func work_project(g: Sim) -> void:
	var p := g.p
	var cur: Dictionary = {}
	for pr in p.projects:
		if not bool(pr["done"]):
			cur = pr
	if cur.is_empty():
		g.say("У вас нет активного проекта. Создайте его во вкладке «Проекты».", "info")
		p.ap += 1
		return
	var d: Dictionary = PROJ[String(cur["kind"])]
	var sk := 0.0
	for s in d["sk"]:
		sk += float(p.skills[String(s)])
	sk = sk / 200.0 + p.smarts / 400.0
	var step: float = 100.0 / float(d["months"]) * (0.55 + sk) * (0.7 + 0.6 * randf()) * 1.5
	cur["prog"] = minf(100.0, float(cur["prog"]) + step)
	for s in d["sk"]:
		p.add_skill(String(s), 1.0)
	g.say("Работа над проектом «%s»: %d%%." % [String(cur["name"]), int(cur["prog"])], "good")
	if float(cur["prog"]) >= 100.0:
		_release(g, cur)


static func _release(g: Sim, pr: Dictionary) -> void:
	var p := g.p
	var d: Dictionary = PROJ[String(pr["kind"])]
	var sk := 0.0
	for s in d["sk"]:
		sk += float(p.skills[String(s)])
	var quality: float = clampf(sk / 200.0 * 0.6 + p.smarts / 250.0 + 0.4 * randf(), 0.0, 1.3)
	var sales: float = pow(10.0, quality * 1.5 * float(d["tail"]) + 0.7 * U.gauss()) * float(d["scale"]) * g.unit() * 0.05
	pr["done"] = true
	pr["roy"] = sales * 0.04
	pr["quality"] = quality
	p.money += sales * 0.3
	p.stats["projects_done"] = int(p.stats["projects_done"]) + 1
	var verdict := "провалился"
	if sales > g.unit() * 40.0:
		verdict = "стал ХИТОМ"
	elif sales > g.unit() * 8.0:
		verdict = "хорошо приняли"
	elif sales > g.unit() * 1.5:
		verdict = "нашёл небольшую аудиторию"
	pr["result"] = "%s, выручка %s" % [verdict, U.money(sales)]
	g.say("Проект «%s» вышел: %s (выручка %s)." % [String(pr["name"]), verdict, U.money(sales)], "good" if sales > g.unit() * 8.0 else "info")
	p.note("Проект «%s» %s." % [String(pr["name"]), verdict])
	var nk: String = String({"game": "game", "app": "app", "book": "book", "film": "film", "album": "album", "research": "discovery", "invention": "invention"}.get(String(pr["kind"]), ""))
	if nk != "":
		News.emit(g, nk, {"amount": sales, "success": clampf(0.15 + 0.5 * sales / maxf(g.unit() * 40.0, 1.0), 0.05, 0.98), "scope": "national" if sales > g.unit() * 40.0 else "local", "novelty": 0.4})
	if sales > g.unit() * 40.0:
		p.rep["fame"] = minf(100.0, float(p.rep["fame"]) + 15.0)
		p.online["followers"] = int(p.online["followers"]) + int(sales / maxf(g.unit() * 0.05, 1.0))
	if String(pr["kind"]) in ["research", "invention"] and quality > 0.9 and not g.w.active_pandemics().is_empty():
		for pa in g.w.active_pandemics():
			pa["boost"] = float(pa["boost"]) + 0.2
		g.say("Результаты вашей работы помогли в борьбе с эпидемией!", "good")


static func project_from_text(g: Sim, text: String) -> bool:
	var t: String = TinyNet.norm(text)
	var make := false
	for w in ["сдела", "созда", "разработ", "напис", "запиш", "сниму", "снять", "постро", "начну", "начать", "хочу"]:
		if t.contains(w):
			make = true
	if not make:
		return false
	var kind := ""
	if t.contains("игр") and not t.contains("играть"):
		kind = "game"
	elif t.contains("приложен") or t.contains("сайт") or t.contains("программ"):
		kind = "app"
	elif t.contains("книг") or t.contains("роман") or t.contains("рассказ"):
		kind = "book"
	elif t.contains("фильм") or t.contains("кино"):
		kind = "film"
	elif t.contains("альбом") or t.contains("песн") or t.contains("музык"):
		kind = "album"
	elif t.contains("исследован") or t.contains("открыти") or t.contains("диссерт"):
		kind = "research"
	elif t.contains("изобре") or t.contains("прибор") or t.contains("ракет"):
		kind = "invention"
	if kind == "":
		var bk := ""
		for kw in {"кафе": "cafe", "магазин": "shop", "стартап": "software", "киоск": "kiosk", "ферм": "farm", "завод": "factory", "такси": "taxi", "мастерск": "workshop", "строит": "construction", "студи": "gamestudio"}:
			if t.contains(kw):
				bk = String({"кафе": "cafe", "магазин": "shop", "стартап": "software", "киоск": "kiosk", "ферм": "farm", "завод": "factory", "такси": "taxi", "мастерск": "workshop", "строит": "construction", "студи": "gamestudio"}[kw])
		if bk != "" and (t.contains("откр") or t.contains("созда") or t.contains("сдела") or t.contains("начать")):
			g.say(start_biz(g, bk), "good")
			return true
		return false
	g.say(start_project(g, kind), "good")
	return true


# ------------------------------------------------------------------ политика
static func run_office(g: Sim) -> String:
	var p := g.p
	var lvl: int = p.office + 1
	if lvl > 5 or Polity.is_pres(g):
		return "Вы уже на вершине власти."
	if lvl == 5:
		var left: int = Elect.months_to_next(g)
		return "Президента выбирают раз в 5 лет, внеочередных выборов нет. Следующие через %d мес. (около %d г.). Когда они начнутся, вам предложат выдвинуться%s." % [left, g.w.year + left / 12, "" if Elect.eligible(g) else " — но сейчас вам не хватает известности, должности или возраста (нужно 30+)"]
	if p.age_years() < 21:
		return "Для выборов нужно быть старше 21."
	if p.jail_months > 0:
		return "Вы в заключении."
	if p.ap < 2:
		return "Нужно 2 очка действий."
	var cost: float = g.unit() * 4.0 * float(lvl * lvl)
	if p.money < cost:
		return "На кампанию нужно %s." % U.money(cost)
	p.ap -= 2
	p.money -= cost
	var integ: float = float(g.c["integrity"])
	var score: float = p.power * 0.04 + float(p.rep["fame"]) * 0.035 + float(p.rep["respect"]) * 0.02 + float(p.rep["trust"]) * 0.015 - float(lvl) * 1.4 - 0.6 - float(p.rep["infamy"]) * 0.02 - p.record * 2.0
	if p.party:
		score += 0.8
	if integ < 0.3 and p.power < 70.0:
		score -= 2.0
	if randf() < U.sig(score):
		p.office = lvl
		g.say("Вы победили на выборах! Должность: %s." % OFFICES[lvl], "good")
		p.note("Избран(а): %s." % OFFICES[lvl])
		p.rep["fame"] = minf(100.0, float(p.rep["fame"]) + 8.0)
		return "Вы избраны: %s." % OFFICES[lvl]
	p.power = maxf(0.0, p.power - 4.0)
	return "Вы проиграли выборы."


static func _politics_month(g: Sim) -> void:
	var p := g.p
	if p.office <= 0:
		return
	p.money += g.unit() * 1.2 * float(p.office)
	if p.office >= 4 and not Polity.is_pres(g) and g.w.month == 5 and randf() < 0.6:
		_leader_decision(g)


static func _leader_decision(g: Sim) -> void:
	var p := g.p
	var iso: String = p.iso
	var opts: Array = []
	var txt := ""
	var pans: Array = g.w.active_pandemics()
	if not pans.is_empty() and randf() < 0.7:
		txt = "В стране эпидемия «%s». Советники предлагают меры." % String(pans[0]["name"])
		opts.append(["Жёсткий карантин и вакцинация", func():
			pans[0]["ctrl"][iso] = 0.75
			pans[0]["boost"] = float(pans[0]["boost"]) + 0.1
			p.rep["trust"] = minf(100.0, float(p.rep["trust"]) + 3.0)
			g.say("Вы ввели строгие меры. Эпидемия в стране идёт на спад.", "good")])
		opts.append(["Ничего не делать", func(): g.say("Вы не стали вмешиваться.", "info")])
	elif g.w.wars.has(iso):
		txt = "Страна воюет. Генералы просят решения."
		opts.append(["Начать мирные переговоры", func():
			if randf() < 0.5:
				g.w.wars.erase(iso)
				g.say("Переговоры удались: война окончена.", "good")
			else:
				g.say("Противник отверг переговоры.", "bad")])
		opts.append(["Продолжить войну", func(): g.say("Война продолжается.", "bad")])
	else:
		txt = "Время принять политическое решение для страны."
		opts.append(["Вложить в здравоохранение и образование", func():
			var c: Dictionary = g.c
			c["gdp_pc"] = float(c["gdp_pc"]) * 1.01
			c["le"] = float(c["le"]) + 0.4
			Data.derive(c)
			g.say("Реформа принесла плоды: продолжительность жизни в стране растёт.", "good")])
		opts.append(["Усилить полицию и порядок", func():
			var c2: Dictionary = g.c
			c2["cpi"] = minf(95.0, float(c2["cpi"]) + 2.0)
			Data.derive(c2)
			g.say("Порядок в стране улучшился.", "info")])
		if p.office >= 5:
			opts.append(["Начать военный конфликт с соседом", func():
				var nb: Array = []
				for cc in Data.countries:
					if cc["sub"] == g.c["sub"] and cc["iso"] != iso:
						nb.append(cc["iso"])
				if nb.is_empty():
					return
				var tgt: String = String(U.pick(nb))
				g.w.wars[iso] = 0.7
				g.w.wars[tgt] = 0.7
				g.w.push("%s начала войну против %s." % [g.cn(), g.w.cn(tgt)], true)
				g.w.tension += 0.15
				p.rep["infamy"] = minf(100.0, float(p.rep["infamy"]) + 20.0)
				p.note("Начал(а) войну.")])
		opts.append(["Ничего", func(): pass])
	g.ask("Решение главы государства", txt, opts)


# ------------------------------------------------------------------ эмиграция
static func emigrate_cost(g: Sim, iso: String) -> float:
	var t: Dictionary = Data.by_iso[iso]
	return 600.0 + maxf(0.0, float(t["wealth"]) - float(g.c["wealth"])) * 5000.0 + float(t["gdp_pc"]) * 0.05


static func emigrate_chance(g: Sim, iso: String) -> float:
	var p := g.p
	var t: Dictionary = Data.by_iso[iso]
	var gap: float = float(t["wealth"]) - float(g.c["wealth"])
	var ch: float = 0.3 + float(p.edu) * 0.07 + (p.money / maxf(emigrate_cost(g, iso), 1.0)) * 0.03 - gap * 0.45 - p.record * 0.5 + (0.3 if g.war_here() > 0.4 else 0.0) + float(p.skills["tech"]) / 400.0
	if gap < 0.0:
		ch += 0.2
	return clampf(ch, 0.03, 0.95)


static func emigrate(g: Sim, iso: String) -> String:
	var p := g.p
	if iso == p.iso:
		return "Вы уже здесь."
	if p.age_years() < 16:
		return "Пока вы несовершеннолетний, решает семья."
	if p.jail_months > 0:
		return "Вы в заключении."
	if p.ap < 2:
		return "Нужно 2 очка действий."
	var cost: float = emigrate_cost(g, iso)
	if p.money < cost:
		return "Не хватает денег на переезд: %s." % U.money(cost)
	p.ap -= 2
	p.money -= cost
	if randf() >= emigrate_chance(g, iso):
		return "Вам отказали во въезде/визе в страну %s." % g.w.cn(iso)
	var old: String = p.iso
	p.iso = iso
	g.c = Data.by_iso[iso]
	p.lang = 0.2
	p.job = {}
	p.stats["countries"] = int(p.stats["countries"]) + 1
	p.flags.erase("case_at_large")
	p.wanted = 0.0
	g.say("Вы переехали: %s → %s. Всё придётся начинать заново." % [g.w.cn(old), g.w.cn(iso)], "good")
	p.note("Эмигрировал(а) в страну %s." % g.w.cn(iso))
	p.stress += 15.0
	var e0: float = float(g.c["le"])
	p.flags["b"] = Data.calib_b(clampf(e0 * 0.5 + float(p.flags["e0"]) * 0.5, 40.0, 90.0))
	return "Вы переехали в страну %s." % g.w.cn(iso)


static func country_from_text(text: String) -> String:
	var t: String = TinyNet.norm(text)
	if not (t.contains("перее") or t.contains("уех") or t.contains("эмигр") or t.contains("улет") or t.contains("сбеж")):
		return ""
	for c in Data.countries:
		var ru: String = TinyNet.norm(String(c["ru"]))
		var stem: String = ru.substr(0, maxi(4, ru.length() - 2))
		if t.contains(stem):
			return String(c["iso"])
	return ""


# ------------------------------------------------------------------ помесячно
static func month(g: Sim) -> void:
	var p := g.p
	if p.lang < 1.0:
		p.lang = minf(1.0, p.lang + 0.012)
	var cr: float = float(p.flags.get("crypto", 0.0))
	if cr > 0.0:
		var nc: float = maxf(0.0, cr * (1.0 + 0.008 + 0.16 * U.gauss()))
		p.invested = maxf(0.0, p.invested + nc - cr)
		p.flags["crypto"] = nc
	if p.jail_months <= 0:
		_biz_month(g)
	for pr in p.projects:
		if bool(pr["done"]) and float(pr["roy"]) > 1.0:
			p.money += float(pr["roy"])
			pr["roy"] = float(pr["roy"]) * 0.97
	_politics_month(g)
