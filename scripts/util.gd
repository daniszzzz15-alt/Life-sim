class_name U
extends RefCounted
## Мелкие помощники: случайности, форматирование. Используем глобальный randf(), чтобы QA-прогоны повторялись.


static func clean_text(t: String, max_len: int = 600, keep_nl: bool = false) -> String:
	## текст игрока попадает в журнал, итоги жизни и окна с BBCode: квадратные скобки и управляющие символы заменяем,
	## а длину ограничиваем (иначе вставленный в поле мегабайт текста подвесит нейросеть)
	var s := t.replace("[", "(").replace("]", ")").replace("\r", "")
	if not keep_nl:
		s = s.replace("\n", " ").replace("\t", " ")
	return s.strip_edges().left(max_len)


static func chance(p: float) -> bool:
	return randf() < p


static func gauss() -> float:
	var u1: float = maxf(randf(), 0.000001)
	var u2: float = randf()
	return sqrt(-2.0 * log(u1)) * cos(TAU * u2)


static func pick(a: Array) -> Variant:
	return a[randi() % a.size()]


static func wpick(d: Dictionary) -> String:
	var tot := 0.0
	for k in d:
		tot += float(d[k])
	var r := randf() * tot
	for k in d:
		r -= float(d[k])
		if r <= 0.0:
			return String(k)
	return String(d.keys()[0])


static func sig(x: float) -> float:
	return 1.0 / (1.0 + exp(-x))


static func poisson(lam: float) -> int:
	var l := exp(-lam)
	var k := 0
	var p := 1.0
	while true:
		k += 1
		p *= randf()
		if p <= l or k > 40:
			break
	return k - 1


static func money(x: float) -> String:
	var a := absf(x)
	var s := ""
	if a >= 1e12:
		s = "%.1f трлн" % (a / 1e12)
	elif a >= 1e9:
		s = "%.1f млрд" % (a / 1e9)
	elif a >= 1e6:
		s = "%.1f млн" % (a / 1e6)
	elif a >= 1e4:
		s = "%d тыс" % int(a / 1e3)
	else:
		s = str(int(a))
	return ("-" if x < 0.0 else "") + "$" + s


static func big(x: float) -> String:
	if x >= 1e9:
		return "%.2f млрд" % (x / 1e9)
	if x >= 1e6:
		return "%.1f млн" % (x / 1e6)
	if x >= 1e3:
		return "%.0f тыс" % (x / 1e3)
	return str(int(x))


static func cl(x: float, lo: float = 0.0, hi: float = 100.0) -> float:
	return clampf(x, lo, hi)
