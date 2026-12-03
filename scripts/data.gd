class_name Data
extends RefCounted
## Статистика всех стран (data/countries.json) и производные величины.
## Источники и годы перечислены в data/SOURCES.md.

static var countries: Array = []
static var by_iso: Dictionary = {}
static var births_cum: Array = []   # накопленные веса рождений для выбора страны
static var births_total := 0.0
static var world_pop := 0.0
static var orig: Dictionary = {}

## Страны, где за последние годы фиксировались казни (Amnesty International; упрощённо).
const DEATH_PENALTY := ["CHN", "IRN", "SAU", "EGY", "IRQ", "SGP", "SOM", "USA", "VNM", "PRK", "YEM", "JPN", "PAK",
	"BGD", "IND", "AFG", "SYR", "BWA", "JOR", "KWT", "LBY", "MYS", "OMN", "QAT", "SDN", "SSD", "THA", "TWN", "ARE", "BHR"]
const MALARIA_SUB := ["Sub-Saharan Africa", "South-eastern Asia", "Melanesia"]
const MALARIA_ISO := ["IND", "PAK", "BGD", "BRA", "COL", "VEN", "PER", "BOL", "GUY", "SUR", "AFG", "NPL", "MMR"]
const SUPERPOWERS := ["USA", "CHN", "RUS", "IND", "GBR", "FRA", "DEU", "JPN", "PRK", "ISR", "PAK", "IRN", "TUR", "KOR"]


static func load_all() -> void:
	if not countries.is_empty():
		return
	var f := FileAccess.open("res://data/countries.json", FileAccess.READ)
	var arr: Array = JSON.parse_string(f.get_as_text())
	var cum := 0.0
	world_pop = 0.0
	for c in arr:
		var d: Dictionary = c
		derive(d)
		orig[String(d["iso"])] = {"gdp_pc": float(d["gdp_pc"]), "le": float(d["le"]), "cpi": float(d["cpi"]), "pop": float(d["pop"]), "hom": float(d["hom"]), "unemp": float(d["unemp"]), "prison": float(d["prison"])}
		d["dp"] = String(d["iso"]) in DEATH_PENALTY
		var pop: float = d["pop"]
		var births: float = pop * float(d["cbr"]) / 1000.0
		cum += births
		births_cum.append(cum)
		world_pop += pop
		countries.append(d)
		by_iso[String(d["iso"])] = d
	births_total = cum


static func reset_dynamic() -> void:
	## каждая новая жизнь начинается с реальной статистики, а не с мира после прошлой жизни
	for d in countries:
		var o: Dictionary = orig[String(d["iso"])]
		d["gdp_pc"] = o["gdp_pc"]
		d["le"] = o["le"]
		d["cpi"] = o["cpi"]
		for k in ["pop", "hom", "unemp", "prison"]:
			d[k] = o[k]
		derive(d)


static func derive(d: Dictionary) -> void:
	## производные индексы страны (пересчитываются, когда меняется ВВП)
	var gdp: float = d["gdp_pc"]
	var cpi: float = d["cpi"]
	var wealth: float = clampf((log(maxf(gdp, 300.0)) / log(10.0) - 2.4) / 2.7, 0.0, 1.0)
	var integ: float = clampf(cpi / 100.0, 0.05, 0.97)
	d["wealth"] = wealth
	d["integrity"] = integ
	d["order"] = clampf(0.12 + 0.55 * integ + 0.25 * wealth, 0.1, 0.95)
	d["health_acc"] = clampf(0.08 + 0.9 * wealth, 0.05, 1.0)
	d["price"] = clampf(gdp / 12000.0, 0.12, 3.5)
	d["harsh"] = clampf(float(d["prison"]) / 150.0, 0.3, 4.0)
	d["malaria"] = (String(d["sub"]) in MALARIA_SUB or String(d["iso"]) in MALARIA_ISO) and wealth < 0.75


static func pick_birth_country() -> Dictionary:
	var r := randf() * births_total
	var lo := 0
	var hi := countries.size() - 1
	while lo < hi:
		var mid := (lo + hi) / 2
		if float(births_cum[mid]) < r:
			lo = mid + 1
		else:
			hi = mid
	return countries[lo]


static func births_share(iso: String) -> float:
	var c: Dictionary = by_iso[iso]
	return float(c["pop"]) * float(c["cbr"]) / 1000.0 / births_total


# ---------------- смертность: Гомпертц–Мейкхем, подогнанная под ожидаемую продолжительность жизни ----------------

static func imr_of(e0: float) -> float:
	## грубая связь младенческой смертности (доля) и продолжительности жизни
	return 2.5 * exp(0.115 * (84.0 - e0)) / 1000.0


static func hazard(age_years: float, b: float, imr: float) -> float:
	return imr * 1.75 * exp(-age_years * 1.25) + 0.0003 + b * exp(0.088 * age_years)


static func hazard_inf(age_years: float, imr: float) -> float:
	return imr * 1.75 * exp(-age_years * 1.25)


static func hazard_adult(age_years: float, b: float) -> float:
	return 0.0003 + b * exp(0.088 * age_years)


static func life_exp(b: float, imr: float) -> float:
	var s := 1.0
	var e := 0.0
	for a in range(0, 121):
		var h := hazard(float(a) + 0.5, b, imr)
		var s2 := s * exp(-h)
		e += (s + s2) * 0.5
		s = s2
	return e


static var _b_cache: Dictionary = {}


static func calib_b(e0: float) -> float:
	var key := int(e0 * 10.0)
	if _b_cache.has(key):
		return _b_cache[key]
	var imr := imr_of(e0)
	var lo := 0.0000001
	var hi := 0.05
	for i in 40:
		var mid := sqrt(lo * hi)
		if life_exp(mid, imr) > e0:
			lo = mid
		else:
			hi = mid
	var res := sqrt(lo * hi)
	_b_cache[key] = res
	return res
