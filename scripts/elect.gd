class_name Elect
extends RefCounted
## Выборы главы страны раз в 5 лет. Избиратели — 100 нейросетей: ОДНА сеть, обученная в Python (tools/train_voter.py),
## у каждого избирателя её веса слегка мутированы (гауссов шум ~12%), а профиль (возраст, доход, религиозность, взгляды…)
## взят из статистики страны. Речь игрока разбирает президентская сеть PresNet: избиратели голосуют за программу и качества кандидата.

const N_VOTERS := 100
const ABSTAIN_T := -2.4
static var NOISE := 1.0   # индивидуальные «вкусы» избирателя: личные симпатии, которых нет в профиле
const ARCH := {
	"liberal": {"ru": "Либерал", "speech": "Снизить налоги и поддержать малый бизнес. Дать свободу прессе и независимые суды. Разрешить митинги. Открыть торговлю со всем миром. Бороться с коррупцией."},
	"social": {"ru": "Социал-демократ", "speech": "Поднять пенсии и пособия. Увеличить расходы на здравоохранение и образование. Повысить налоги на крупный бизнес. Повысить минимальную зарплату. Бороться с коррупцией."},
	"nation": {"ru": "Националист", "speech": "Закрыть границы для мигрантов. Увеличить армию. Усилить патриотическое воспитание в школах. Поднять пошлины на импорт. Усилить роль религии в государстве."},
	"force": {"ru": "Сторонник порядка", "speech": "Усилить полицию и поставить камеры наблюдения. Ужесточить наказания за преступления. Вернуть смертную казнь. Усилить борьбу с наркотиками."},
	"techno": {"ru": "Технократ", "speech": "Потратить миллиард на науку и технологии. Увеличить расходы на образование. Бороться с коррупцией. Сократить штат чиновников. Открыть торговлю."},
	"popul": {"ru": "Популист", "speech": "Раздать деньги людям. Снизить налоги и поднять пенсии. Посадить всех коррупционеров. Увеличить расходы на здравоохранение. Закрыть границы."},
	"green": {"ru": "Зелёный", "speech": "Увеличить расходы на экологию. Ввести жёсткие экологические нормы. Поддержать образование. Принять беженцев. Дать больше свободы меньшинствам."},
	"auto": {"ru": "Сильная рука", "speech": "Навести порядок железной рукой. Усилить репрессии против несогласных. Ввести цензуру в газетах и на телевидении. Увеличить армию. Усилить госпропаганду."}}
const PS_NAMES := ["r_kill", "r_detain", "r_expel", "r_curfew", "r_benefit", "r_confiscate", "pen_death", "pen_corporal", "f_war", "f_nuke", "p_enrich", "p_term"]

static var ready_ := false
static var NIN := 62
static var NP := 44
static var NT := 9
static var NV := 9
static var H1 := 48
static var H2 := 24
static var YM := 0.0
static var YS := 1.0
static var SIGMA := PackedFloat32Array()
static var MUT := 0.12
static var PLAT: Array = []
static var W: Array = []                 # базовые веса [W1,b1,W2,b2,W3,b3]
static var tests: Array = []
static var report_text := ""
static var _arch_cache: Dictionary = {}


static func load_weights() -> void:
	if ready_:
		return
	var meta: Dictionary = TinyNet._json("res://data/voter_meta.json")
	NIN = int(meta["nin"]); H1 = int(meta["h1"]); H2 = int(meta["h2"]); YM = float(meta["ymean"]); YS = float(meta["ystd"]); MUT = float(meta["mutate"])
	PLAT = meta["plat"]
	NP = PLAT.size()
	NT = meta["trait"].size()
	NV = meta["prof"].size()
	SIGMA = PackedFloat32Array(meta["sig"])
	tests = meta.get("tests", [])
	report_text = String(meta.get("report", ""))
	var f := FileAccess.open("res://data/voter_weights.bin", FileAccess.READ)
	var sizes := [NIN * H1, H1, H1 * H2, H2, H2, 1]
	W.clear()
	for s in sizes:
		W.append(f.get_buffer(int(s) * 4).to_float32_array())
	ready_ = true


static func mutant(scale: float = -1.0) -> Array:
	## один избиратель = копия базовой сети с гауссовым шумом на весах
	var m: float = MUT if scale < 0.0 else scale
	var res: Array = []
	for k in 6:
		var src: PackedFloat32Array = W[k]
		var dst := PackedFloat32Array()
		dst.resize(src.size())
		var sg: float = SIGMA[k] * m
		for i in src.size():
			dst[i] = src[i] + randfn(0.0, sg)
		res.append(dst)
	return res


static func utility(w: Array, x: PackedFloat32Array) -> float:
	var W1: PackedFloat32Array = w[0]
	var b1: PackedFloat32Array = w[1]
	var W2: PackedFloat32Array = w[2]
	var b2: PackedFloat32Array = w[3]
	var W3: PackedFloat32Array = w[4]
	var b3: PackedFloat32Array = w[5]
	var h1 := PackedFloat32Array()
	h1.resize(H1)
	for k in H1:
		h1[k] = b1[k]
	for i in NIN:
		var xi: float = x[i]
		if xi == 0.0:
			continue
		var base: int = i * H1
		for k in H1:
			h1[k] += xi * W1[base + k]
	for k in H1:
		h1[k] = tanh(h1[k])
	var out: float = b3[0]
	for m in H2:
		var s: float = b2[m]
		for k in H1:
			s += h1[k] * W2[k * H2 + m]
		out += tanh(s) * W3[m]
	return out * YS + YM


# ------------------------------------------------------------------ программы кандидатов
static func platform(frame: Dictionary, n_coherent: int) -> PackedFloat32Array:
	var v := PackedFloat32Array()
	v.resize(NP)
	for i in NP:
		var nm: String = PLAT[i]
		if nm == "strength":
			v[i] = minf(1.0, float(n_coherent) / 4.0)
		else:
			v[i] = float(frame.get(nm, 0.0))
	return v


static func arch_platform(id: String) -> Dictionary:
	if _arch_cache.has(id):
		return _arch_cache[id]
	PresNet.load_weights()
	var sp: Dictionary = PresNet.speech(String(ARCH[id]["speech"]))
	var res := {"frame": sp["frame"], "n": int(sp["n"]), "plat": platform(sp["frame"], int(sp["n"]))}
	_arch_cache[id] = res
	return res


static func _traits(fame: float, trust: float, respect: float, infamy: float, record: float, age: float, incumbent: bool, perf: float, campaign: float) -> PackedFloat32Array:
	var t := PackedFloat32Array()
	t.resize(NT)
	t[0] = clampf(fame, 0.0, 1.0)
	t[1] = clampf(trust, 0.0, 1.0)
	t[2] = clampf(respect, 0.0, 1.0)
	t[3] = clampf(infamy, 0.0, 1.0)
	t[4] = clampf(record, 0.0, 1.0)
	t[5] = clampf((age - 55.0) / 30.0, -1.0, 1.0)
	t[6] = 1.0 if incumbent else 0.0
	t[7] = clampf(perf, -1.0, 1.0) if incumbent else 0.0
	t[8] = clampf(campaign, 0.0, 1.0)
	return t


static func _name(iso: String, female: bool) -> String:
	var cul: String = Names.culture(iso)
	return Names.full(cul, Names.first(cul, female), Names.surname(cul), female)


static func pick_archetypes(g: Sim, n: int, exclude: Array = []) -> Array:
	var c: Dictionary = g.c
	var integ: float = float(c["integrity"])
	var wl: float = float(c["wealth"])
	var war: float = g.w.war_of(g.p.iso)
	var wts := {"liberal": 0.6 + 1.6 * integ, "social": 1.2, "nation": 1.0 + 1.5 * war + 0.5 * (1.0 - wl), "force": 0.8 + 0.5 * float(c["harsh"]), "techno": 0.5 + 1.0 * wl,
		"popul": 1.3, "green": 0.2 + 0.9 * wl, "auto": 0.2 + 3.0 * pow(1.0 - integ, 2.0)}
	for e in exclude:
		wts.erase(e)
	var res: Array = []
	for _i in n:
		if wts.is_empty():
			break
		var id: String = U.wpick(wts)
		res.append(id)
		wts.erase(id)
	return res


static func ai_candidate(g: Sim, arch: String, incumbent: bool, perf: float) -> Dictionary:
	var fem: bool = randf() < 0.3
	var ap: Dictionary = arch_platform(arch)
	var plat: PackedFloat32Array = ap["plat"].duplicate()
	for i in NP:   # у людей программа всегда чуть отличается от шаблона
		if PLAT[i] != "strength" and plat[i] != 0.0:
			plat[i] = clampf(plat[i] + 0.12 * randfn(0.0, 1.0), -1.0, 1.0)
	var tr: PackedFloat32Array = _traits(randf() * 0.5 + (0.3 if incumbent else 0.0), 0.35 + 0.4 * randf(), 0.3 + 0.4 * randf(), randf() * 0.35 * (1.0 + (1.0 - float(g.c["integrity"]))), (0.15 * randf() if randf() < 0.1 else 0.0),
		42.0 + 25.0 * randf(), incumbent, perf, 0.3 + 0.5 * randf())
	return {"name": _name(g.p.iso, fem), "arch": arch, "arch_ru": String(ARCH[arch]["ru"]), "plat": plat, "trait": tr, "player": false, "incumbent": incumbent, "speech": String(ARCH[arch]["speech"]), "frame": ap["frame"], "n": ap["n"]}


# ------------------------------------------------------------------ избиратели
static func _age_cdf(c: Dictionary) -> Array:
	var le: float = float(c["le"])
	var cbr: float = float(c["cbr"])
	var r: float = clampf((cbr - 1000.0 / maxf(le, 40.0)) / 1000.0, -0.012, 0.04)
	var L: float = le + 6.0
	var imr: float = clampf(Data.imr_of(le), 0.0, 0.25)
	var cdf: Array = []
	var tot := 0.0
	for a in range(18, 101):
		tot += exp(-r * float(a)) * (1.0 / (1.0 + exp((float(a) - L) / 11.0))) * (1.0 - imr)
		cdf.append(tot)
	for i in cdf.size():
		cdf[i] = float(cdf[i]) / tot
	return cdf


static func make_voters(g: Sim, n: int = N_VOTERS) -> Array:
	var c: Dictionary = g.c
	var iso: String = g.p.iso
	var integ: float = float(c["integrity"])
	var wl: float = float(c["wealth"])
	var war: float = g.w.war_of(iso)
	var sub: String = String(c["sub"])
	var rel_base: float = 0.75 - 0.6 * wl
	if sub in ["Western Asia", "Northern Africa", "Southern Asia"]:
		rel_base += 0.2
	elif sub == "Sub-Saharan Africa":
		rel_base += 0.1
	var auth_mu: float = 0.9 * (0.5 - integ) + 0.15 * (float(c["harsh"]) - 1.0) + 0.3 * war
	var mood_mu := 0.0
	if Polity.is_pres(g):
		mood_mu = (float(g.pol["approval"]) - 50.0) / 50.0
	else:
		mood_mu = clampf(-0.05 * (float(c["unemp"]) - 8.0) + 0.3 * (wl - 0.5), -0.6, 0.6)
	var cdf: Array = _age_cdf(c)
	var voters: Array = []
	for i in n:
		var u: float = randf()
		var age := 18 + cdf.size() - 1
		for k in cdf.size():
			if u <= float(cdf[k]):
				age = 18 + k
				break
		var pf := PackedFloat32Array()
		pf.resize(NV)
		pf[0] = clampf((float(age) - 45.0) / 30.0, -1.0, 1.0)
		pf[1] = clampf(randfn(0.0, 0.5), -1.0, 1.0)
		pf[2] = clampf(rel_base + 0.25 * randfn(0.0, 1.0), 0.0, 1.0)
		pf[3] = clampf(0.3 + 0.5 * wl + 0.25 * randfn(0.0, 1.0), 0.0, 1.0)
		pf[4] = clampf(auth_mu + 0.5 * randfn(0.0, 1.0), -1.0, 1.0)
		pf[5] = clampf(randfn(0.0, 0.55), -1.0, 1.0)
		pf[6] = clampf(0.1 + 0.4 * war + 0.5 * randfn(0.0, 1.0), -1.0, 1.0)
		pf[7] = clampf(integ + 0.2 * randfn(0.0, 1.0), 0.0, 1.0)
		pf[8] = clampf(mood_mu + 0.4 * randfn(0.0, 1.0), -1.0, 1.0)
		voters.append({"id": i + 1, "age": age, "prof": pf, "w": mutant()})
	return voters


static func _x(plat: PackedFloat32Array, tr: PackedFloat32Array, pf: PackedFloat32Array) -> PackedFloat32Array:
	var x := PackedFloat32Array()
	x.append_array(plat)
	x.append_array(tr)
	x.append_array(pf)
	return x


static func voter_desc(v: Dictionary) -> String:
	var pf: PackedFloat32Array = v["prof"]
	var t: PackedStringArray = PackedStringArray()
	t.append("%d лет" % int(v["age"]))
	if pf[1] < -0.35:
		t.append("небогатый")
	elif pf[1] > 0.4:
		t.append("состоятельный")
	if pf[2] > 0.6:
		t.append("верующий")
	elif pf[2] < 0.25:
		t.append("светский")
	if pf[4] > 0.3:
		t.append("за порядок")
	elif pf[4] < -0.3:
		t.append("за свободы")
	if pf[5] > 0.3:
		t.append("за рынок")
	elif pf[5] < -0.3:
		t.append("за соцгарантии")
	if pf[6] > 0.35:
		t.append("патриот")
	return ", ".join(t)


# ------------------------------------------------------------------ голосование
static func run(g: Sim, cands: Array) -> Dictionary:
	load_weights()
	var voters: Array = make_voters(g)
	var nc: int = cands.size()
	var votes: Array = []
	votes.resize(nc)
	votes.fill(0)
	var abstain := 0
	var grid: Array = []
	var seg_keys := ["молодые (до 35)", "старшие (55+)", "небогатые", "состоятельные", "верующие", "светские", "за порядок", "за свободы", "за рынок", "за соцгарантии"]
	var seg_tot: Dictionary = {}
	var seg_me: Dictionary = {}
	for k in seg_keys:
		seg_tot[k] = 0
		seg_me[k] = 0
	for v in voters:
		var us: Array = []
		var best := -1
		var bu := -1.0e9
		for ci in nc:
			var cd: Dictionary = cands[ci]
			var u: float = utility(v["w"], _x(cd["plat"], cd["trait"], v["prof"])) + NOISE * randfn(0.0, 1.0)
			us.append(u)
			if u > bu:
				bu = u
				best = ci
		var p_vote: float = 1.0 / (1.0 + exp(-(bu - ABSTAIN_T) * 1.4))
		var vt := -1
		if randf() < p_vote:
			vt = best
			votes[best] = int(votes[best]) + 1
		else:
			abstain += 1
		v["vote"] = vt
		v["us"] = us
		grid.append({"vote": vt, "tip": "№%d: %s" % [int(v["id"]), voter_desc(v)]})
		var pf: PackedFloat32Array = v["prof"]
		var segs: Array = []
		if int(v["age"]) < 35:
			segs.append("молодые (до 35)")
		if int(v["age"]) >= 55:
			segs.append("старшие (55+)")
		if pf[1] < -0.3:
			segs.append("небогатые")
		if pf[1] > 0.3:
			segs.append("состоятельные")
		if pf[2] > 0.6:
			segs.append("верующие")
		if pf[2] < 0.3:
			segs.append("светские")
		if pf[4] > 0.3:
			segs.append("за порядок")
		if pf[4] < -0.3:
			segs.append("за свободы")
		if pf[5] > 0.3:
			segs.append("за рынок")
		if pf[5] < -0.3:
			segs.append("за соцгарантии")
		for sk in segs:
			seg_tot[sk] = int(seg_tot[sk]) + 1
			if vt == 0:
				seg_me[sk] = int(seg_me[sk]) + 1
	var cv: int = N_VOTERS - abstain
	var winner := 0
	for i in nc:
		if int(votes[i]) > int(votes[winner]):
			winner = i
	var out_c: Array = []
	for i in nc:
		var cd2: Dictionary = cands[i]
		out_c.append({"name": cd2["name"], "arch_ru": cd2["arch_ru"], "votes": int(votes[i]), "share": float(votes[i]) / maxf(float(cv), 1.0), "player": bool(cd2["player"]), "incumbent": bool(cd2["incumbent"])})
	# сегменты для первого кандидата (игрока)
	var seg_lines: Array = []
	var arr: Array = []
	for sk in seg_keys:
		if int(seg_tot[sk]) >= 6:
			arr.append([sk, float(seg_me[sk]) / float(seg_tot[sk])])
	arr.sort_custom(func(a, b): return float(a[1]) > float(b[1]))
	if arr.size() >= 2:
		seg_lines.append("Больше всего за первого кандидата: %s (%.0f%%), %s (%.0f%%)." % [arr[0][0], 100.0 * float(arr[0][1]), arr[1][0], 100.0 * float(arr[1][1])])
		seg_lines.append("Меньше всего: %s (%.0f%%), %s (%.0f%%)." % [arr[arr.size() - 1][0], 100.0 * float(arr[arr.size() - 1][1]), arr[arr.size() - 2][0], 100.0 * float(arr[arr.size() - 2][1])])
	var why: String = _why(cands[0], voters)
	return {"cands": out_c, "turnout": float(cv) / float(N_VOTERS), "winner": winner, "grid": grid, "segments": seg_lines, "why": why, "n_voters": N_VOTERS}


static func _why(cd: Dictionary, voters: Array) -> String:
	## что сильнее всего повлияло на результат первого кандидата: обещания, жёсткие пункты, личные качества (разница полезности «с» и «без»)
	var plat: PackedFloat32Array = cd["plat"]
	var tr: PackedFloat32Array = cd["trait"]
	var nlev: int = NP - PS_NAMES.size() - 1
	var p_nolev := plat.duplicate()
	for i in range(0, nlev):
		p_nolev[i] = 0.0
	var p_nops := plat.duplicate()
	var has_ps := false
	for i in range(nlev, NP - 1):
		if absf(plat[i]) > 0.3:
			has_ps = true
		p_nops[i] = 0.0
	var tr0 := PackedFloat32Array()
	tr0.resize(NT)
	tr0[0] = 0.15
	tr0[1] = 0.5
	tr0[2] = 0.4
	var a := 0.0
	var b := 0.0
	var c := 0.0
	var cnt := 0
	for v in voters:
		if cnt >= 40:
			break
		cnt += 1
		var w: Array = v["w"]
		var pf: PackedFloat32Array = v["prof"]
		var full: float = utility(w, _x(plat, tr, pf))
		a += full - utility(w, _x(p_nolev, tr, pf))
		b += full - utility(w, _x(p_nops, tr, pf))
		c += full - utility(w, _x(plat, tr0, pf))
	var n: float = maxf(float(cnt), 1.0)
	var parts: Array = [["обещания по экономике и политике", a / n], ["ваша репутация и известность", c / n]]
	if has_ps:
		parts.append(["жёсткие и спорные пункты (насилие, война, обогащение, власть)", b / n])
	parts.sort_custom(func(x, y): return absf(float(x[1])) > absf(float(y[1])))
	var s := ""
	for p in parts:
		var v2: float = float(p[1])
		if absf(v2) >= 0.15:
			s += "%s — %s; " % [String(p[0]), ("в плюс" if v2 > 0 else "в минус")]
	return s.strip_edges().trim_suffix(";")


# ------------------------------------------------------------------ вход и результат
static func eligible(g: Sim) -> bool:
	var p := g.p
	if p.age_years() < 30 or p.jail_months > 0 or not p.alive:
		return false
	return Polity.is_pres(g) or p.office >= 3 or float(p.rep["fame"]) >= 10.0 or bool(p.party)


static func pending(g: Sim) -> bool:
	return bool(g.pol.get("election_open", false))


static func _phase(iso: String) -> int:
	var h := 7
	for i in iso.length():
		h = (h * 31 + iso.unicode_at(i)) % 60
	return h


static func months_to_next(g: Sim) -> int:
	var t: int = g.w.year * 12 + g.w.month
	return posmod(_phase(g.p.iso) - t, 60) if posmod(_phase(g.p.iso) - t, 60) > 0 else 60


static func month(g: Sim) -> void:
	## выборы в стране, где игрок не президент
	if Polity.is_pres(g) or g.over or pending(g):
		return
	var t: int = g.w.year * 12 + g.w.month
	if t % 60 != _phase(g.p.iso):
		return
	if g.p.age_years() < 18:
		_ai_only(g, false)
		return
	if eligible(g):
		g.ask("Выборы главы страны", "В стране %s выборы президента (они проходят раз в 5 лет). Вы можете выдвинуться: нужно написать предвыборную речь — 100 избирателей-нейросетей решат, за кого голосовать." % g.cn(), [
			["Выдвинуться и написать речь", func():
				g.pol["election_open"] = true
				g.pol["incumbent_run"] = false],
			["Не участвовать", func(): _ai_only(g, true)]])
	else:
		_ai_only(g, true)


static func due(g: Sim) -> void:
	## срок президента-игрока закончился
	var pol: Dictionary = g.pol
	if bool(pol["dictator"]):
		pol["next_election"] = 100000
		return
	if pending(g) or not g.decisions.is_empty():
		pol["next_election"] = 1
		return
	if int(pol["term_limit"]) > 0 and int(pol["terms"]) >= int(pol["term_limit"]):
		g.ask("Конец срока", "Конституция не позволяет вам баллотироваться в %d-й раз. Что вы сделаете?" % (int(pol["terms"]) + 1), [
			["Уйти по конституции", func(): Polity.leave_office(g, "истёк предельный срок полномочий")],
			["Остаться вопреки конституции (риск)", func():
				var ok: bool = randf() < clampf(0.3 + float(pol["army"]) / 150.0 + float(pol["elite"]) / 300.0 - 0.25 * (float(pol["unrest"]) / 100.0), 0.05, 0.9)
				if ok:
					pol["dictator"] = true
					pol["term_limit"] = 0
					pol["legit"] = float(pol["legit"]) - 25.0
					pol["unrest"] = float(pol["unrest"]) + 15.0
					Polity.clamp_state(pol)
					g.say("Вы остались у власти вопреки конституции. Выборов больше не будет.", "bad")
					g.w.push("%s: президент остаётся у власти вопреки конституции." % g.cn(), true)
					News.emit(g, "term_ext", {"scope": "national", "sev": 0.9}, {"nolog": true})
				else:
					g.say("Парламент, суды и улица заставили вас уйти.", "bad")
					Polity.leave_office(g, "вынужденная отставка")]])
		return
	g.ask("Выборы президента", "Срок вашего правления истёк. Переизбираться? Придётся написать предвыборную речь, а избиратели судят и по вашим словам, и по вашим делам.", [
		["Баллотироваться на новый срок", func():
			g.pol["election_open"] = true
			g.pol["incumbent_run"] = true],
		["Не баллотироваться (уйти)", func(): Polity.leave_office(g, "не стали переизбираться")]])


static func _incumbent_perf(g: Sim) -> float:
	var pol: Dictionary = g.pol
	if bool(pol.get("on", false)):
		var base: Dictionary = pol["base"]
		var r: float = float(g.c["gdp_pc"]) / maxf(float(base["gdp_pc"]), 1.0)
		return clampf((float(pol["approval"]) - 50.0) / 45.0 + 2.0 * (r - 1.0) - 0.004 * (float(pol["unrest"]) - 20.0), -1.0, 1.0)
	var rl: Dictionary = pol.get("ruler", {})
	if rl.is_empty():
		return randfn(0.0, 0.4)
	var c: Dictionary = g.c
	return clampf(8.0 * (float(c["gdp_pc"]) / maxf(float(rl.get("gdp", c["gdp_pc"])), 1.0) - 1.0) - 0.05 * (float(c["unemp"]) - float(rl.get("unemp", c["unemp"]))) + 0.2 * randfn(0.0, 1.0), -1.0, 1.0)


static func _ai_field(g: Sim, n_ai: int) -> Array:
	var rl: Dictionary = g.pol.get("ruler", {})
	var res: Array = []
	var ids: Array = []
	if not Polity.is_pres(g):
		var inc_arch: String = String(rl.get("arch", ""))
		if inc_arch == "" or not ARCH.has(inc_arch):
			inc_arch = String(pick_archetypes(g, 1)[0])
		var inc: Dictionary = ai_candidate(g, inc_arch, true, _incumbent_perf(g))
		if rl.has("name"):
			inc["name"] = String(rl["name"])
		res.append(inc)
		ids.append(inc_arch)
	for id in pick_archetypes(g, n_ai - res.size(), ids):
		res.append(ai_candidate(g, String(id), false, 0.0))
	return res


static func _ai_only(g: Sim, news: bool) -> void:
	load_weights()
	var field: Array = _ai_field(g, 4)
	# ставим первым «условного» кандидата, чтобы run() считал сегменты; игрока в списке нет
	var r: Dictionary = run(g, field)
	var w: Dictionary = field[int(r["winner"])]
	g.pol["ruler"] = {"name": w["name"], "arch": w["arch"], "m": g.months, "gdp": float(g.c["gdp_pc"]), "unemp": float(g.c["unemp"])}
	if news:
		var cs: Array = r["cands"]
		var shares := ""
		for cc in cs:
			shares += "%s %.0f%%, " % [String(cc["name"]), 100.0 * float(cc["share"])]
		g.w.push("Выборы президента в стране %s: победил(а) %s (%s). Явка %.0f%%." % [g.cn(), w["name"], w["arch_ru"], 100.0 * float(r["turnout"])], true)
		News.emit(g, "election", {"who": "third", "scope": "national", "actor": News.actor_from_name(String(w["name"])), "known": true, "turnout": 100.0 * float(r["turnout"]), "a_role": "leader", "a_fame": 60.0}, {"nolog": true})
		g.say("Выборы президента в вашей стране: победил(а) %s (%s). %s" % [w["name"], w["arch_ru"], shares.trim_suffix(", ")], "world")


static func submit(g: Sim, speech_text: String, spend_frac: float = 0.15) -> Dictionary:
	## игрок подал речь -> голосование 100 нейросетей -> итог
	speech_text = U.clean_text(speech_text, 3000, true)
	load_weights()
	PresNet.load_weights()
	var p := g.p
	var pol: Dictionary = g.pol
	var is_inc: bool = Polity.is_pres(g)
	if is_inc:
		Polity.sync_ctx(g)
	var sp: Dictionary = PresNet.speech(speech_text)
	var fr: Dictionary = (sp["frame"] as Dictionary).duplicate()
	var nco: int = int(sp["n"])
	# избиратели видят и слова, и дела действующего президента
	if is_inc:
		for nm in Polity.LEVERS:
			fr[nm] = clampf(0.5 * float(fr[nm]) + 0.5 * Polity.lev(g, nm), -1.0, 1.0)
		var pop: float = maxf(float(g.c["pop"]), 1.0)
		fr["r_kill"] = maxf(float(fr["r_kill"]), minf(1.0, float(pol["killed"]) / pop * 1.0e5 / 8.0))
		fr["r_detain"] = maxf(float(fr["r_detain"]), minf(1.0, float(pol["jailed"]) / pop * 1.0e5 / 30.0))
		fr["r_expel"] = maxf(float(fr["r_expel"]), minf(1.0, float(pol["expelled"]) / pop * 1.0e5 / 20.0))
		fr["p_enrich"] = maxf(float(fr["p_enrich"]), minf(1.0, float(pol["enriched"]) / maxf(float(g.c["gdp_pc"]) * pop, 1.0) * 60.0))
		fr["f_war"] = maxf(float(fr["f_war"]), 0.8 if not pol["wars"].is_empty() else 0.0)
		if bool(pol.get("nuked", false)):
			fr["f_nuke"] = 1.0
		if bool(pol["dictator"]):
			fr["p_term"] = 1.0
		nco = maxi(nco, 2)
	var plat: PackedFloat32Array = platform(fr, nco)
	var spend: float = minf(p.money * spend_frac, g.unit() * 40.0)
	p.money -= maxf(spend, 0.0)
	var tr: PackedFloat32Array = _traits(float(p.rep["fame"]) / 100.0, float(p.rep["trust"]) / 100.0, float(p.rep["respect"]) / 100.0, float(p.rep["infamy"]) / 100.0, p.record, float(p.age_years()), is_inc, _incumbent_perf(g) if is_inc else 0.0, spend / maxf(g.unit() * 40.0, 1.0))
	var me := {"name": p.name, "arch": "player", "arch_ru": "Вы", "plat": plat, "trait": tr, "player": true, "incumbent": is_inc, "speech": speech_text, "frame": sp["frame"], "n": nco}
	var field: Array = [me]
	var rl: Dictionary = pol.get("ruler", {})
	if not is_inc:
		var inc_arch: String = String(rl.get("arch", ""))
		if inc_arch == "" or not ARCH.has(inc_arch):
			inc_arch = String(pick_archetypes(g, 1)[0])
		var inc: Dictionary = ai_candidate(g, inc_arch, true, _incumbent_perf(g))
		if rl.has("name"):
			inc["name"] = String(rl["name"])
		field.append(inc)
		for id in pick_archetypes(g, 2, [inc_arch]):
			field.append(ai_candidate(g, String(id), false, 0.0))
	else:
		for id in pick_archetypes(g, 3):
			field.append(ai_candidate(g, String(id), false, 0.0))
	var r: Dictionary = run(g, field)
	var won: bool = int(r["winner"]) == 0
	r["won"] = won
	r["spent"] = spend
	r["understood"] = PresNet.describe(sp["frame"]) if nco > 0 else "речь не содержит программы"
	r["n_promises"] = nco
	pol["election_open"] = false
	var cs: Array = r["cands"]
	var line := ""
	for cc in cs:
		line += "%s %.0f%%, " % [String(cc["name"]), 100.0 * float(cc["share"])]
	if won:
		_win(g, is_inc)
	else:
		_lose(g, is_inc, field[int(r["winner"])])
	g.say("Итоги выборов (явка %.0f%%): %s" % [100.0 * float(r["turnout"]), line.trim_suffix(", ")], "good" if won else "bad")
	return r


static func _win(g: Sim, was_inc: bool) -> void:
	var p := g.p
	p.rep["fame"] = minf(100.0, float(p.rep["fame"]) + 10.0)
	p.power = minf(100.0, p.power + 12.0)
	if was_inc:
		var pol: Dictionary = g.pol
		pol["terms"] = int(pol["terms"]) + 1
		pol["next_election"] = 60
		pol["approval"] = minf(100.0, float(pol["approval"]) + 8.0)
		pol["legit"] = minf(100.0, float(pol["legit"]) + 12.0)
		pol["unrest"] = maxf(0.0, float(pol["unrest"]) - 5.0)
		g.say("Вы переизбраны на новый срок!", "good")
		g.w.push("%s: действующий президент переизбран." % g.cn(), true)
		News.emit(g, "election", {"scope": "national", "success": 0.9, "turnout": 55.0 + 25.0 * randf()}, {"nolog": true})
	else:
		p.office = 5
		p.note("Избран(а) главой страны.")
		g.w.push("%s: новым президентом избран(а) %s." % [g.cn(), p.name], true)
		News.emit(g, "election", {"scope": "national", "success": 0.8, "novelty": 0.6, "turnout": 55.0 + 25.0 * randf()}, {"nolog": true})
		Polity.take_office(g, "выборы")


static func _lose(g: Sim, was_inc: bool, winner: Dictionary) -> void:
	var p := g.p
	p.rep["fame"] = minf(100.0, float(p.rep["fame"]) + 3.0)
	p.power = maxf(0.0, p.power - 3.0)
	g.pol["ruler"] = {"name": winner["name"], "arch": winner["arch"], "m": g.months, "gdp": float(g.c["gdp_pc"]), "unemp": float(g.c["unemp"])}
	g.w.push("Выборы в стране %s: победил(а) %s (%s)." % [g.cn(), winner["name"], winner["arch_ru"]], true)
	News.emit(g, "election", {"who": "third", "scope": "national", "actor": News.actor_from_name(String(winner["name"])), "known": true, "turnout": 55.0 + 25.0 * randf(), "a_role": "leader", "a_fame": 60.0}, {"nolog": true})
	if was_inc:
		g.say("Вы проиграли выборы. Президентом избран(а) %s." % winner["name"], "bad")
		Polity.leave_office(g, "проиграли выборы")
		g.pol["ruler"] = {"name": winner["name"], "arch": winner["arch"], "m": g.months, "gdp": float(g.c["gdp_pc"]), "unemp": float(g.c["unemp"])}
	else:
		g.say("Вы проиграли выборы. Победил(а) %s (%s)." % [winner["name"], winner["arch_ru"]], "bad")


static func close_overlay(g: Sim) -> void:
	## игрок передумал баллотироваться
	g.pol["election_open"] = false
	if bool(g.pol.get("incumbent_run", false)) and Polity.is_pres(g):
		Polity.leave_office(g, "не стали переизбираться")
	else:
		_ai_only(g, true)
