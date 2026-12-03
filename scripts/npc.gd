class_name Npc
extends RefCounted
## Другой человек в жизни игрока. У каждого есть память отношений: симпатия, страх, уважение, доверие.

const ROLES := {"mother": "мама", "father": "папа", "sibling": "брат/сестра", "friend": "друг", "classmate": "одноклассник",
	"coworker": "коллега", "partner": "партнёр", "neighbor": "сосед", "enemy": "враг", "boss": "начальник",
	"child": "ребёнок", "cop": "полицейский", "teacher": "учитель", "stranger": "знакомый", "victim": "пострадавший",
		"pet": "питомец", "gangster": "бандит", "grandparent": "бабушка/дедушка"}

var id := 0
var name := ""
var role := "stranger"
var age := 20.0
var female := false
var aff := 0.0        # симпатия -100..100
var fear := 0.0       # страх перед игроком 0..100
var respect := 0.0    # уважение 0..100
var trust := 50.0     # доверие 0..100
var aggr := 0.3       # склонность к агрессии 0..1
var tech := 0.1       # компьютерные навыки (нужны для доксинга/хакерства)
var alive := true
var knows: Dictionary = {}   # что этот человек знает об игроке: "violence","theft","jail",...
var tags: Array = []
var income := 0.0     # доход NPC в год (USD)
var hurt := 0.0       # накопленный вред от игрока 0..100
var last_met := 0     # месяц жизни, когда игрок последний раз с ним общался


func role_ru() -> String:
	return String(ROLES.get(role, role))


func label() -> String:
	return "%s (%s)" % [name, role_ru()]


func mood_word() -> String:
	if fear > 60.0 and aff < 20.0:
		return "боится вас"
	if aff < -50.0:
		return "ненавидит вас"
	if aff < -20.0:
		return "недолюбливает"
	if aff > 60.0:
		return "очень близок"
	if aff > 25.0:
		return "тепло относится"
	return "нейтрален"
