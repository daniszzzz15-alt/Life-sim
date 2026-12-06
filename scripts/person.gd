class_name Person
extends RefCounted
## Игрок: всё состояние одной жизни.

var name := ""
var female := false
var iso := ""                 # страна проживания
var born_iso := ""
var age_m := 0                # возраст в месяцах
var alive := true
var death_cause := ""
var death_year := 0
var birth_year := 0

# основные показатели 0..100
var health := 90.0
var happy := 60.0
var mental := 80.0
var smarts := 50.0
var looks := 50.0
var money := 0.0
var debt := 0.0
# гены / характер 0..100
var g_ath := 50.0
var g_charm := 50.0
var g_will := 50.0
var g_aggr := 40.0
var g_emp := 50.0
var g_health := 50.0

var skills := {"tech": 0.0, "creative": 0.0, "physical": 0.0, "business": 0.0, "social": 0.0, "study": 0.0,
	"crime": 0.0, "medical": 0.0}
var edu := 0                  # 0 нет, 1 начальное, 2 среднее, 3 колледж, 4 вуз, 5 аспирантура
var in_school := false
var job: Dictionary = {}      # {id, name, years, salary, level}
var jobless_months := 0
var family_income := 0.0      # годовой доход семьи на момент рождения (USD)
var family_q := 0.5           # квантиль семьи (0 беднейшие .. 1 богатейшие)

var conditions: Array = []    # болезни/травмы: {id,name,kind,sev,months,chronic}
var immune: Dictionary = {}   # id патогена -> 0..1
var addiction := 0.0:
	set(v):
		addiction = 0.0 if is_nan(v) else clampf(v, 0.0, 100.0)
var npcs: Array = []
var rep := {"fear": 0.0, "respect": 10.0, "trust": 50.0, "infamy": 0.0, "fame": 0.0}
var online := {"followers": 0, "privacy": 100.0, "troll": 0.0, "doxxed": 0}
var record := 0.0             # судимость 0..1 (тяжесть)
var jail_months := 0
var case: Dictionary = {}
var businesses: Array = []
var projects: Array = []
var power := 0.0
var ap := 4
var partner_id := -1
var kids := 0
var flags: Dictionary = {}
var stats: Dictionary = {"crimes": 0, "kills": 0, "arrests": 0, "fights": 0, "projects_done": 0, "countries": 1,
	"max_money": 0.0, "bullied": 0, "bullying": 0, "trolled": 0, "doxxed": 0, "jobs": 0, "diseases": 0, "lessons": 0}
var next_npc_id := 1
var chronicle: Array = []     # главные события жизни
var prof := PackedFloat32Array()   # профиль действий: скользящее среднее векторов действий (ядро «характера»)
var invested := 0.0           # деньги в инвестициях
var fit := 30.0               # физическая форма
var gpa := 60.0               # успеваемость
var stage := "baby"           # baby, kinder, school, college, uni, grad, none
var stage_left := 0           # месяцев до конца ступени
var gang := false
var wanted := 0.0             # розыск 0..1
var exp_m := 0                # стаж (мес.)
var perf := 50.0              # результативность на работе
var lang := 1.0               # знание языка страны (после эмиграции растёт)
var office := 0               # политическая должность 0..6
var party := false
var abused := 0               # месяцев жестокого обращения дома
var pan_vax := {}             # привит от пандемий
var fun_m := 0.0              # недавнее веселье
var stress := 0.0:
	set(v):
		stress = 0.0 if is_nan(v) else clampf(v, 0.0, 100.0)
var lifestyle := {"alc": 0.0, "smoke": 0.0, "drug": 0.0}
var last_text := ""


func age_years() -> int:
	return age_m / 12


func years_f() -> float:
	return float(age_m) / 12.0


func note(text: String) -> void:
	chronicle.append("%d лет: %s" % [age_years(), text])


func add_skill(k: String, v: float) -> void:
	skills[k] = clampf(float(skills[k]) + v * (1.0 - float(skills[k]) / 110.0), 0.0, 100.0)


func has_cond(id: String) -> bool:
	for c in conditions:
		if c["id"] == id:
			return true
	return false


func sev(id: String) -> float:
	for c in conditions:
		if c["id"] == id:
			return float(c["sev"])
	return 0.0


func npc_by_id(i: int) -> Npc:
	for n in npcs:
		if n.id == i:
			return n
	return null


func add_npc(n: Npc) -> Npc:
	n.id = next_npc_id
	next_npc_id += 1
	npcs.append(n)
	return n
