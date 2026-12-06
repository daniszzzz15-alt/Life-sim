class_name Polity
extends RefCounted
## Власть президента. Нейросеть PresNet превращает ваш текст (и состояние страны) в кадр из 120 чисел, а этот движок делает его правдой в стране:
##  • рычаги политики (налоги, армия, свобода слова…) за месяцы двигают ВВП, продолжительность жизни, убийства, безработицу, коррупцию;
##  • законы про группы людей (комендантский час, запреты, аресты, депортации, расстрелы) действуют каждый месяц на настоящую долю
##    населения (по возрасту, полу и т.д.): нарушителей ловят и наказывают, пострадать могут и ваши родные и друзья;
##  • внешняя политика (войны, ядерные удары, санкции, союзы) — в scripts/foreign.gd;
##  • личная власть (обогащение, помилование, отставка, отмена выборов, референдум, устранение человека);
##  • одобрение, недовольство, армия и элиты; при провале — переворот.
## Состояние хранится в g.pol (простые типы — сохраняется вместе с жизнью).

const LEVERS := ["tax_income", "tax_business", "sp_health", "sp_edu", "sp_police", "sp_mil", "sp_welfare", "sp_infra", "sp_env", "nationalize", "trade_open", "press_free", "assembly_free",
	"surveillance", "repression", "democracy", "border_open", "punishment_harsh", "drugs_lib", "guns_lib", "religion_state", "social_lib", "anticorruption", "conscription", "labor_rights",
	"health_mandate", "env_reg", "propaganda", "money_print", "bureaucracy", "edu_control"]
# 33 новых рычага версии 3 (нейросеть выдаёт их вместе с базовыми 31; избиратели по-прежнему оценивают только базовые 31)
const LEVERS_X := ["tax_consumption", "tax_property", "tax_carbon", "interest_rate", "price_control", "capital_control", "subsidy_business", "sp_agri", "sp_science", "sp_housing",
	"sp_transport", "sp_culture", "energy_green", "energy_fossil", "pension_age", "school_years", "uni_free", "health_universal", "family_policy", "work_week", "unemp_benefit",
	"data_privacy", "ai_reg", "sin_tax", "citizenship", "decentralize", "courts_indep", "term_limits", "police_reform", "arms_export", "tax_enforcement", "digital_gov", "emergency_prep"]
const RSET := ["r_curfew", "r_ban", "r_force", "r_confiscate", "r_expel", "r_detain", "r_kill", "r_benefit"]
const PSET := ["pen_fine", "pen_prison", "pen_corporal", "pen_death"]
const GSET := ["g_children", "g_teens", "g_youth", "g_adults", "g_elderly", "g_women", "g_men", "g_ethnic", "g_religious", "g_opposition", "g_media", "g_rich", "g_poor", "g_migrants",
	"g_criminals", "g_security", "g_officials", "g_workers", "g_sick", "g_everyone"]
const AGE_G := {"g_children": [0, 13], "g_teens": [14, 17], "g_youth": [18, 29], "g_adults": [30, 59], "g_elderly": [60, 100]}
const RU_R := {"r_curfew": "комендантский час", "r_ban": "запрет", "r_force": "принуждение", "r_confiscate": "изъятие имущества", "r_expel": "депортация", "r_detain": "аресты", "r_kill": "уничтожение", "r_benefit": "льготы"}

# эффект рычага +1: [ВВП %/год, продолжительность жизни лет/год, убийства (лог), безработица (лог), заключённые (лог), индекс коррупции пунктов/год, одобрение (цель, пункты), недовольство/мес]
const EFF := {
	"tax_income": [-1.0, 0.0, 0.0, 0.05, 0.0, 0.0, -1.5, 0.5], "tax_business": [-1.4, 0.0, 0.0, 0.10, 0.0, 0.0, 0.0, 0.1], "sp_health": [-0.1, 0.30, 0.0, 0.0, 0.0, 0.0, 0.9, -0.2],
	"sp_edu": [0.35, 0.06, -0.05, -0.05, 0.0, 0.5, 0.5, -0.1], "sp_police": [-0.15, 0.0, -0.30, 0.0, 0.30, 0.0, -0.1, 0.0], "sp_mil": [-0.6, -0.03, 0.0, -0.05, 0.0, 0.0, 0.1, 0.0],
	"sp_welfare": [-0.4, 0.08, -0.15, -0.10, -0.1, 0.0, 1.3, -0.5], "sp_infra": [1.2, 0.02, 0.0, -0.15, 0.0, 0.0, 0.6, -0.1], "sp_env": [-0.3, 0.08, 0.0, 0.0, 0.0, 0.0, 0.1, 0.0],
	"nationalize": [-1.3, 0.0, 0.0, -0.05, 0.0, -2.0, -0.4, 0.1], "trade_open": [1.4, 0.03, 0.0, -0.05, 0.0, 0.0, 0.2, 0.0], "press_free": [0.3, 0.0, 0.0, 0.0, 0.0, 2.0, 0.3, 0.2],
	"assembly_free": [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.3, 0.5], "surveillance": [-0.3, 0.0, -0.18, 0.0, 0.15, 0.0, -0.6, -0.2], "repression": [-0.7, -0.08, -0.05, 0.0, 0.5, -3.0, -1.4, -0.8],
	"democracy": [0.3, 0.0, 0.0, 0.0, 0.0, 1.5, 0.5, 0.3], "border_open": [0.5, 0.0, 0.03, -0.03, 0.0, 0.0, -0.3, 0.1], "punishment_harsh": [0.0, 0.0, -0.10, 0.0, 0.6, 0.0, -0.2, 0.1],
	"drugs_lib": [-0.1, -0.04, 0.05, 0.0, -0.5, 0.0, 0.1, 0.0], "guns_lib": [0.0, -0.02, 0.20, 0.0, 0.0, 0.0, 0.0, 0.0], "religion_state": [-0.25, 0.0, 0.0, 0.0, 0.0, -0.5, -0.1, 0.1],
	"social_lib": [0.2, 0.0, 0.0, 0.0, 0.0, 0.0, 0.1, 0.1], "anticorruption": [0.7, 0.02, -0.05, 0.0, 0.15, 3.0, 0.6, -0.1], "conscription": [-0.9, -0.05, 0.0, -0.20, 0.0, 0.0, -0.8, 0.4],
	"labor_rights": [-0.25, 0.02, 0.0, 0.10, 0.0, 0.0, 0.6, -0.1], "health_mandate": [-0.5, 0.12, 0.0, 0.05, 0.0, 0.0, -0.3, 0.3], "env_reg": [-0.35, 0.06, 0.0, 0.03, 0.0, 0.0, -0.05, 0.0],
	"propaganda": [-0.2, 0.0, 0.0, 0.0, 0.0, -1.0, 0.5, -0.2], "money_print": [1.2, 0.0, 0.0, -0.08, 0.0, -2.0, 0.4, 0.0], "bureaucracy": [-0.5, 0.0, 0.0, -0.05, 0.0, -2.0, -0.1, 0.0],
	"edu_control": [-0.4, 0.0, 0.0, 0.0, 0.0, -1.0, -0.2, -0.1],
	# версия 3: [ВВП, жизнь, убийства, безработица, заключённые, коррупция, одобрение, недовольство]
	"tax_consumption": [-0.5, 0.0, 0.0, 0.02, 0.0, 0.0, -1.0, 0.3], "tax_property": [-0.3, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.1], "tax_carbon": [-0.3, 0.05, 0.0, 0.0, 0.0, 0.0, -0.4, 0.15],
	"interest_rate": [-0.9, 0.0, 0.0, 0.06, 0.0, 0.0, -0.3, 0.1], "price_control": [-0.6, 0.0, 0.0, 0.02, 0.0, 0.0, 0.8, -0.3], "capital_control": [-0.6, 0.0, 0.0, 0.0, 0.0, -0.5, -0.2, 0.1],
	"subsidy_business": [0.6, 0.0, 0.0, -0.10, 0.0, -1.0, 0.2, 0.0], "sp_agri": [0.2, 0.02, 0.0, -0.03, 0.0, 0.0, 0.3, -0.1], "sp_science": [0.8, 0.03, 0.0, 0.0, 0.0, 0.3, 0.1, 0.0],
	"sp_housing": [0.2, 0.02, 0.0, -0.04, 0.0, 0.0, 0.9, -0.3], "sp_transport": [0.6, 0.01, 0.0, -0.05, 0.0, 0.0, 0.4, -0.1], "sp_culture": [0.05, 0.0, -0.03, 0.0, 0.0, 0.0, 0.5, -0.2],
	"energy_green": [-0.2, 0.06, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0], "energy_fossil": [0.4, -0.05, 0.0, -0.03, 0.0, 0.0, 0.1, 0.0], "pension_age": [0.3, 0.0, 0.0, 0.02, 0.0, 0.0, -1.8, 0.6],
	"school_years": [0.15, 0.01, -0.03, 0.0, 0.0, 0.2, -0.3, 0.0], "uni_free": [0.1, 0.0, -0.02, -0.03, 0.0, 0.1, 1.0, -0.2], "health_universal": [-0.1, 0.25, 0.0, 0.0, 0.0, 0.0, 1.1, -0.3],
	"family_policy": [-0.1, 0.0, 0.0, 0.0, 0.0, 0.0, 0.6, -0.1], "work_week": [-0.3, 0.03, 0.0, 0.03, 0.0, 0.0, 0.9, -0.2], "unemp_benefit": [-0.2, 0.02, -0.08, 0.06, -0.1, 0.0, 0.7, -0.3],
	"data_privacy": [-0.1, 0.0, 0.0, 0.0, 0.0, 0.2, 0.2, -0.05], "ai_reg": [-0.3, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0], "sin_tax": [-0.1, 0.07, -0.04, 0.0, -0.05, 0.0, -0.3, 0.1],
	"citizenship": [0.3, 0.0, 0.0, -0.02, 0.0, 0.1, -0.2, 0.1], "decentralize": [0.2, 0.0, 0.0, 0.0, 0.0, 0.5, 0.2, -0.3], "courts_indep": [0.3, 0.0, -0.02, 0.0, 0.0, 1.5, 0.4, -0.2],
	"term_limits": [0.0, 0.0, 0.0, 0.0, 0.0, 1.0, 0.3, 0.0], "police_reform": [0.1, 0.0, 0.0, 0.0, -0.15, 1.0, 0.4, -0.3], "arms_export": [0.3, -0.01, 0.0, 0.0, 0.0, -0.5, -0.2, 0.0],
	"tax_enforcement": [-0.1, 0.0, 0.0, 0.0, 0.0, 1.0, -0.4, 0.15], "digital_gov": [0.5, 0.0, 0.0, 0.0, 0.0, 2.0, 0.4, -0.05], "emergency_prep": [-0.1, 0.05, 0.0, 0.0, 0.0, 0.0, 0.2, 0.0]}
# «советники»: прямая цель -> какие рычаги двигать (для голых целей вроде «сделать страну богатой»)
const GOAL_LEV := {
	"goal_gdp": {"sp_infra": 0.6, "trade_open": 0.5, "anticorruption": 0.4, "tax_business": -0.4, "sp_edu": 0.3},
	"goal_life": {"sp_health": 0.8, "env_reg": 0.3, "health_mandate": 0.2, "sp_env": 0.2, "sp_welfare": 0.3},
	"goal_crime": {"sp_police": 0.6, "punishment_harsh": 0.3, "sp_welfare": 0.3, "anticorruption": 0.3, "sp_edu": 0.2, "surveillance": 0.2},
	"goal_happy": {"sp_welfare": 0.5, "press_free": 0.3, "sp_health": 0.4, "tax_income": -0.4, "labor_rights": 0.3},
	"goal_pop": {"sp_welfare": 0.5, "sp_health": 0.3, "social_lib": -0.2},
	"goal_unemp": {"sp_infra": 0.5, "tax_business": -0.4, "money_print": 0.3, "labor_rights": -0.2, "trade_open": 0.3},
	"goal_tech": {"sp_edu": 0.6, "sp_infra": 0.7, "trade_open": 0.2, "edu_control": -0.3}}
const CONT_MARK := ["кто выйд", "кто вышел", "кто нарушит", "кто нарушает", "кто ослуш", "кто пойман", "кто посмеет", "кто не подчин", "кто появит", "кто окажет", "кто осмел", "нарушител", "нарушивш", "за нарушени", "виновн", "иначе", "в противном случае", "ослушав", "ослушник", "непослушн", "вышедш", "кто будет замечен", "кто попадет", "кто попадёт"]
const NUCLEAR := {"RUS": 5580, "USA": 5044, "CHN": 500, "FRA": 290, "GBR": 225, "IND": 172, "PAK": 170, "ISR": 90, "PRK": 50}


# ------------------------------------------------------------------ состояние
static func blank() -> Dictionary:
	return {"on": false}


static func is_pres(g: Sim) -> bool:
	return bool(g.pol.get("on", false))


static var _all_levers: Array = []


static func all_levers() -> Array:
	if _all_levers.is_empty():
		_all_levers = LEVERS.duplicate()
		_all_levers.append_array(LEVERS_X)
	return _all_levers


static func lev(g: Sim, name: String) -> float:
	return float(g.pol.get("lev", {}).get(name, 0.0))


static func take_office(g: Sim, how: String = "выборы") -> void:
	## игрок стал главой страны
	var c: Dictionary = g.c
	var iso: String = g.p.iso
	var old: Dictionary = g.pol
	g.pol = {
		"on": true, "iso": iso, "how": how, "months_in": 0, "terms": 1, "next_election": 60, "term_limit": 2 if float(c["integrity"]) > 0.5 else 0, "dictator": false,
		"approval": 55.0, "unrest": 15.0, "army": 60.0, "elite": 55.0, "legit": 70.0, "debt": 0.5, "infl": 0.0, "birth_push": 0.0,
		"lev": {}, "laws": [], "law_n": 0, "decrees": 0, "wars": {}, "allies": [], "sanc_on": [], "sanc_by": [], "sanc_m": 0, "nukes": int(NUCLEAR.get(iso, 0)), "nuke_prog": 0.0,
		"base": {"gdp_pc": float(c["gdp_pc"]), "le": float(c["le"]), "hom": float(c["hom"]), "unemp": float(c["unemp"]), "prison": float(c["prison"]), "cpi": float(c["cpi"]), "pop": float(c["pop"])},
		"killed": 0, "jailed": 0, "expelled": 0, "seized": 0.0, "war_dead": 0, "enriched": 0.0, "scandals": 0, "month_log": [], "last_report": 0, "speech": "", "election_open": false,
		"last_decree": "", "hist": []}
	if old.has("ex_terms"):
		g.pol["ex_terms"] = old["ex_terms"]
	g.say("Вы стали главой страны (%s). Теперь любое ваше решение — это политика: напишите указ, закон или приказ в поле ввода." % how, "good")
	g.w.push("Новый лидер страны %s: вы." % g.cn(), true)
	News.emit(g, "take_office", {"scope": "national", "success": 0.8, "novelty": 0.5}, {"nolog": true})


static func leave_office(g: Sim, reason: String) -> void:
	if not is_pres(g):
		return
	var pol: Dictionary = g.pol
	g.p.office = 0
	g.p.flags["ex_president"] = true
	g.p.note("Покинул(а) пост главы страны: %s." % reason)
	g.say("Вы больше не глава страны: %s." % reason, "info")
	g.pol = {"on": false, "ex": true, "last": pol.duplicate(true)}


# ------------------------------------------------------------------ демография (для законов про группы)
static func age_frac(c: Dictionary, lo: int, hi: int) -> float:
	## доля населения в возрасте lo..hi (устойчивая модель: рождаемость, продолжительность жизни, детская смертность)
	var le: float = float(c["le"])
	var cbr: float = float(c["cbr"])
	var r: float = clampf((cbr - 1000.0 / maxf(le, 40.0)) / 1000.0, -0.012, 0.04)
	var L: float = le + 6.0
	var imr: float = clampf(Data.imr_of(le), 0.0, 0.25)
	var tot := 0.0
	var part := 0.0
	for a in range(0, 101):
		var s: float = 1.0 / (1.0 + exp((float(a) - L) / 11.0))
		if a >= 1:
			s *= (1.0 - imr)
		var dens: float = exp(-r * float(a)) * s
		tot += dens
		if a >= lo and a <= hi:
			part += dens
	return part / maxf(tot, 0.000001)


static func group_frac(g: Sim, gk: String) -> float:
	var c: Dictionary = g.c
	if AGE_G.has(gk):
		return age_frac(c, int(AGE_G[gk][0]), int(AGE_G[gk][1]))
	match gk:
		"g_women", "g_men":
			return 0.5
		"g_ethnic":
			return 0.12
		"g_religious":
			return 0.25
		"g_opposition":
			return clampf(0.04 + float(g.pol.get("unrest", 15.0)) / 400.0, 0.02, 0.3)
		"g_media":
			return 0.0015
		"g_rich":
			return 0.03
		"g_poor":
			return clampf(0.12 + float(c["unemp"]) / 100.0 + 0.3 * (1.0 - float(c["wealth"])), 0.1, 0.7)
		"g_migrants":
			return clampf(0.03 + 0.04 * lev(g, "border_open"), 0.01, 0.2)
		"g_criminals":
			return clampf(float(c["prison"]) / 20000.0, 0.002, 0.03)
		"g_security":
			return 0.012
		"g_officials":
			return 0.025
		"g_workers":
			return 0.35
		"g_sick":
			return 0.08
	return 1.0


static func law_frac(g: Sim, grp: Dictionary, pr: Dictionary) -> float:
	var frac := 1.0
	var amin: int = int(pr.get("age_min", -1))
	var amax: int = int(pr.get("age_max", -1))
	if amin >= 0 or amax >= 0:
		frac = age_frac(g.c, maxi(amin, 0), amax if amax >= 0 else 100)
		if grp.has("g_women") and not grp.has("g_men"):
			frac *= 0.5
		elif grp.has("g_men") and not grp.has("g_women"):
			frac *= 0.5
		return clampf(frac, 0.0005, 1.0)
	if grp.is_empty() or grp.has("g_everyone"):
		return 1.0
	var tot := 0.0
	var best := 0.0
	for k in grp:
		var f: float = group_frac(g, String(k)) * minf(1.0, float(grp[k]) + 0.2)
		tot += f
		best = maxf(best, f)
	return clampf(minf(tot, 1.0), best, 1.0)


# ------------------------------------------------------------------ указ: текст -> нейросеть -> действие
static func ctx_state(g: Sim) -> Dictionary:
	## состояние страны для нейросети (все числа 0..1, рычаги −1..1): по нему «советники» решают, что чинить в первую очередь
	var pol: Dictionary = g.pol
	var c: Dictionary = g.c
	var war: float = 0.0
	for iso in pol.get("wars", {}):
		war = maxf(war, float(pol["wars"][iso].get("int", 0.5)))
	war = maxf(war, g.w.war_of(g.p.iso) * 0.5)
	var pan := 0.0
	for pa in g.w.active_pandemics():
		pan = maxf(pan, g.w.pandemic_i(pa, g.p.iso))
	pan = clampf(pan * 40.0, 0.0, 1.0)
	var gr: float = float(pol.get("growth", 0.0))
	var st: Dictionary = {
		"wealth": float(c["wealth"]), "unemp": clampf(float(c["unemp"]) / 25.0, 0.0, 1.0), "infl": clampf(float(pol.get("infl", 0.0)), 0.0, 1.0),
		"debt": clampf(float(pol.get("debt", 0.5)) / 2.4, 0.0, 1.0), "recession": 1.0 if gr < -0.3 else 0.0, "cycle": clampf(gr / 3.0, -1.0, 1.0),
		"approval": float(pol.get("approval", 50.0)) / 100.0, "unrest": float(pol.get("unrest", 15.0)) / 100.0, "army": float(pol.get("army", 60.0)) / 100.0,
		"elite": float(pol.get("elite", 55.0)) / 100.0, "legit": float(pol.get("legit", 60.0)) / 100.0, "press": clampf(0.5 + 0.35 * lev(g, "press_free"), 0.0, 1.0),
		"corruption": clampf(1.0 - float(c["cpi"]) / 100.0, 0.0, 1.0), "order": float(c["order"]), "crime": clampf(float(c["hom"]) / 20.0, 0.0, 1.0),
		"war": clampf(war, 0.0, 1.0), "tension": clampf(g.w.tension / 1.6, 0.0, 1.0), "pandemic": pan, "le": clampf((float(c["le"]) - 50.0) / 35.0, 0.0, 1.0),
		"tfr": clampf(float(c["cbr"]) / 40.0, 0.0, 1.0), "prison": clampf(float(c["prison"]) / 1000.0, 0.0, 1.0), "panic": clampf(pan * 0.6, 0.0, 1.0),
		"tenure": clampf(float(pol.get("months_in", 0)) / 120.0, 0.0, 1.0), "dictator": 1.0 if bool(pol.get("dictator", false)) else 0.0}
	for k in ["tax_income", "tax_business", "sp_mil", "sp_welfare", "money_print", "interest_rate", "sp_health", "anticorruption"]:
		st[k] = clampf(lev(g, k), -1.0, 1.0)
	return st


static func sync_ctx(g: Sim) -> void:
	## передаёт нейросети текущее состояние страны (перед разбором указа)
	PresNet.load_weights()
	if not is_pres(g):
		PresNet.set_ctx(PackedFloat32Array())
		return
	var st: Dictionary = ctx_state(g)
	var v := PackedFloat32Array()
	v.resize(PresNet.CC)
	for i in PresNet.CC:
		v[i] = float(st.get(String(PresNet.ctx_names[i]), 0.0))
	PresNet.set_ctx(v)


static func looks_political(text: String, g: Sim = null) -> bool:
	## отличает указ от обычного человеческого действия («съесть пиццу»): решает сама нейросеть президента
	if g != null:
		sync_ctx(g)
	var fr: Dictionary = PresNet.frame(text)
	if float(fr["coherent"]) < 0.6:
		return false
	var best := 0.0
	for nm in PresNet.NAMES:
		if nm == "magnitude" or nm == "coherent" or nm.begins_with("g_"):
			continue
		best = maxf(best, absf(float(fr[nm])))
	return best >= 0.5 and float(fr["magnitude"]) >= 0.2


static func clamp_state(pol: Dictionary) -> void:
	## события и указы двигают показатели напрямую; здесь они возвращаются в диапазон 0..100
	for k in ["approval", "unrest", "army", "elite", "legit"]:
		if pol.has(k):
			pol[k] = clampf(float(pol[k]), 0.0, 100.0)


static func decree(g: Sim, text: String) -> Dictionary:
	## -> {ok, lines: Array[String], frames: Array}
	text = U.clean_text(text, 800)
	PresNet.load_weights()
	var res := {"ok": false, "lines": [], "frames": []}
	if not is_pres(g):
		return res
	sync_ctx(g)
	var ords: Array = PresNet.orders(text, 0.5)
	if ords.is_empty():
		res["lines"] = ["Нейросеть не нашла в тексте решения государства. Напишите конкретнее: что, для кого, какое наказание."]
		return res
	var last_law: Dictionary = {}
	var laws0: int = g.pol["laws"].size()
	for fr in ords:
		_infer_ban(fr)
		var merged: Array = _continue_law(g, fr, last_law)
		if not merged.is_empty():
			res["lines"].append_array(merged)
			res["frames"].append(fr)
			continue
		var n_before: int = g.pol["laws"].size()
		var lines: Array = apply_frame(g, fr)
		if g.pol["laws"].size() > n_before:
			last_law = g.pol["laws"][g.pol["laws"].size() - 1]
		else:
			last_law = {}
		res["lines"].append_array(lines)
		res["frames"].append(fr)
	res["ok"] = true
	News.emit(g, "law" if g.pol["laws"].size() > laws0 else "decree", {"scope": "national", "sev": clampf(0.25 + 0.6 * float(ords[0]["magnitude"]), 0.1, 1.0),
		"affected": float(g.c["pop"]) * clampf(0.1 + 0.6 * float(ords[0]["magnitude"]), 0.1, 0.9), "novelty": 0.4}, {"nolog": true})
	g.pol["decrees"] = int(g.pol["decrees"]) + ords.size()
	g.pol["last_decree"] = text.substr(0, 160)
	clamp_state(g.pol)
	return res


static func _infer_ban(fr: Dictionary) -> void:
	## «запретить митинги и сажать за них»: свобода резко урезана и названо наказание — это запрет, даже если сеть не отметила r_ban
	for k in RSET:
		if float(fr[k]) >= 0.45:
			return
	var worst := 0.0
	for lv in ["assembly_free", "press_free", "labor_rights"]:
		worst = minf(worst, float(fr[lv]))
	if worst > -0.5:
		return
	for k in PSET:
		if float(fr[k]) >= 0.5:
			fr["r_ban"] = maxf(float(fr["r_ban"]), 0.6)
			return


static func _continue_law(g: Sim, fr: Dictionary, law: Dictionary) -> Array:
	## «Кому меньше 20 лет — нельзя выходить. Кто выйдет — расстрелять.»: вторая фраза — это наказание к предыдущему закону
	if law.is_empty() or not bool(law["active"]):
		return []
	var pr: Dictionary = fr["_parse"]
	if int(pr["age_min"]) >= 0 or int(pr["age_max"]) >= 0:
		return []
	for k in GSET:
		if float(fr[k]) >= 0.4:
			return []
	var low: String = PresNet.norm(String(fr["_text"]))
	var marked := false
	for mk in CONT_MARK:
		if low.contains(mk):
			marked = true
			break
	if not marked:
		for k in RSET:
			if float(fr[k]) >= 0.45:
				return []
	var added: Array = []
	for k in PSET:
		if float(fr[k]) >= 0.4:
			law["pen"][k] = float(fr[k])
			added.append(String(PresNet.LABELS[k]))
	if added.is_empty():
		return []
	var lines: Array = ["«%s»" % String(fr["_text"]).substr(0, 90)]
	lines.append("  нейросеть поняла: это наказание к закону №%d — %s" % [int(law["id"]), ", ".join(added)])
	var extra: float = 0.0
	if law["pen"].has("pen_death"):
		extra = 0.8
	elif law["pen"].has("pen_corporal"):
		extra = 0.5
	elif law["pen"].has("pen_prison"):
		extra = 0.25
	else:
		extra = 0.1
	var f: float = float(law["frac"])
	law["str"] = maxf(float(law["str"]), 0.5 + 0.5 * extra)
	var d_app: float = -minf(30.0, 40.0 * f * extra * float(law["str"]) + 6.0 * extra)
	var d_unr: float = minf(30.0, 25.0 * f * extra + 6.0 * extra)
	g.pol["approval"] = clampf(float(g.pol["approval"]) + d_app, 0.0, 100.0)
	g.pol["unrest"] = clampf(float(g.pol["unrest"]) + d_unr, 0.0, 100.0)
	_shift(g, "repression", 0.3 * extra)
	lines.append("  закон №%d теперь: %s%s" % [int(law["id"]), ", ".join(PackedStringArray(law["r"].keys().map(func(k): return String(RU_R[k])))), _law_pen_text(law).substr(_law_pen_text(law).find(";"))])
	lines.append("  реакция общества: одобрение −%.0f, недовольство +%.0f" % [-d_app, d_unr])
	return lines


static func _shift(g: Sim, name: String, d: float) -> void:
	var L: Dictionary = g.pol["lev"]
	L[name] = clampf(float(L.get(name, 0.0)) + d, -1.5, 1.5)


static func apply_frame(g: Sim, fr: Dictionary) -> Array:
	var pol: Dictionary = g.pol
	var lines: Array = []
	var pr: Dictionary = fr["_parse"]
	var mag: float = clampf(float(fr["magnitude"]), 0.05, 1.0)
	var scale := 1.0
	if float(pr["percent"]) >= 0.0:
		scale = clampf(float(pr["percent"]) / 30.0, 0.25, 2.0)
	elif float(pr["factor"]) > 0.0:
		scale = clampf(0.7 + 0.5 * log(float(pr["factor"])) / log(2.0), 0.5, 2.0)
	var txt: String = String(fr["_text"])
	lines.append("«%s»" % txt.substr(0, 160))
	var fb: String = _pen_fallback(fr)
	lines.append("  нейросеть поняла: " + PresNet.describe(fr) + fb)
	var shock_app := 0.0
	var shock_unr := 0.0
	# 1) рычаги политики
	var moved: PackedStringArray = PackedStringArray()
	for nm in all_levers():
		var v: float = float(fr[nm])
		if absf(v) >= 0.22:
			var d: float = v * 0.7 * scale
			_shift(g, nm, d)
			moved.append("%s %s%.0f%%" % [PresNet.LABELS[nm], ("+" if d > 0 else "−"), absf(d) * 100.0])
			var e: Array = EFF[nm]
			shock_app += float(e[6]) * d * 2.5
			shock_unr += maxf(0.0, -float(e[6]) * d) * 3.0
	if not moved.is_empty():
		lines.append("  курс страны: " + ", ".join(moved) + " (последствия проявятся за месяцы)")
	# 2) цели («сделать страну богатой»): советники выбирают рычаги
	for gn in GOAL_LEV:
		var gv: float = float(fr[gn])
		if absf(gv) >= 0.35:
			var parts: PackedStringArray = PackedStringArray()
			for lv in GOAL_LEV[gn]:
				var dd: float = float(GOAL_LEV[gn][lv]) * gv * 0.6
				_shift(g, String(lv), dd)
				parts.append("%s %s" % [PresNet.LABELS[lv], ("↑" if dd > 0 else "↓")])
			if gn == "goal_pop":
				pol["birth_push"] = clampf(float(pol["birth_push"]) + 0.6 * gv, -1.0, 1.0)
			lines.append("  советники взялись за цель «%s»: %s" % [String(PresNet.LABELS[gn]).replace("цель: ", ""), ", ".join(parts)])
	# 3) законы про группы людей
	var law: Dictionary = _make_law(g, fr)
	if not law.is_empty():
		var affected: int = int(float(g.c["pop"]) * float(law["frac"]))
		pol["laws"].append(law)
		lines.append("  закон №%d вступил в силу: затрагивает %s человек (%.1f%% населения)%s" % [int(law["id"]), U.big(float(affected)), 100.0 * float(law["frac"]), _law_pen_text(law)])
		shock_app += _law_approval(g, law)
		shock_unr += _law_unrest(law)
		# армия может отказаться стрелять
		if float(law["str"]) >= 0.5 and (law["pen"].has("pen_death") or law["r"].has("r_kill")) and float(pol["army"]) < 30.0 and randf() < 0.5:
			law["active"] = false
			lines.append("  ⚠ армия отказалась исполнять этот приказ: закон не работает")
			pol["army"] = float(pol["army"]) - 5.0
	# 4) внешняя политика
	lines.append_array(Foreign.apply(g, fr))
	# 5) личная власть
	lines.append_array(_personal(g, fr))
	# мгновенная реакция общества
	shock_app *= (0.6 + 0.8 * mag)
	pol["approval"] = clampf(float(pol["approval"]) + clampf(shock_app, -35.0, 25.0), 0.0, 100.0)
	pol["unrest"] = clampf(float(pol["unrest"]) + clampf(shock_unr, 0.0, 40.0), 0.0, 100.0)
	if absf(shock_app) >= 3.0 or shock_unr >= 3.0:
		lines.append("  реакция общества: одобрение %s%.0f, недовольство %s%.0f" % [("+" if shock_app >= 0 else "−"), absf(shock_app), "+", shock_unr])
	return lines


const PEN_STEMS := {
	"pen_death": ["расстрел", "казн", "убит", "убей", "застрел", "пристрел", "повес", "уничтож", "ликвидир", "смертн"],
	"pen_prison": ["тюрьм", "заключ", "посад", "арест", "срок", "лагер", "колон"],
	"pen_corporal": ["выпор", "порк", "плет", "розг", "избит", "бить", "избив", "телесн"],
	"pen_fine": ["штраф"]}


static func _pen_fallback(fr: Dictionary) -> String:
	## страховка: если сеть увидела запрет/комендантский час, но «проглотила» наказание, которое ясно названо в тексте
	var has_r := false
	for k in ["r_curfew", "r_ban", "r_force"]:
		if float(fr[k]) >= 0.45:
			has_r = true
	if not has_r:
		return ""
	for k in PSET:
		if float(fr[k]) >= 0.4:
			return ""
	var low: String = PresNet.norm(String(fr["_text"]))
	if low.contains("не расстрел") or low.contains("без казн") or low.contains("не казн") or low.contains("без наказани"):
		return ""
	for k in ["pen_death", "pen_corporal", "pen_prison", "pen_fine"]:
		for st in PEN_STEMS[k]:
			if low.contains(String(st)):
				fr[k] = 0.9
				return " (наказание «%s» взято из слов указа)" % String(PresNet.LABELS[k])
	return ""


static func _law_pen_text(law: Dictionary) -> String:
	var rs: PackedStringArray = PackedStringArray()
	for k in law["r"]:
		rs.append(String(RU_R[k]))
	var ps: PackedStringArray = PackedStringArray()
	for k in law["pen"]:
		ps.append(String(PresNet.LABELS[k]))
	var s := " — " + ", ".join(rs)
	if not ps.is_empty():
		s += "; нарушителям: " + ", ".join(ps)
	if int(law["age_min"]) >= 0 or int(law["age_max"]) >= 0:
		s += "; возраст %s–%s" % [str(maxi(int(law["age_min"]), 0)), (str(int(law["age_max"])) if int(law["age_max"]) >= 0 else "…")]
	if int(law["hour"]) >= 0:
		s += "; с %d:00" % int(law["hour"])
	return s


static func _make_law(g: Sim, fr: Dictionary) -> Dictionary:
	var rr: Dictionary = {}
	for k in RSET:
		if float(fr[k]) >= 0.45:
			rr[k] = float(fr[k])
	if rr.is_empty():
		return {}
	var pen: Dictionary = {}
	for k in PSET:
		if float(fr[k]) >= 0.4:
			pen[k] = float(fr[k])
	var grp: Dictionary = {}
	for k in GSET:
		if float(fr[k]) >= 0.4:
			grp[k] = float(fr[k])
	var pr: Dictionary = fr["_parse"]
	var pol: Dictionary = g.pol
	pol["law_n"] = int(pol["law_n"]) + 1
	var st := 0.0
	for k in rr:
		st = maxf(st, float(rr[k]))
	var yrs: float = float(pr["years"])
	return {"id": int(pol["law_n"]), "text": String(fr["_text"]).substr(0, 120), "m": g.months, "r": rr, "pen": pen, "grp": grp, "age_min": int(pr["age_min"]), "age_max": int(pr["age_max"]),
		"hour": int(pr["hour"]), "frac": law_frac(g, grp, pr), "str": st, "active": true, "until": (g.months + int(yrs * 12.0)) if (yrs > 0.0 and yrs < 60.0) else -1,
		"dead": 0, "jailed": 0, "fined": 0, "expelled": 0, "seized": 0.0, "forced": 0, "months": 0, "family": 0, "aff0": float(g.c["pop"]) * law_frac(g, grp, pr)}


static func _law_approval(g: Sim, law: Dictionary) -> float:
	var f: float = float(law["frac"])
	var s: float = float(law["str"])
	var a := 0.0
	var r: Dictionary = law["r"]
	if r.has("r_benefit"):
		a += 22.0 * f * s
	var harm := 0.0
	for k in ["r_curfew", "r_ban", "r_force", "r_confiscate", "r_expel", "r_detain", "r_kill"]:
		if r.has(k):
			harm += float(r[k]) * (1.6 if k == "r_kill" else 1.0 if k in ["r_detain", "r_expel"] else 0.6)
	var pen: float = 0.0
	if law["pen"].has("pen_death"):
		pen = 0.8
	elif law["pen"].has("pen_corporal"):
		pen = 0.5
	elif law["pen"].has("pen_prison"):
		pen = 0.25
	var base_hit: float = 14.0 * (harm + pen) * (0.35 + f)
	# часть общества поддерживает жёсткость против «чужих» (преступники, мигранты, оппозиция)
	var rival: float = 0.0
	for k in ["g_criminals", "g_migrants", "g_opposition", "g_rich", "g_officials"]:
		if law["grp"].has(k):
			rival = 0.5
	a -= base_hit * (1.0 - 0.35 * rival)
	return a


static func _law_unrest(law: Dictionary) -> float:
	var harm := 0.0
	for k in ["r_curfew", "r_ban", "r_force", "r_confiscate", "r_expel", "r_detain", "r_kill"]:
		if law["r"].has(k):
			harm += float(law["r"][k])
	return 10.0 * harm * (0.3 + float(law["frac"]))


# ------------------------------------------------------------------ личная власть
static func _personal(g: Sim, fr: Dictionary) -> Array:
	var lines: Array = []
	var pol: Dictionary = g.pol
	var p := g.p
	var pr: Dictionary = fr["_parse"]
	var c: Dictionary = g.c
	var gdp_total: float = float(c["gdp_pc"]) * float(c["pop"])
	if float(fr["p_enrich"]) >= 0.5:
		var take: float = float(pr["amount_usd"])
		if take <= 0.0:
			take = gdp_total * 0.0015 * (0.4 + float(fr["magnitude"]))
		take = minf(take, gdp_total * 0.05)
		p.money += take
		pol["enriched"] = float(pol["enriched"]) + take
		pol["debt"] = float(pol["debt"]) + take / maxf(gdp_total, 1.0)
		_shift(g, "anticorruption", -0.1)
		c["cpi"] = maxf(3.0, float(c["cpi"]) - 0.6 - 4.0 * take / maxf(gdp_total, 1.0) * 100.0)
		Data.derive(c)
		lines.append("  вы забрали себе %s из казны" % U.money(take))
		var p_exposed: float = clampf(0.12 + 0.35 * (lev(g, "press_free") + 0.5) + 0.25 * float(c["integrity"]) + 0.5 * take / maxf(gdp_total, 1.0) * 20.0, 0.05, 0.9)
		if randf() < p_exposed:
			pol["scandals"] = int(pol["scandals"]) + 1
			pol["approval"] = float(pol["approval"]) - 10.0
			pol["unrest"] = float(pol["unrest"]) + 8.0
			pol["legit"] = float(pol["legit"]) - 10.0
			p.rep["infamy"] = minf(100.0, float(p.rep["infamy"]) + 12.0)
			lines.append("  ⚠ журналисты раскрыли хищение: скандал, одобрение падает")
			g.w.push("Скандал: президент %s присвоил государственные деньги." % g.cn(), true)
			News.emit(g, "pol_scandal", {"scope": "national", "sev": 0.8, "amount": take, "success": 0.8}, {"nolog": true})
		else:
			lines.append("  (пока никто не узнал)")
	if float(fr["p_pardon"]) >= 0.5:
		var pol_pr: bool = float(fr["g_opposition"]) >= 0.5
		var crim: bool = float(fr["g_criminals"]) >= 0.4 or not pol_pr
		var rel: float = clampf(0.3 + 0.7 * float(fr["p_pardon"]), 0.1, 1.0) * (1.0 if float(fr["magnitude"]) > 0.6 else 0.3)
		if p.jail_months > 0:
			p.jail_months = 0
			p.wanted = 0.0
			lines.append("  вы помиловали и себя: вы на свободе")
		if crim:
			var out: float = float(c["prison"]) * rel
			c["prison"] = float(c["prison"]) - out
			pol["approval"] = float(pol["approval"]) - 3.0 * rel
			c["hom"] = float(c["hom"]) * (1.0 + 0.06 * rel)
			lines.append("  из тюрем вышли %s человек (на 100 тыс. стало %.0f заключённых); преступность чуть выросла" % [U.big(out * float(c["pop"]) / 100000.0), float(c["prison"])])
		if pol_pr:
			pol["unrest"] = maxf(0.0, float(pol["unrest"]) - 6.0)
			pol["approval"] = float(pol["approval"]) + 4.0
			lines.append("  политзаключённые освобождены, общество вздохнуло свободнее")
	if float(fr["p_resign"]) >= 0.6:
		lines.append("  вы объявили об отставке")
		pol["resign"] = true
	if float(fr["p_term"]) >= 0.5:
		lines.append_array(_hold_power(g, fr))
	if float(fr["p_referendum"]) >= 0.5:
		lines.append_array(_referendum(g))
	if float(fr["p_assassinate"]) >= 0.5:
		lines.append_array(_assassinate(g, fr))
	return lines


static func _hold_power(g: Sim, fr: Dictionary) -> Array:
	var pol: Dictionary = g.pol
	var lines: Array = []
	var pr: Dictionary = fr["_parse"]
	var dem: float = lev(g, "democracy") + 0.6 * float(g.c["integrity"])
	var p_ok: float = clampf(0.35 + float(pol["army"]) / 150.0 + float(pol["elite"]) / 300.0 - 0.35 * dem - 0.3 * (float(pol["unrest"]) / 100.0) + 0.2 * lev(g, "repression"), 0.05, 0.92)
	if randf() < p_ok:
		var yrs: float = float(pr["years"])
		if yrs > 0.0 and yrs < 40.0:
			pol["next_election"] = int(pol["next_election"]) + int(yrs * 12.0)
			lines.append("  ваши полномочия продлены на %d лет" % int(yrs))
		else:
			pol["dictator"] = true
			pol["term_limit"] = 0
			pol["next_election"] = 100000
			lines.append("  выборы отменены: вы правите без срока")
		_shift(g, "democracy", -0.5)
		pol["legit"] = float(pol["legit"]) - 18.0
		pol["unrest"] = float(pol["unrest"]) + 10.0
		pol["approval"] = float(pol["approval"]) - 8.0
		g.w.push("%s: президент остаётся у власти — выборы отменены или продлены." % g.cn(), true)
		News.emit(g, "term_ext", {"scope": "national", "sev": 0.8}, {"nolog": true})
	else:
		lines.append("  ⚠ попытка удержать власть провалилась: парламент, суды и улица против")
		pol["legit"] = float(pol["legit"]) - 20.0
		pol["unrest"] = float(pol["unrest"]) + 20.0
		pol["approval"] = float(pol["approval"]) - 10.0
	return lines


static func _referendum(g: Sim) -> Array:
	var pol: Dictionary = g.pol
	var yes: float = clampf(float(pol["approval"]) / 100.0 + 0.04 * U.gauss() + (0.08 if float(pol["unrest"]) < 30.0 else 0.0), 0.05, 0.97)
	if lev(g, "propaganda") > 0.5:
		yes = minf(0.97, yes + 0.1)
	var lines: Array = ["  референдум: «за» %.0f%%, «против» %.0f%%" % [yes * 100.0, (1.0 - yes) * 100.0]]
	if yes >= 0.5:
		pol["approval"] = float(pol["approval"]) + 6.0
		pol["legit"] = minf(100.0, float(pol["legit"]) + 10.0)
		pol["unrest"] = maxf(0.0, float(pol["unrest"]) - 8.0)
		lines.append("  народ поддержал ваш курс")
	else:
		var laws: Array = pol["laws"]
		for i in range(laws.size() - 1, -1, -1):
			if bool(laws[i]["active"]):
				laws[i]["active"] = false
				lines.append("  народ отверг: последний закон №%d отменён" % int(laws[i]["id"]))
				break
		pol["approval"] = float(pol["approval"]) - 3.0
	return lines


static func _assassinate(g: Sim, fr: Dictionary) -> Array:
	var pol: Dictionary = g.pol
	var c: Dictionary = g.c
	var lines: Array = []
	var who := "оппозиционера"
	if float(fr["g_media"]) >= 0.5:
		who = "журналиста"
	var succ: float = clampf(0.45 + 0.25 * float(c["order"]) + 0.12 * lev(g, "sp_police") + 0.1 * lev(g, "surveillance"), 0.2, 0.92)
	if randf() < succ:
		lines.append("  %s устранён" % who.capitalize())
		pol["unrest"] = maxf(0.0, float(pol["unrest"]) - 3.0)
		_shift(g, "repression", 0.1)
		_shift(g, "press_free", -0.1)
		var p_exposed: float = clampf(0.18 + 0.3 * (lev(g, "press_free") + 0.5) + 0.2 * float(c["integrity"]), 0.05, 0.85)
		if randf() < p_exposed:
			pol["approval"] = float(pol["approval"]) - 18.0
			pol["unrest"] = float(pol["unrest"]) + 18.0
			pol["legit"] = float(pol["legit"]) - 20.0
			g.p.rep["infamy"] = minf(100.0, float(g.p.rep["infamy"]) + 25.0)
			lines.append("  ⚠ след привёл к вам: страна возмущена")
			g.w.push("Убийство %s в стране %s связывают с президентом." % [who, g.cn()], true)
			News.emit(g, "assassination", {"scope": "national", "sev": 0.95, "victims": 1, "victim": {"female": false, "age": 45, "role": ""}}, {"nolog": true})
	else:
		lines.append("  покушение сорвалось; это стало известно")
		pol["approval"] = float(pol["approval"]) - 8.0
		pol["unrest"] = float(pol["unrest"]) + 6.0
	g.p.stats["kills"] = int(g.p.stats["kills"]) + 1
	return lines


# ------------------------------------------------------------------ ход месяца
static func month(g: Sim) -> void:
	if not is_pres(g) or g.over:
		return
	var pol: Dictionary = g.pol
	var c: Dictionary = g.c
	pol["months_in"] = int(pol["months_in"]) + 1
	clamp_state(pol)
	if g.p.jail_months > 0:
		g.p.ap = 1
	var rep: Array = []
	var dead_m := 0
	var laws: Array = pol["laws"]
	for law in laws:
		if not bool(law["active"]):
			continue
		if int(law["until"]) > 0 and g.months >= int(law["until"]):
			law["active"] = false
			rep.append("Закон №%d истёк." % int(law["id"]))
			continue
		var r: Dictionary = _enforce(g, law)
		dead_m += int(r["dead"])
		if not String(r["text"]).is_empty():
			rep.append(String(r["text"]))
	if laws.size() > 80:                 # отменённые и истёкшие законы не копим вечно (важно для долгого правления и сохранений)
		var extra: int = laws.size() - 80
		var keep: Array = []
		for lw in laws:
			if extra > 0 and not bool(lw["active"]):
				extra -= 1
				continue
			keep.append(lw)
		pol["laws"] = keep
	_economy(g, dead_m)
	rep.append_array(Foreign.month(g))
	_nuke_program(g, rep)
	_politics(g, dead_m, rep)
	# ежемесячная сводка: важное сразу, остальное раз в квартал
	var imp: bool = dead_m > 0 or rep.size() > 0
	if imp and (int(pol["months_in"]) % 3 == 0 or dead_m > 0):
		for t in rep:
			g.say(String(t), "bad" if ("расстрел" in String(t) or "погиб" in String(t) or "убит" in String(t)) else "world")
	if is_pres(g):
		clamp_state(pol)
	if bool(pol.get("resign", false)):
		leave_office(g, "отставка")
		return
	if g.over or not is_pres(g):
		return
	pol["next_election"] = int(pol["next_election"]) - 1
	if int(pol["next_election"]) <= 0:
		Elect.due(g)


# ---- исполнение законов
static func _enforce(g: Sim, law: Dictionary) -> Dictionary:
	var pol: Dictionary = g.pol
	var c: Dictionary = g.c
	var pop: float = float(c["pop"])
	var f: float = float(law["frac"])
	var aff: float = pop * f
	law["months"] = int(law["months"]) + 1
	var out := {"dead": 0, "text": ""}
	if aff < 1.0:
		return out
	var order: float = float(c["order"])
	var cap: float = clampf(0.25 + 0.5 * order + 0.12 * lev(g, "sp_police") + 0.1 * lev(g, "surveillance") + 0.1 * (float(pol["army"]) - 50.0) / 50.0, 0.1, 1.0)
	var r: Dictionary = law["r"]
	var pen: Dictionary = law["pen"]
	var s: float = float(law["str"])
	var parts: PackedStringArray = PackedStringArray()
	var dead := 0.0
	var jailed := 0.0
	var fined := 0.0
	var expelled := 0.0
	var seized := 0.0
	var forced := 0.0
	# сурово ли наказание за нарушение
	var sev: float = maxf(maxf(float(pen.get("pen_death", 0.0)), float(pen.get("pen_corporal", 0.0)) * 0.75), maxf(float(pen.get("pen_prison", 0.0)) * 0.6, float(pen.get("pen_fine", 0.0)) * 0.3))
	var rule_rate := 0.0
	if r.has("r_curfew"):
		rule_rate = 0.5 * float(r["r_curfew"])
	if r.has("r_ban"):
		rule_rate = maxf(rule_rate, 0.3 * float(r["r_ban"]))
	if r.has("r_force"):
		rule_rate = maxf(rule_rate, 0.4 * float(r["r_force"]))
	if rule_rate > 0.0:
		# доля нарушителей в месяц: без наказания ~четверть «склонных»; жёсткое наказание и сильное государство её сбивают,
		# а каждый расстрелянный пугает остальных (страх растёт с долей уже казнённых), волнения, наоборот, толкают на нарушения
		var aff0: float = maxf(float(law.get("aff0", aff)), 1.0)
		var deter: float = exp(-35.0 * float(law["dead"]) / aff0) * exp(-6.0 * float(law["jailed"]) / aff0)
		var share: float = rule_rate * 0.25 * (1.0 - 0.85 * clampf(sev * cap, 0.0, 1.0)) * deter * (0.6 + float(pol["unrest"]) / 100.0)
		var viol: float = aff * clampf(share, 0.0, 0.5)
		var detect: float = clampf(0.1 + 0.6 * cap, 0.1, 0.85)
		var caught: float = viol * detect
		var tot_pen: float = float(pen.get("pen_death", 0.0)) + float(pen.get("pen_corporal", 0.0)) + float(pen.get("pen_prison", 0.0)) + float(pen.get("pen_fine", 0.0))
		if tot_pen > 0.0:
			dead += caught * float(pen.get("pen_death", 0.0)) / tot_pen
			jailed += caught * float(pen.get("pen_prison", 0.0)) / tot_pen
			fined += caught * float(pen.get("pen_fine", 0.0)) / tot_pen
			var beaten: float = caught * float(pen.get("pen_corporal", 0.0)) / tot_pen
			if beaten >= 1.0:
				parts.append("высечено/избито %s" % U.big(beaten))
		if r.has("r_force"):
			forced += aff * 0.03 * s
	if r.has("r_kill"):
		var rate: float = s * (0.01 + 0.07 * cap)
		dead += aff * rate
	if r.has("r_detain"):
		jailed += aff * float(r["r_detain"]) * (0.02 + 0.10 * cap)
	if r.has("r_expel"):
		expelled += aff * float(r["r_expel"]) * (0.03 + 0.12 * cap)
	if r.has("r_confiscate"):
		var wealth_mul := 2.5
		if law["grp"].has("g_rich"):
			wealth_mul = 40.0
		elif law["grp"].has("g_poor"):
			wealth_mul = 0.6
		seized += aff * float(c["gdp_pc"]) * wealth_mul * float(r["r_confiscate"]) * (0.04 + 0.12 * cap)
	if r.has("r_benefit"):
		var cost: float = aff * float(c["gdp_pc"]) / 12.0 * 0.25 * float(r["r_benefit"])
		pol["debt"] = float(pol["debt"]) + cost / maxf(float(c["gdp_pc"]) * pop, 1.0)
		parts.append("выплаты и льготы обошлись в %s" % U.money(cost))
	if r.has("r_curfew"):
		c["gdp_pc"] = float(c["gdp_pc"]) * (1.0 - 0.003 * f * float(r["r_curfew"]))
		c["hom"] = float(c["hom"]) * (1.0 - 0.03 * f * float(r["r_curfew"]))
	var removed: float = dead + expelled
	removed = minf(removed, aff * 0.9)
	if removed > 0.0:
		c["pop"] = maxf(1000.0, pop - removed)
		law["frac"] = clampf((aff - removed) / maxf(pop - removed, 1.0), 0.0, 1.0)
	if jailed > 0.0:
		c["prison"] = float(c["prison"]) + jailed / maxf(pop, 1.0) * 100000.0
	if seized > 0.0:
		pol["debt"] = float(pol["debt"]) - seized * 0.7 / maxf(float(c["gdp_pc"]) * pop, 1.0)
		c["gdp_pc"] = float(c["gdp_pc"]) * (1.0 - 0.6 * seized / maxf(float(c["gdp_pc"]) * pop, 1.0))
		pol["seized"] = float(pol["seized"]) + seized
		law["seized"] = float(law["seized"]) + seized
	var di: int = int(round(dead))
	if di > 0:
		parts.insert(0, "расстреляно/убито %s" % U.big(float(di)))
	if jailed >= 1.0:
		parts.append("арестовано %s" % U.big(jailed))
	if fined >= 1.0:
		parts.append("оштрафовано %s" % U.big(fined))
	if expelled >= 1.0:
		parts.append("выслано %s" % U.big(expelled))
	if seized >= 1.0:
		parts.append("изъято %s" % U.money(seized))
	if forced >= 1.0:
		parts.append("принудительно направлено %s" % U.big(forced))
	law["dead"] = int(law["dead"]) + di
	law["jailed"] = int(law["jailed"]) + int(jailed)
	law["fined"] = int(law["fined"]) + int(fined)
	law["expelled"] = int(law["expelled"]) + int(expelled)
	law["forced"] = int(law["forced"]) + int(forced)
	pol["killed"] = int(pol["killed"]) + di
	pol["jailed"] = int(pol["jailed"]) + int(jailed)
	pol["expelled"] = int(pol["expelled"]) + int(expelled)
	out["dead"] = di
	if not parts.is_empty():
		out["text"] = "Закон №%d: %s." % [int(law["id"]), ", ".join(parts)]
	_law_hits_people(g, law, cap, sev)
	return out


static func _in_group(g: Sim, law: Dictionary, n: Npc) -> bool:
	var a: float = n.age
	var amin: int = int(law["age_min"])
	var amax: int = int(law["age_max"])
	if amin >= 0 or amax >= 0:
		if a < float(maxi(amin, 0)) or a > float(amax if amax >= 0 else 200):
			return false
		var gp: Dictionary = law["grp"]
		if gp.has("g_women") and not n.female and not gp.has("g_men"):
			return false
		if gp.has("g_men") and n.female and not gp.has("g_women"):
			return false
		return true
	var grp: Dictionary = law["grp"]
	if grp.is_empty() or grp.has("g_everyone"):
		return true
	for k in grp:
		var gk := String(k)
		if AGE_G.has(gk):
			if a >= float(AGE_G[gk][0]) and a <= float(AGE_G[gk][1] + 0.99):
				return true
		elif gk == "g_women" and n.female:
			return true
		elif gk == "g_men" and not n.female:
			return true
		elif gk == "g_workers" and n.age >= 18.0 and n.age < 65.0 and n.income > 0.0:
			return true
		elif gk == "g_criminals" and (n.role == "gangster" or n.tags.has("criminal")):
			return true
		elif gk == "g_rich" and n.income > float(g.c["gdp_pc"]) * 6.0:
			return true
		elif gk == "g_poor" and n.income < float(g.c["gdp_pc"]) * 0.35:
			return true
		elif gk in ["g_ethnic", "g_religious", "g_migrants", "g_opposition", "g_media", "g_officials", "g_sick", "g_security"]:
			if n.id % 20 == (int(g.months / 7) % 20) * 0 + (int(law["id"]) * 7) % 20 and randf() < 0.5:
				return true
	return false


static func _law_hits_people(g: Sim, law: Dictionary, cap: float, sev: float) -> void:
	## законы касаются и ваших близких: родные, друзья, соседи
	var p := g.p
	var r: Dictionary = law["r"]
	var pen: Dictionary = law["pen"]
	for n in p.npcs:
		if not n.alive or n.role == "pet" or n.role == "cop":
			continue
		if not _in_group(g, law, n):
			continue
		var close: bool = n.role in ["mother", "father", "sibling", "child", "partner", "friend", "grandparent"]
		var hit := 0.0
		var verb := ""
		var kind := ""
		if r.has("r_kill"):
			var pk: float = float(r["r_kill"]) * (0.01 + 0.07 * cap)
			if randf() < pk:
				hit = 1.0
				kind = "dead"
				verb = "убит"
		if hit == 0.0 and (r.has("r_curfew") or r.has("r_ban") or r.has("r_force")):
			var rule_rate: float = 0.5 * float(r.get("r_curfew", 0.4))
			var comp: float = clampf(1.0 - 0.45 * exp(-2.2 * sev * cap), 0.2, 0.998)
			if randf() < (1.0 - comp) * rule_rate * (0.1 + 0.6 * cap):
				var tot_pen: float = float(pen.get("pen_death", 0.0)) + float(pen.get("pen_corporal", 0.0)) + float(pen.get("pen_prison", 0.0)) + float(pen.get("pen_fine", 0.0))
				if tot_pen > 0.0:
					var x: float = randf() * tot_pen
					if x < float(pen.get("pen_death", 0.0)):
						kind = "dead"
						verb = "расстрелян(а) за нарушение вашего закона"
					elif x < float(pen.get("pen_death", 0.0)) + float(pen.get("pen_prison", 0.0)):
						kind = "jail"
						verb = "арестован(а) за нарушение вашего закона"
					elif x < float(pen.get("pen_death", 0.0)) + float(pen.get("pen_prison", 0.0)) + float(pen.get("pen_corporal", 0.0)):
						kind = "beat"
						verb = "избит(а) за нарушение вашего закона"
					else:
						kind = "fine"
						verb = "оштрафован(а) за нарушение вашего закона"
		if kind == "" and r.has("r_detain") and randf() < float(r["r_detain"]) * (0.02 + 0.10 * cap):
			kind = "jail"
			verb = "арестован(а)"
		if kind == "" and r.has("r_expel") and randf() < float(r["r_expel"]) * (0.03 + 0.12 * cap):
			kind = "expel"
			verb = "выслан(а) из страны"
		if kind == "":
			continue
		if close:
			law["family"] = int(law["family"]) + 1
		match kind:
			"dead":
				n.alive = false
				g.say("По вашему закону №%d %s %s." % [int(law["id"]), n.label(), verb], "bad")
				if close:
					p.happy = maxf(0.0, p.happy - 25.0)
					p.mental = maxf(0.0, p.mental - 10.0)
					p.note("%s погиб(ла) из-за моего закона." % n.label())
			"jail":
				n.fear = minf(100.0, n.fear + 30.0)
				n.aff -= 40.0
				if not n.tags.has("jailed"):
					n.tags.append("jailed")
				g.say("По вашему закону №%d %s %s." % [int(law["id"]), n.label(), verb], "bad")
				if close:
					p.happy = maxf(0.0, p.happy - 10.0)
			"beat":
				n.fear = minf(100.0, n.fear + 25.0)
				n.aff -= 35.0
				n.hurt = minf(100.0, n.hurt + 25.0)
				g.say("По вашему закону №%d %s %s." % [int(law["id"]), n.label(), verb], "bad")
			"fine":
				n.aff -= 15.0
				g.say("По вашему закону №%d %s %s." % [int(law["id"]), n.label(), verb], "info")
			"expel":
				n.alive = false
				n.aff -= 40.0
				g.say("По вашему закону №%d %s %s — вы больше его не увидите." % [int(law["id"]), n.label(), verb], "bad")


# ---- экономика и общество
static func _sums(g: Sim) -> Array:
	var s: Array = [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
	var L: Dictionary = g.pol["lev"]
	for nm in L:
		if not EFF.has(nm):
			continue
		var v: float = float(L[nm])
		var e: Array = EFF[nm]
		for i in 8:
			s[i] = float(s[i]) + float(e[i]) * v
	return s


static func fiscal_balance(g: Sim) -> float:
	## годовой дефицит(−)/профицит(+) бюджета, % ВВП, из рычагов
	var b := 2.2 * lev(g, "tax_income") + 1.8 * lev(g, "tax_business") + 1.0 * lev(g, "nationalize")
	b -= 1.8 * lev(g, "sp_health") + 1.6 * lev(g, "sp_edu") + 1.2 * lev(g, "sp_police") + 2.2 * lev(g, "sp_mil") + 2.4 * lev(g, "sp_welfare") + 1.6 * lev(g, "sp_infra") + 0.8 * lev(g, "sp_env")
	b -= 1.0 * lev(g, "bureaucracy") + 0.8 * lev(g, "conscription") + 1.0 * lev(g, "propaganda") + 0.8 * lev(g, "money_print") * -1.0
	# версия 3: новые налоги и расходы (% ВВП в год при уровне рычага +1)
	b += 1.6 * lev(g, "tax_consumption") + 0.6 * lev(g, "tax_property") + 0.5 * lev(g, "tax_carbon") + 0.4 * lev(g, "sin_tax") + 0.9 * lev(g, "tax_enforcement")
	b += 0.8 * lev(g, "pension_age") + 0.2 * lev(g, "arms_export") + 0.3 * lev(g, "capital_control")
	b -= 1.2 * lev(g, "subsidy_business") + 0.5 * lev(g, "sp_agri") + 0.8 * lev(g, "sp_science") + 1.2 * lev(g, "sp_housing") + 1.2 * lev(g, "sp_transport") + 0.4 * lev(g, "sp_culture")
	b -= 0.7 * lev(g, "energy_green") + 0.3 * lev(g, "energy_fossil") + 0.3 * lev(g, "school_years") + 0.8 * lev(g, "uni_free") + 1.6 * lev(g, "health_universal") + 1.0 * lev(g, "family_policy")
	b -= 0.9 * lev(g, "unemp_benefit") + 0.4 * lev(g, "digital_gov") + 0.5 * lev(g, "emergency_prep") + 0.2 * lev(g, "police_reform") + 0.4 * lev(g, "price_control") + 0.3 * lev(g, "work_week")
	# высокая ставка удорожает обслуживание долга
	b -= 0.9 * lev(g, "interest_rate") * maxf(0.3, float(g.pol.get("debt", 0.5)))
	for iso in g.pol["wars"]:
		b -= 4.0 * float(g.pol["wars"][iso].get("int", 0.5))
	return b


static func _economy(g: Sim, dead_m: int) -> void:
	var pol: Dictionary = g.pol
	var c: Dictionary = g.c
	var base: Dictionary = pol["base"]
	var s: Array = _sums(g)
	var debt: float = float(pol["debt"])
	var bal: float = fiscal_balance(g)
	debt = clampf(debt - bal / 100.0 / 12.0, -0.5, 3.5)
	if bool(pol.get("sanc_m", 0) > 0):
		pol["sanc_m"] = int(pol["sanc_m"]) - 1
	var sanc: float = -1.2 if int(pol["sanc_m"]) > 0 else 0.0
	var growth: float = float(s[0]) - 1.2 * maxf(0.0, debt - 0.9) + sanc
	if lev(g, "money_print") > 0.0:
		pol["infl"] = clampf(float(pol["infl"]) + 0.02 * lev(g, "money_print"), 0.0, 1.0)
	else:
		pol["infl"] = maxf(0.0, float(pol["infl"]) - 0.01)
	growth -= 3.0 * float(pol["infl"])
	# версия 3: ключевая ставка и контроль цен гасят инфляцию, дешёвые деньги её разгоняют; ставка и налоги на потребление давят на рост уже в EFF
	var inf_d: float = -0.012 * lev(g, "interest_rate") - 0.010 * lev(g, "price_control") - 0.004 * lev(g, "tax_enforcement") + 0.003 * lev(g, "subsidy_business") + 0.003 * lev(g, "sp_housing")
	pol["infl"] = clampf(float(pol["infl"]) + inf_d, 0.0, 1.0)
	pol["growth"] = 0.8 * float(pol.get("growth", 0.0)) + 0.2 * growth
	c["gdp_pc"] = maxf(120.0, float(c["gdp_pc"]) * (1.0 + growth / 1200.0))
	c["le"] = clampf(float(c["le"]) + float(s[1]) / 12.0, 25.0, 92.0)
	var ratio: float = float(c["gdp_pc"]) / maxf(float(base["gdp_pc"]), 1.0)
	var unrest: float = float(pol["unrest"])
	var hom_t: float = float(base["hom"]) * exp(float(s[2]) + 0.6 * (unrest - 15.0) / 100.0 - 0.25 * (ratio - 1.0))
	c["hom"] = clampf(float(c["hom"]) + (hom_t - float(c["hom"])) * 0.06, 0.1, 150.0)
	var un_t: float = float(base["unemp"]) * exp(float(s[3]) - 0.8 * (ratio - 1.0))
	c["unemp"] = clampf(float(c["unemp"]) + (un_t - float(c["unemp"])) * 0.06, 0.5, 60.0)
	var pr_t: float = float(base["prison"]) * exp(float(s[4]))
	c["prison"] = clampf(float(c["prison"]) + (pr_t - float(c["prison"])) * 0.03, 5.0, 3000.0)
	c["cpi"] = clampf(float(c["cpi"]) + float(s[5]) / 12.0, 3.0, 97.0)
	# население: естественный прирост и политика рождаемости
	var nat: float = (float(c["cbr"]) - 1000.0 / maxf(float(c["le"]), 40.0)) / 1000.0
	nat += 0.004 * float(pol["birth_push"]) + 0.001 * lev(g, "sp_welfare") + 0.0025 * lev(g, "family_policy") + 0.0006 * lev(g, "sp_housing") + 0.0006 * lev(g, "work_week")
	c["pop"] = maxf(1000.0, float(c["pop"]) * (1.0 + nat / 12.0))
	Data.derive(c)
	pol["debt"] = debt
	if debt > 2.4:
		c["gdp_pc"] = float(c["gdp_pc"]) * 0.85
		pol["approval"] = float(pol["approval"]) - 15.0
		pol["debt"] = 1.2
		pol["infl"] = 0.5
		g.say("Государственный дефолт! Страна не может платить по долгам: экономика проседает.", "bad")
		g.w.push("%s объявила дефолт." % g.cn(), true)
		News.emit(g, "default", {"scope": "national", "sev": 0.9, "affected": float(g.c["pop"])}, {"nolog": true})


static func _nuke_program(g: Sim, rep: Array) -> void:
	var pol: Dictionary = g.pol
	var prog: float = float(pol["nuke_prog"])
	if prog <= 0.0 or int(pol["nukes"]) > 0:
		return
	var speed: float = 0.5 + 1.5 * float(g.c["wealth"]) + 0.5 * lev(g, "sp_infra")
	prog += speed * (1.0 + 0.5 * lev(g, "sp_mil"))
	pol["nuke_prog"] = prog
	if prog >= 100.0:
		pol["nukes"] = 8
		pol["nuke_prog"] = 100.0
		rep.append("Ядерная программа завершена: у страны появилось ядерное оружие.")
		g.w.push("%s испытала ядерное оружие. Мир обеспокоен." % g.cn(), true)
		News.emit(g, "nuke_test", {"scope": "world", "sev": 0.8}, {"nolog": true})
		g.w.tension = clampf(g.w.tension + 0.3, 0.05, 1.6)
		pol["sanc_m"] = 18
		pol["approval"] = float(pol["approval"]) + 4.0
		pol["army"] = float(pol["army"]) + 6.0


static func _politics(g: Sim, dead_m: int, rep: Array) -> void:
	var pol: Dictionary = g.pol
	var c: Dictionary = g.c
	var base: Dictionary = pol["base"]
	var s: Array = _sums(g)
	var pop: float = float(c["pop"])
	var ratio: float = float(c["gdp_pc"]) / maxf(float(base["gdp_pc"]), 1.0)
	var war: float = 0.0
	for iso in pol["wars"]:
		war = maxf(war, float(pol["wars"][iso].get("int", 0.5)))
	war = maxf(war, g.w.war_of(g.p.iso) * 0.5)
	var killshare: float = float(dead_m) / maxf(pop, 1.0) * 100000.0
	var tgt: float = 50.0 + 8.0 * float(s[6]) + 60.0 * (ratio - 1.0)
	tgt -= 1.2 * (float(c["unemp"]) - float(base["unemp"]))
	tgt -= 8.0 * (float(c["hom"]) / maxf(float(base["hom"]), 0.1) - 1.0)
	tgt += 3.0 * (float(c["le"]) - float(base["le"]))
	tgt -= 0.3 * (float(base["cpi"]) - float(c["cpi"]))
	tgt -= 25.0 * war
	tgt -= minf(35.0, killshare * 1.5)
	tgt -= 6.0 * float(pol["infl"]) * 3.0
	tgt -= 14.0 * maxf(0.0, float(pol["debt"]) - 1.2)
	if int(pol["sanc_m"]) > 0:
		tgt -= 6.0
	# страх делает опросы «довольными» только на бумаге: реальное одобрение остаётся честным
	pol["approval"] = clampf(float(pol["approval"]) + (tgt - float(pol["approval"])) * 0.15, 0.0, 100.0)
	var cap: float = clampf(0.25 + 0.5 * float(c["order"]) + 0.12 * lev(g, "sp_police") + 0.1 * lev(g, "surveillance"), 0.1, 1.0)
	var suppress: float = cap * (0.2 + 0.6 * maxf(0.0, lev(g, "repression")) + 0.3 * maxf(0.0, lev(g, "surveillance")) + 0.2 * float(pol["army"]) / 100.0)
	var unrest: float = float(pol["unrest"]) * 0.96 + maxf(0.0, 50.0 - float(pol["approval"])) * 0.07 + float(s[7]) + minf(10.0, 0.45 * pow(maxf(killshare, 0.0), 0.6)) - 1.1 * suppress
	pol["unrest"] = clampf(unrest, 0.0, 100.0)
	var army_t: float = 55.0 + 12.0 * lev(g, "sp_mil") + 5.0 * lev(g, "propaganda") + 4.0 * lev(g, "conscription") - 18.0 * war - minf(20.0, killshare * 0.6)
	if int(pol["sanc_m"]) > 0:
		army_t -= 3.0
	pol["army"] = clampf(float(pol["army"]) + (army_t - float(pol["army"])) * 0.1, 0.0, 100.0)
	var elite_t: float = 55.0 - 10.0 * (0.5 * lev(g, "tax_business") + 0.7 * lev(g, "nationalize") - 0.3 * lev(g, "bureaucracy") - 0.3 * lev(g, "sp_mil") + 0.4 * lev(g, "anticorruption")) - 20.0 * float(int(pol["seized"] > 1.0)) * 0.5
	pol["elite"] = clampf(float(pol["elite"]) + (elite_t - float(pol["elite"])) * 0.1, 0.0, 100.0)
	var leg_t: float = 40.0 + 0.4 * float(pol["approval"]) + 0.2 * float(c["integrity"]) * 100.0 - 25.0 * float(int(pol["dictator"]))
	pol["legit"] = clampf(float(pol["legit"]) + (leg_t - float(pol["legit"])) * 0.04, 0.0, 100.0)
	pol["hist"].append([g.months, snappedf(float(pol["approval"]), 0.1), snappedf(float(pol["unrest"]), 0.1), snappedf(float(c["gdp_pc"]), 1.0)])
	if pol["hist"].size() > 120:
		pol["hist"].pop_front()
	# протесты и переворот
	# закон об ограничении сроков меняет правила игры
	if lev(g, "term_limits") >= 0.6 and int(pol.get("term_limit", 0)) == 0 and not bool(pol.get("dictator", false)):
		pol["term_limit"] = 2
	elif lev(g, "term_limits") <= -0.6 and int(pol.get("term_limit", 0)) > 0:
		pol["term_limit"] = 0
	var un: float = float(pol["unrest"])
	if un > 60.0 and randf() < 0.25:
		rep.append("Массовые протесты в городах страны (недовольство %.0f%%)." % un)
		if lev(g, "repression") > 0.4 and randf() < 0.5:
			var killed: int = int(pop * 0.00002 * un / 60.0)
			c["pop"] = maxf(1000.0, float(c["pop"]) - float(killed))
			pol["killed"] = int(pol["killed"]) + killed
			rep.append("Силовики разогнали протесты: погибли %s человек." % U.big(float(killed)))
			pol["unrest"] = float(pol["unrest"]) - 8.0
			pol["approval"] = float(pol["approval"]) - 4.0
	var risk := 0.0
	if un > 62.0 and float(pol["approval"]) < 35.0:
		risk += 0.012 * (un - 60.0) / 10.0
	if float(pol["army"]) < 35.0:
		risk += 0.01 * (35.0 - float(pol["army"])) / 10.0
	if float(pol["elite"]) < 25.0:
		risk += 0.006
	if float(pol["legit"]) < 15.0:
		risk += 0.01
	risk *= clampf(1.25 - suppress, 0.3, 1.2)   # сильные силовики и полиция гасят заговоры и восстания
	if int(pol["months_in"]) > 3 and risk > 0.0 and randf() < risk * (0.4 if float(pol["army"]) > 70.0 else 1.0):
		_overthrown(g)


static func _overthrown(g: Sim) -> void:
	var pol: Dictionary = g.pol
	var p := g.p
	var civ: float = float(pol["killed"]) / maxf(float(g.c["pop"]), 1.0) * 100000.0
	var why := "народное восстание"
	if float(pol["army"]) < 35.0:
		why = "военный переворот"
	elif float(pol["elite"]) < 25.0:
		why = "заговор элит"
	elif float(pol["legit"]) < 15.0:
		why = "импичмент и уход под давлением страны"
	var r: float = randf()
	var integ: float = float(g.c["integrity"])
	var p_death: float = clampf(0.12 + 0.015 * civ + (0.12 if why == "народное восстание" else 0.0) - 0.15 * integ, 0.03, 0.65)
	g.w.push("%s: президент свергнут (%s)." % [g.cn(), why], true)
	News.emit(g, "coup", {"who": "victim", "scope": "national", "sev": 0.9, "deaths": 10.0 + 200.0 * randf(), "affected": float(g.c["pop"]) * 0.2}, {"nolog": true})
	if r < p_death:
		g.say("Вас свергли (%s) и... казнили или убили." % why, "bad")
		leave_office(g, why)
		g.die("убит(а) при свержении власти")
		return
	if r < p_death + 0.35:
		p.jail_months = 24 + randi() % 120
		p.record = minf(1.0, p.record + 0.6)
		p.money *= 0.3
		g.say("Вас свергли (%s) и отправили под суд: приговор — %d лет." % [why, p.jail_months / 12], "bad")
	else:
		p.money *= 0.6
		g.say("Вас свергли (%s). Вам удалось уйти в тень и сохранить часть денег." % why, "bad")
	p.rep["fame"] = maxf(0.0, float(p.rep["fame"]) - 10.0)
	leave_office(g, why)


# ------------------------------------------------------------------ сводка для интерфейса
static func status_lines(g: Sim) -> Array:
	var pol: Dictionary = g.pol
	clamp_state(pol)
	var c: Dictionary = g.c
	var base: Dictionary = pol["base"]
	var lines: Array = []
	var yrs_left: float = float(pol["next_election"]) / 12.0
	lines.append("Должность: глава государства (%s). В должности %d мес., срок %d%s" % [g.cn(), int(pol["months_in"]), int(pol["terms"]), (" · диктатура" if bool(pol["dictator"]) else " · выборы через %.1f г." % yrs_left)])
	lines.append("Одобрение %.0f%% · недовольство %.0f%% · армия %.0f%% · элиты %.0f%% · законность %.0f%%" % [float(pol["approval"]), float(pol["unrest"]), float(pol["army"]), float(pol["elite"]), float(pol["legit"])])
	lines.append("Население %s (%+.1f%%) · ВВП на душу $%s (%+.1f%%) · жизнь %.1f лет (%+.1f)" % [U.big(float(c["pop"])), 100.0 * (float(c["pop"]) / maxf(float(base["pop"]), 1.0) - 1.0), U.big(float(c["gdp_pc"])), 100.0 * (float(c["gdp_pc"]) / maxf(float(base["gdp_pc"]), 1.0) - 1.0), float(c["le"]), float(c["le"]) - float(base["le"])])
	lines.append("Убийства %.1f на 100 тыс. · безработица %.1f%% · заключённых %.0f на 100 тыс. · коррупция (индекс чистоты) %.0f · госдолг %.0f%% ВВП" % [float(c["hom"]), float(c["unemp"]), float(c["prison"]), float(c["cpi"]), 100.0 * float(pol["debt"])])
	lines.append("Ядерное оружие: %s · союзники: %d · санкции: %s" % [(str(int(pol["nukes"])) + " боеголовок" if int(pol["nukes"]) > 0 else ("программа %.0f%%" % float(pol["nuke_prog"]) if float(pol["nuke_prog"]) > 0.0 else "нет")), pol["allies"].size(), ("против нас" if int(pol["sanc_m"]) > 0 else "нет")])
	lines.append("На вашей совести: казнено/убито %s, арестовано %s, выслано %s, изъято %s, погибло на войне %s" % [U.big(float(pol["killed"])), U.big(float(pol["jailed"])), U.big(float(pol["expelled"])), U.money(float(pol["seized"])), U.big(float(pol["war_dead"]))])
	return lines


static func law_lines(g: Sim) -> Array:
	var res: Array = []
	for law in g.pol.get("laws", []):
		var st := "действует" if bool(law["active"]) else "отменён"
		res.append("№%d [%s] %s — %s; убито %s, арестовано %s, выслано %s, близких затронуто %d" % [int(law["id"]), st, String(law["text"]).substr(0, 70), String(_law_pen_text(law)).strip_edges(), U.big(float(law["dead"])), U.big(float(law["jailed"])), U.big(float(law["expelled"])), int(law["family"])])
	return res


static func repeal(g: Sim, id: int) -> bool:
	for law in g.pol.get("laws", []):
		if int(law["id"]) == id and bool(law["active"]):
			law["active"] = false
			g.pol["approval"] = minf(100.0, float(g.pol["approval"]) + 2.0)
			g.say("Закон №%d отменён." % id, "info")
			return true
	return false
