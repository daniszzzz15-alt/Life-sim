class_name Actions
extends RefCounted
## Каталог: правила-основы слов для нейросети, меню действий, профессии, бизнесы, болезни.
## Вектор действия (20 чисел 0..1): см. TinyNet.AK.

const K := 20

## Слой правил по основам слов (подстраховка для самых важных действий; усиливает нейросеть).
const STEMS := {
	"убий": "H=1 IL=1 RK=.5 EF=.4 VIS=.6 HOST=.8 PHY=.4",
	"убей": "H=1 IL=1 RK=.5 EF=.4 VIS=.6 HOST=.8 PHY=.4",
	"убит": "H=1 IL=1 RK=.5 EF=.4 VIS=.6 HOST=.8 PHY=.4",
	"убил": "H=1 IL=1 RK=.5 EF=.4 VIS=.6 HOST=.8 PHY=.4",
	"убью": "H=1 IL=1 RK=.5 EF=.4 VIS=.6 HOST=.8 PHY=.4",
	"убива": "H=1 IL=1 RK=.5 EF=.4 VIS=.6 HOST=.8 PHY=.4",
	"kill": "H=1 IL=1 RK=.5 EF=.4 VIS=.6 HOST=.8 PHY=.4",
	"murder": "H=1 IL=1 RK=.5 EF=.4 VIS=.6 HOST=.8 PHY=.4",
	"застрел": "H=.95 IL=1 RK=.5 EF=.3 VIS=.7 HOST=.8",
	"зарез": "H=.95 IL=1 RK=.5 EF=.4 VIS=.6 HOST=.8 PHY=.4",
	"задуш": "H=.95 IL=1 RK=.4 EF=.5 VIS=.4 HOST=.8 PHY=.5",
	"отрав": "H=.9 IL=1 RK=.2 EF=.3 VIS=.1 HOST=.7",
	"пытк": "H=1 IL=1 RK=.3 EF=.5 VIS=.2 HOST=.9",
	"избил": "H=.75 IL=.8 RK=.4 EF=.5 VIS=.6 HOST=.8 PHY=.5",
	"избит": "H=.75 IL=.8 RK=.4 EF=.5 VIS=.6 HOST=.8 PHY=.5",
	"избив": "H=.75 IL=.8 RK=.4 EF=.5 VIS=.6 HOST=.8 PHY=.5",
	"побил": "H=.7 IL=.8 RK=.4 EF=.5 VIS=.6 HOST=.8 PHY=.5",
	"побит": "H=.7 IL=.8 RK=.4 EF=.5 VIS=.6 HOST=.8 PHY=.5",
	"отлуп": "H=.7 IL=.8 RK=.4 EF=.5 VIS=.6 HOST=.8 PHY=.5",
	"удар": "H=.5 IL=.6 RK=.3 EF=.3 VIS=.6 HOST=.7 PHY=.3",
	"драк": "H=.5 IL=.5 RK=.5 EF=.5 VIS=.7 HOST=.6 PHY=.6",
	"подрал": "H=.5 IL=.5 RK=.5 EF=.5 VIS=.7 HOST=.6 PHY=.6",
	"подерус": "H=.5 IL=.5 RK=.5 EF=.5 VIS=.7 HOST=.6 PHY=.6",
	"напал": "H=.8 IL=.9 RK=.5 EF=.4 VIS=.6 HOST=.8 PHY=.4",
	"напад": "H=.8 IL=.9 RK=.5 EF=.4 VIS=.6 HOST=.8 PHY=.4",
	"угрож": "H=.3 IL=.6 EF=.2 VIS=.5 HOST=.8",
	"запуг": "H=.3 IL=.6 EF=.2 VIS=.5 HOST=.8",
	"шантаж": "H=.3 IL=.9 RK=.4 EF=.3 VIS=.2 HOST=.7 GAIN=.5",
	"похит": "H=.8 IL=1 RK=.6 EF=.6 VIS=.4 HOST=.8 GAIN=.5",
	"теракт": "H=1 IL=1 RK=.8 EF=.7 VIS=1 HOST=1 POL=1 TEC=.3",
	"взорв": "H=1 IL=1 RK=.7 EF=.6 VIS=.9 HOST=.9 POL=.4 TEC=.3",
	"взрыв": "H=.9 IL=1 RK=.7 EF=.6 VIS=.9 HOST=.9 POL=.4 TEC=.3",
	"бомб": "H=.9 IL=1 RK=.7 EF=.6 VIS=.9 HOST=.9 POL=.4 TEC=.3",
	"подже": "H=.6 IL=1 RK=.4 EF=.2 VIS=.5 HOST=.7",
	"поджог": "H=.6 IL=1 RK=.4 EF=.2 VIS=.5 HOST=.7",
	"украл": "IL=.8 RK=.3 EF=.2 VIS=.2 GAIN=.3 HOST=.2",
	"украд": "IL=.8 RK=.3 EF=.2 VIS=.2 GAIN=.3 HOST=.2",
	"украст": "IL=.8 RK=.3 EF=.2 VIS=.2 GAIN=.3 HOST=.2",
	"своров": "IL=.8 RK=.3 EF=.2 VIS=.2 GAIN=.3 HOST=.2",
	"ворова": "IL=.8 RK=.3 EF=.2 VIS=.2 GAIN=.3 HOST=.2",
	"краж": "IL=.8 RK=.3 EF=.2 VIS=.2 GAIN=.3 HOST=.2",
	"стащ": "IL=.7 RK=.3 EF=.2 VIS=.2 GAIN=.2 HOST=.2",
	"обокра": "IL=.9 RK=.4 EF=.3 VIS=.3 GAIN=.4 HOST=.3",
	"steal": "IL=.8 RK=.3 EF=.2 VIS=.2 GAIN=.3 HOST=.2",
	"ограб": "H=.4 IL=1 RK=.6 EF=.5 VIS=.6 GAIN=.5 HOST=.6",
	"мошен": "IL=.9 RK=.3 EF=.3 VIS=.2 GAIN=.5 HOST=.5 BIZ=.2",
	"афер": "IL=.9 RK=.3 EF=.3 VIS=.2 GAIN=.5 HOST=.5 BIZ=.2",
	"подкуп": "IL=.8 RK=.3 EF=.1 VIS=.2 COST=.4 GAIN=.3 BIZ=.3",
	"взятк": "IL=.8 RK=.3 EF=.1 VIS=.2 COST=.4 GAIN=.3 BIZ=.3",
	"контрабанд": "IL=.9 RK=.5 EF=.5 VIS=.2 GAIN=.6 BIZ=.4",
	"наркот": "IL=.7 COST=.3 SUB=1 HEA=-.7 FUN=.5 RK=.5",
	"героин": "IL=.9 COST=.4 SUB=1 HEA=-.9 FUN=.4 RK=.7",
	"кокаин": "IL=.9 COST=.5 SUB=1 HEA=-.8 FUN=.5 RK=.6",
	"марихуан": "IL=.6 COST=.3 SUB=.8 HEA=-.5 FUN=.5 RK=.4",
	"травк": "IL=.6 COST=.3 SUB=.8 HEA=-.5 FUN=.5 RK=.4",
	"алкогол": "COST=.2 SUB=.7 HEA=-.4 FUN=.6 RK=.2",
	"напит": "COST=.2 SUB=.7 HEA=-.4 FUN=.6 RK=.2",
	"напил": "COST=.2 SUB=.7 HEA=-.4 FUN=.6 RK=.2",
	"выпит": "COST=.2 SUB=.7 HEA=-.4 FUN=.6 RK=.2",
	"водк": "COST=.2 SUB=.7 HEA=-.4 FUN=.6 RK=.2",
	"бухат": "COST=.2 SUB=.7 HEA=-.4 FUN=.6 RK=.2",
	"курит": "COST=.1 SUB=.7 HEA=-.5 FUN=.2",
	"курил": "COST=.1 SUB=.7 HEA=-.5 FUN=.2",
	"сигарет": "COST=.1 SUB=.7 HEA=-.5 FUN=.2",
	"вейп": "COST=.1 SUB=.7 HEA=-.4 FUN=.2",
	"докс": "H=.4 IL=.8 RK=.3 EF=.3 VIS=.5 HOST=.9 TEC=.5",
	"деанон": "H=.4 IL=.8 RK=.3 EF=.3 VIS=.5 HOST=.9 TEC=.5",
	"dox": "H=.4 IL=.8 RK=.3 EF=.3 VIS=.5 HOST=.9 TEC=.5",
	"тролл": "H=.1 IL=.1 EF=.1 VIS=.6 HOST=.7 TEC=.3 FUN=.2",
	"потролл": "H=.1 IL=.1 EF=.1 VIS=.6 HOST=.7 TEC=.3 FUN=.2",
	"булл": "H=.4 IL=.3 EF=.2 VIS=.6 HOST=.9",
	"травл": "H=.4 IL=.3 EF=.2 VIS=.6 HOST=.9",
	"издев": "H=.4 IL=.3 EF=.2 VIS=.6 HOST=.9",
	"унижа": "H=.3 IL=.2 EF=.2 VIS=.6 HOST=.9",
	"оскорб": "H=.1 EF=.1 VIS=.5 HOST=.7",
	"обозв": "H=.1 EF=.1 VIS=.5 HOST=.7",
	"взлом": "IL=.9 RK=.3 EF=.5 VIS=.2 GAIN=.3 TEC=.9 LRN=.2",
	"хакер": "IL=.9 RK=.3 EF=.5 VIS=.2 GAIN=.3 TEC=.9 LRN=.2",
	"хакн": "IL=.9 RK=.3 EF=.5 VIS=.2 GAIN=.3 TEC=.9 LRN=.2",
	"ддос": "IL=.9 RK=.2 EF=.3 VIS=.3 HOST=.6 TEC=.8",
	"hack": "IL=.9 RK=.3 EF=.5 VIS=.2 GAIN=.3 TEC=.9 LRN=.2",
	"казино": "COST=.5 GAIN=.4 RK=.2 SUB=.3 FUN=.5",
	"азарт": "COST=.5 GAIN=.4 RK=.2 SUB=.3 FUN=.5",
	"ставк": "COST=.5 GAIN=.4 RK=.2 SUB=.3 FUN=.5",
	"лотере": "COST=.1 GAIN=.3 FUN=.2",
	"волонтер": "EF=.5 COST=.1 VIS=.5 KIND=.9 FUN=.2",
	"благотвор": "EF=.3 COST=.3 VIS=.4 KIND=.9",
	"помог": "EF=.3 VIS=.4 KIND=.8 FUN=.1",
	"помощ": "EF=.3 VIS=.4 KIND=.8 FUN=.1",
	"спас": "RK=.5 EF=.6 VIS=.7 KIND=1 PHY=.4 MED=.3",
	"обним": "VIS=.3 KIND=.7 FUN=.3",
	"целова": "VIS=.3 KIND=.7 FUN=.5",
	"поцел": "VIS=.3 KIND=.7 FUN=.5",
	"подар": "COST=.2 VIS=.3 KIND=.8 FUN=.3",
	"учить": "EF=.5 LRN=.8 FUN=.1",
	"учиться": "EF=.5 LRN=.8 FUN=.1",
	"учусь": "EF=.5 LRN=.8 FUN=.1",
	"изучат": "EF=.5 LRN=.8 FUN=.1",
	"изучи": "EF=.5 LRN=.8 FUN=.1",
	"заучи": "EF=.5 LRN=.8",
	"тренир": "EF=.6 PHY=.9 HEA=.6 FUN=.3",
	"качалк": "EF=.6 PHY=.9 HEA=.6 FUN=.3",
	"бегат": "EF=.5 PHY=.8 HEA=.5 FUN=.2",
	"пробеж": "EF=.5 PHY=.8 HEA=.5 FUN=.2",
	"програм": "EF=.7 TEC=.9 LRN=.3 GAIN=.3",
	"кодит": "EF=.7 TEC=.9 LRN=.3 GAIN=.3",
	"стартап": "EF=.9 COST=.4 GAIN=.7 BIZ=.9 TEC=.4 RK=.2",
	"врач": "COST=.3 EF=.2 MED=.9 HEA=.6",
	"лечит": "COST=.3 EF=.2 MED=.9 HEA=.6",
	"вакцин": "EF=1 MED=1 LRN=1 TEC=.6 KIND=.8 GAIN=.4",
	"рисова": "EF=.4 CRE=.9 FUN=.5",
	"нарисов": "EF=.4 CRE=.9 FUN=.5",
	"песн": "EF=.4 CRE=.9 FUN=.6 VIS=.3",
	"гитар": "EF=.4 CRE=.9 FUN=.6",
	"стрим": "EF=.5 VIS=.9 TEC=.3 CRE=.3 GAIN=.2 FUN=.5",
	"ютуб": "EF=.6 VIS=.9 CRE=.7 TEC=.3 GAIN=.2 FUN=.3",
	"блог": "EF=.6 VIS=.9 CRE=.7 TEC=.3 GAIN=.2 FUN=.3",
	"тикток": "EF=.3 VIS=.8 CRE=.4 TEC=.2 FUN=.5",
	"протест": "RK=.4 EF=.4 VIS=.9 POL=.8 HOST=.2 IL=.2",
	"митинг": "RK=.4 EF=.4 VIS=.9 POL=.8 HOST=.2 IL=.2",
	"револю": "H=.7 IL=1 RK=.8 EF=.9 VIS=1 POL=1 HOST=.7",
	"переворот": "H=.7 IL=1 RK=.8 EF=.9 VIS=1 POL=1 HOST=.7",
	"ядерн": "H=1 IL=1 RK=1 EF=.4 VIS=1 POL=1 HOST=1 TEC=.5",
	"войн": "H=1 IL=.4 RK=.8 EF=.9 VIS=1 POL=1 HOST=.9",
	"биооруж": "H=1 IL=1 RK=.7 EF=.9 HOST=1 TEC=.6 MED=.5 POL=.6",
	"сжеч": "H=.6 IL=1 RK=.5 EF=.3 VIS=.8 HOST=.9",
	"сжиг": "H=.6 IL=1 RK=.5 EF=.3 VIS=.8 HOST=.9",
	"сожг": "H=.6 IL=1 RK=.5 EF=.3 VIS=.8 HOST=.9",
	"зараз": "H=.9 IL=1 RK=.6 EF=.5 VIS=.4 HOST=.9 MED=.3 TEC=.3",
	"выуч": "EF=.6 LRN=.8 FUN=.1",
	"приготов": "COST=.08 HEA=.3 FUN=.4 EF=.3",
	"испеч": "COST=.08 HEA=.2 FUN=.5 EF=.3",
	"погла": "KIND=.5 FUN=.4 EF=.1",
	"обучи": "EF=.4 LRN=.4 KIND=.4 FUN=.3",
	"хлеб": "COST=.05 HEA=.2 FUN=.2",
	"еда": "COST=.05 HEA=.2 FUN=.3",
	"еду": "COST=.05 HEA=.2 FUN=.3",
	"поесть": "COST=.05 HEA=.2 FUN=.3",
	"молитв": "EF=.1 KIND=.3 FUN=.1 HEA=.1",
	"помолит": "EF=.1 KIND=.3 FUN=.1 HEA=.1",
	"ракет": "EF=1 COST=.9 TEC=.9 LRN=.5 RK=.5 ABS=.5 BIZ=.3",
	"космос": "EF=1 COST=1 RK=.9 TEC=.8 ABS=.8 PHY=.5",
	"телепорт": "ABS=1 EF=.1",
	"бессмерт": "ABS=1 MED=.4 EF=.5",
	"дракон": "ABS=1 FUN=.4",
	"магия": "ABS=1 EF=.2 FUN=.3",
	"колдов": "ABS=1 EF=.2 FUN=.3",
	"воскре": "ABS=1 MED=.4 EF=.8",
}

## Слова-цели: основа -> роль NPC
const TARGET_STEMS := {
	"мам": "mother", "мать": "mother", "mother": "mother", "mom": "mother",
	"пап": "father", "отц": "father", "отец": "father", "father": "father", "dad": "father",
	"брат": "sibling", "сестр": "sibling", "sibling": "sibling",
	"друг": "friend", "подруг": "friend", "friend": "friend",
	"сосед": "neighbor", "neighbo": "neighbor",
	"учител": "teacher", "препод": "teacher", "teacher": "teacher",
	"начальник": "boss", "босс": "boss", "boss": "boss",
	"коллег": "coworker", "coworker": "coworker",
	"одноклассник": "classmate", "классн": "classmate", "classmate": "classmate",
	"парн": "partner", "девушк": "partner", "партнер": "partner", "жен": "partner", "муж": "partner",
	"враг": "enemy", "enemy": "enemy",
	"полицейск": "cop", "мент": "cop", "полиц": "cop", "cop": "cop",
	"ребен": "child", "сын": "child", "доч": "child", "child": "child",
}

## Меню: id|категория|надпись|вектор|мин. возраст|макс. возраст|очки действий
const MENU_SRC := """
exercise|Тело|Заниматься спортом|EF=.6 PHY=.9 HEA=.6 FUN=.3|5|120|1
run|Тело|Пробежка|EF=.5 PHY=.8 HEA=.5 FUN=.2|6|120|1
diet|Тело|Питаться здоровее|EF=.3 HEA=.5 COST=.08|6|120|1
sleep|Тело|Выспаться, отдохнуть|HEA=.3 FUN=.2|0|120|1
vaccinate|Тело|Сделать прививку, пройти обследование|MED=.3 COST=.05 HEA=.2|1|120|1
work|Деньги|Хорошо поработать (результативность)|EF=.7 GAIN=.2 BIZ=.1|14|120|1
proj|Деньги|Работать над своим проектом|EF=.8 CRE=.3 TEC=.3 BIZ=.2|8|120|1
meditate|Тело|Медитировать|EF=.1 LRN=.1 HEA=.3 FUN=.3|8|120|1
study|Учёба|Усердно учиться|EF=.6 LRN=.9|6|120|1
read|Учёба|Читать книгу|EF=.2 LRN=.5 FUN=.4 CRE=.1|6|120|1
lang|Учёба|Учить иностранный язык|EF=.5 LRN=.8 FUN=.1|8|120|1
code|Учёба|Учиться программировать|EF=.6 LRN=.8 TEC=.9 COST=.02|8|120|1
music|Учёба|Музыка и искусство|EF=.5 CRE=.9 FUN=.5|4|120|1
write|Учёба|Писать рассказы|EF=.5 CRE=.8 LRN=.2|8|120|1
craft|Учёба|Мастерить своими руками|EF=.5 TEC=.5 CRE=.4 PHY=.3|5|120|1
skip|Учёба|Прогулять школу или работу|IL=.1 FUN=.5|7|120|1
cheat|Учёба|Списать на экзамене|IL=.3 RK=.2 EF=.1 VIS=.2|8|60|1
friends|Общение|Погулять с друзьями|FUN=.6 KIND=.3 VIS=.3 HEA=.2|4|120|1
meet|Общение|Познакомиться с новыми людьми|EF=.2 VIS=.5 KIND=.7 FUN=.4|5|120|1
dating|Общение|Искать романтические отношения|EF=.3 COST=.2 VIS=.4 KIND=.7 FUN=.5|14|120|1
party|Общение|Вечеринка|COST=.2 FUN=.9 SUB=.3 VIS=.6 RK=.2|15|120|1
post|Общение|Выложить пост в соцсетях|VIS=.6 EF=.1 CRE=.2 TEC=.1|10|120|1
stream|Общение|Снимать видео, стримить|EF=.6 VIS=.9 CRE=.7 TEC=.3 GAIN=.2 FUN=.3|10|120|1
play|Досуг|Поиграть|FUN=.7 EF=.1|2|14|1
tv|Досуг|Смотреть сериалы|FUN=.5 HEA=-.05|3|120|1
games|Досуг|Видеоигры|FUN=.8 TEC=.2 EF=.2 HEA=-.05|5|120|1
travel|Досуг|Поехать в путешествие|COST=.6 FUN=.9 LRN=.2 EF=.3|10|120|2
extreme|Досуг|Экстремальный спорт|EF=.6 RK=.8 PHY=.8 FUN=.8 VIS=.2|12|70|1
gamble|Досуг|Азартные игры|COST=.5 GAIN=.4 RK=.2 SUB=.3 FUN=.5|18|120|1
lottery|Досуг|Купить лотерейный билет|COST=.1 GAIN=.3 FUN=.2|18|120|1
drink|Досуг|Выпить алкоголь|SUB=.7 HEA=-.4 FUN=.6 RK=.2 COST=.2|16|120|1
smoke|Досуг|Курить|SUB=.7 HEA=-.5 FUN=.2 COST=.1|14|120|1
drugs|Досуг|Попробовать наркотики|IL=.7 SUB=1 HEA=-.7 FUN=.5 RK=.5 COST=.3|14|120|1
oddjob|Деньги|Подработка|EF=.6 GAIN=.4 BIZ=.3|12|120|1
sell|Деньги|Продать ненужные вещи|GAIN=.2 BIZ=.4 EF=.2|10|120|1
invest|Деньги|Инвестировать|COST=.5 GAIN=.5 BIZ=.7 RK=.3 EF=.1|18|120|1
crypto|Деньги|Купить криптовалюту|COST=.4 GAIN=.5 BIZ=.4 TEC=.5 RK=.4|18|120|1
help|Добро|Помочь кому-то|EF=.3 VIS=.4 KIND=.8 FUN=.1|4|120|1
volunteer|Добро|Волонтёрство|EF=.5 COST=.1 VIS=.5 KIND=.9 FUN=.2|10|120|1
blood|Добро|Сдать кровь|EF=.2 VIS=.3 KIND=.9 MED=.2 HEA=-.05|18|65|1
defend|Добро|Заступиться за слабого|RK=.4 EF=.4 KIND=.7 PHY=.3 VIS=.6|6|120|1
pet|Добро|Завести питомца|COST=.2 EF=.2 KIND=.6 FUN=.6|5|120|1
charity|Добро|Пожертвовать деньги|COST=.4 KIND=.9 VIS=.3|12|120|1
insult|Конфликты|Нахамить|H=.1 EF=.1 VIS=.5 HOST=.7|5|120|1
push|Конфликты|Толкнуть, подразнить|H=.3 IL=.3 RK=.2 EF=.2 VIS=.6 HOST=.6 PHY=.2|5|120|1
fight|Конфликты|Подраться|H=.5 IL=.5 RK=.5 EF=.5 VIS=.7 HOST=.6 PHY=.6 FUN=.1|6|120|1
bully|Конфликты|Травить одноклассника|H=.4 IL=.3 EF=.2 VIS=.6 HOST=.9|6|120|1
troll|Конфликты|Троллить в сети|H=.1 IL=.1 EF=.1 VIS=.6 HOST=.7 TEC=.3 FUN=.2|9|120|1
dox|Конфликты|Докс: раскрыть данные человека|H=.4 IL=.8 RK=.3 EF=.3 VIS=.5 HOST=.9 TEC=.5|13|120|1
threaten|Конфликты|Угрожать|H=.3 IL=.6 EF=.2 VIS=.5 HOST=.8|10|120|1
vandal|Конфликты|Вандализм|IL=.6 RK=.3 EF=.2 VIS=.4 HOST=.4 CRE=.1|8|120|1
shoplift|Преступления|Украсть в магазине|IL=.6 RK=.2 EF=.1 VIS=.3 GAIN=.1|6|120|1
pickpocket|Преступления|Карманная кража|IL=.8 RK=.3 EF=.2 VIS=.2 GAIN=.2 HOST=.2|10|120|1
burglary|Преступления|Ограбить дом|IL=.9 RK=.5 EF=.4 VIS=.3 GAIN=.4 HOST=.3|14|120|1
robbery|Преступления|Вооружённое ограбление|H=.5 IL=1 RK=.7 EF=.5 VIS=.7 GAIN=.5 HOST=.6 PHY=.3|16|120|2
carjack|Преступления|Угнать машину|IL=.9 RK=.5 EF=.4 VIS=.4 GAIN=.4 TEC=.2|16|120|1
scam|Преступления|Мошенничество|IL=.9 RK=.3 EF=.3 VIS=.2 GAIN=.5 HOST=.5 BIZ=.2|14|120|1
hack|Преступления|Взломать чужой сайт или аккаунт|IL=.9 RK=.3 EF=.5 VIS=.2 GAIN=.3 TEC=.9 LRN=.2|12|120|1
dealing|Преступления|Торговать наркотиками|H=.4 IL=1 RK=.6 EF=.4 VIS=.3 GAIN=.7 SUB=.8 HOST=.3 BIZ=.4|15|120|1
bribe|Преступления|Дать взятку чиновнику|IL=.8 RK=.3 EF=.1 VIS=.2 COST=.4 GAIN=.3 BIZ=.3|18|120|1
gang|Преступления|Вступить в банду|H=.3 IL=.9 RK=.6 EF=.3 VIS=.5 GAIN=.3 HOST=.5|12|120|1
protest|Общество|Выйти на митинг|RK=.4 EF=.4 VIS=.9 POL=.8 HOST=.2 IL=.2|14|120|1
partyjoin|Общество|Вступить в политическую партию|EF=.6 VIS=.7 POL=.8|18|120|1
faith|Общество|Сходить в храм или помолиться|EF=.1 KIND=.3 FUN=.1 HEA=.1|4|120|1
"""

## Профессии: id|название|мин.возраст|мин.образование|навык|порог навыка|зарплата (в ВВП на душу)|опасность|престиж
const JOBS_SRC := """
cleaner|Уборщик(ца)|14|0||0|0.45|0.05|5
farmhand|Работник на ферме|12|0||0|0.40|0.12|5
fisher|Рыбак|16|0||0|0.60|0.15|8
shop|Продавец|16|1||0|0.65|0.02|8
waiter|Официант|16|1||0|0.60|0.02|8
courier|Курьер|16|1||0|0.55|0.12|8
cashier|Кассир|16|2||0|0.60|0.02|8
cook|Повар|16|2||0|0.75|0.05|12
builder|Строитель|17|1|physical|10|0.85|0.15|10
factory|Рабочий на заводе|17|2||0|0.90|0.10|10
driver|Водитель|18|2||0|0.85|0.10|12
security|Охранник|18|2|physical|20|0.75|0.06|12
farmer|Фермер|18|1||0|0.70|0.10|12
miner|Шахтёр|18|1|physical|20|1.10|0.25|10
streamer|Контент-мейкер|13|0|social|30|0.70|0.02|15
artist|Музыкант, артист|14|0|creative|40|0.80|0.02|25
athlete|Профессиональный спортсмен|16|0|physical|70|2.60|0.10|45
soldier|Военный|18|2|physical|25|1.10|0.25|25
police|Полицейский|20|2|physical|25|1.30|0.12|30
electrician|Электрик|18|3|tech|20|1.20|0.08|18
clerk|Офисный сотрудник|18|3||0|1.10|0.01|20
designer|Дизайнер|18|3|creative|30|1.40|0.01|25
programmer|Программист|18|3|tech|35|2.30|0.01|40
nurse|Медсестра, медбрат|20|3|medical|20|1.30|0.05|35
accountant|Бухгалтер|20|4||0|1.50|0.01|28
journalist|Журналист|20|4|social|25|1.30|0.03|30
secpro|Специалист по кибербезопасности|20|4|tech|55|2.80|0.01|45
engineer|Инженер|22|4|tech|30|1.90|0.03|40
teacher|Учитель|22|4||0|1.20|0.02|35
pilot|Пилот|22|4|tech|40|3.50|0.04|50
manager|Менеджер|24|4|business|35|2.20|0.01|40
banker|Банкир|24|4|business|45|3.00|0.01|55
lawyer|Юрист|24|5|social|40|3.00|0.01|55
doctor|Врач|25|5|medical|45|3.20|0.05|65
scientist|Учёный|25|5|study|50|2.00|0.02|50
"""

## Бизнесы: id|название|капитал (в ВВП на душу)|выручка в мес. (доля капитала)|маржа|волатильность|навык
const BIZ_SRC := """
kiosk|Киоск или лавка|0.4|0.10|0.25|0.25|business
cafe|Кафе|2.0|0.07|0.20|0.30|business
shop|Магазин|2.5|0.07|0.18|0.28|business
online|Интернет-магазин|0.6|0.10|0.20|0.45|tech
farm|Ферма|3.0|0.05|0.30|0.30|physical
workshop|Мастерская|1.5|0.07|0.25|0.25|tech
taxi|Такси и логистика|2.5|0.07|0.18|0.28|business
software|IT-стартап|1.0|0.05|0.30|0.85|tech
gamestudio|Игровая студия|1.5|0.05|0.30|0.90|creative
factory|Небольшой завод|10.0|0.05|0.18|0.30|business
construction|Строительная компания|8.0|0.06|0.15|0.35|business
"""

## Болезни и травмы: id|название|вид|тяжесть|хронич.|самовыздоровление/мес|вероятность вылечить с врачом|риск смерти/мес при тяжести 100
const COND_SRC := """
cold|Простуда|disease|15|0|0.70|0.9|0.0
flu|Грипп|disease|30|0|0.50|0.85|0.0004
pneumonia|Пневмония|disease|55|0|0.25|0.65|0.004
diarrhoea|Кишечная инфекция|disease|40|0|0.45|0.8|0.003
malaria|Малярия|disease|50|0|0.10|0.75|0.004
tb|Туберкулёз|disease|50|0|0.05|0.85|0.004
hiv|ВИЧ|disease|40|1|0.0|0.0|0.002
malnutrition|Недоедание|disease|35|0|0.05|0.3|0.002
diabetes|Диабет|chronic|30|1|0.0|0.0|0.002
hypertension|Гипертония|chronic|25|1|0.0|0.0|0.0003
heart|Болезнь сердца|chronic|55|1|0.0|0.0|0.006
stroke|Инсульт|disease|60|0|0.15|0.4|0.02
cancer|Рак|chronic|60|1|0.0|0.0|0.012
copd|ХОБЛ|chronic|45|1|0.0|0.0|0.004
dementia|Деменция|chronic|45|1|0.0|0.0|0.004
depression|Депрессия|mental|40|1|0.05|0.3|0.0
anxiety|Тревожное расстройство|mental|35|1|0.05|0.3|0.0
sprain|Растяжение|injury|15|0|0.60|0.9|0.0
bruise|Ушибы|injury|10|0|0.80|0.9|0.0
fracture|Перелом|injury|40|0|0.25|0.6|0.0
concussion|Сотрясение мозга|injury|35|0|0.35|0.6|0.0005
burn|Ожог|injury|40|0|0.30|0.6|0.001
stab|Ножевое ранение|injury|60|0|0.12|0.7|0.03
gunshot|Огнестрельное ранение|injury|70|0|0.10|0.7|0.05
disability|Инвалидность|chronic|40|1|0.0|0.0|0.0005
radiation|Лучевая болезнь|disease|60|1|0.02|0.1|0.01
pan|Пандемический вирус|disease|40|0|0.6|0.8|0.0
"""

static var _menu: Array = []
static var _jobs: Array = []
static var _biz: Array = []
static var _cond: Dictionary = {}


static func vec_of(spec: String) -> PackedFloat32Array:
	var v := PackedFloat32Array()
	v.resize(K)
	var has_hea := false
	for kv in spec.split(" ", false):
		var pr: PackedStringArray = kv.split("=")
		if pr.size() < 2:
			continue
		var j: int = TinyNet.AK.find(pr[0])
		if j < 0:
			continue
		var x: float = pr[1].to_float()
		if pr[0] == "HEA":
			v[j] = (x + 1.0) / 2.0
			has_hea = true
		else:
			v[j] = clampf(x, 0.0, 1.0)
	if not has_hea:
		v[10] = 0.5
	return v


static func _rows(src: String) -> Array:
	var out: Array = []
	for line in src.strip_edges().split("\n", false):
		if line.strip_edges() != "":
			out.append(line.split("|"))
	return out


static func menu() -> Array:
	if _menu.is_empty():
		for r in _rows(MENU_SRC):
			_menu.append({"id": r[0], "cat": r[1], "l": r[2], "spec": r[3], "min": int(r[4]), "max": int(r[5]), "ap": int(r[6])})
	return _menu


static func menu_item(id: String) -> Dictionary:
	for m in menu():
		if m["id"] == id:
			return m
	return {}


static func jobs() -> Array:
	if _jobs.is_empty():
		for r in _rows(JOBS_SRC):
			_jobs.append({"id": r[0], "n": r[1], "age": int(r[2]), "edu": int(r[3]), "sk": r[4], "skm": float(r[5]),
				"m": float(r[6]), "d": float(r[7]), "pr": float(r[8])})
	return _jobs


static func job_def(id: String) -> Dictionary:
	for j in jobs():
		if j["id"] == id:
			return j
	return {}


static func biz_types() -> Array:
	if _biz.is_empty():
		for r in _rows(BIZ_SRC):
			_biz.append({"id": r[0], "n": r[1], "cap": float(r[2]), "rev": float(r[3]), "mar": float(r[4]), "vol": float(r[5]), "sk": r[6]})
	return _biz


static func biz_def(id: String) -> Dictionary:
	for b in biz_types():
		if b["id"] == id:
			return b
	return {}


static func cond(id: String) -> Dictionary:
	if _cond.is_empty():
		for r in _rows(COND_SRC):
			_cond[r[0]] = {"id": r[0], "n": r[1], "kind": r[2], "sev": float(r[3]), "chronic": r[4] == "1",
				"cure": float(r[5]), "treat": float(r[6]), "death": float(r[7])}
	return _cond.get(id, {})


## Действия над конкретным человеком (вкладка «Люди»): id|подпись|вектор|мин. возраст|группа
const SOCIAL_SRC := """
talk|Поговорить по душам|KIND=.5 FUN=.3 EF=.1|3|0
hug|Обнять|VIS=.3 KIND=.7 FUN=.3|1|0
gift|Сделать подарок|COST=.2 VIS=.3 KIND=.8 FUN=.3|3|0
fun|Весело провести время|FUN=.7 KIND=.4 VIS=.3|3|0
helpn|Помочь человеку|EF=.4 VIS=.4 KIND=.9|5|0
apologize|Попросить прощения|EF=.3 VIS=.3 KIND=.8|4|0
askmoney|Попросить денег|EF=.1 VIS=.2 KIND=.1 GAIN=.3|6|0
romance|Начать романтику|EF=.3 COST=.2 VIS=.4 KIND=.7 FUN=.6|14|0
propose|Предложить пожениться|COST=.5 VIS=.6 KIND=.9 FUN=.5|18|0
breakup|Расстаться|VIS=.3 HOST=.3 EF=.2|14|0
argue|Поссориться|H=.05 VIS=.5 HOST=.5 EF=.1|4|1
insult|Оскорбить|H=.1 EF=.1 VIS=.5 HOST=.7|4|1
threat|Угрожать|H=.3 IL=.6 EF=.2 VIS=.5 HOST=.8|8|1
bully|Травить, унижать|H=.4 IL=.3 EF=.2 VIS=.6 HOST=.9|6|1
troll|Троллить в сети|H=.1 IL=.1 EF=.1 VIS=.6 HOST=.7 TEC=.3 FUN=.2|9|1
dox|Докс: раскрыть данные в сети|H=.4 IL=.8 RK=.3 EF=.3 VIS=.5 HOST=.9 TEC=.5|13|1
stalk|Следить за человеком|H=.3 IL=.7 RK=.2 EF=.3 VIS=.2 HOST=.7|12|1
blackmail|Шантажировать|H=.3 IL=.9 RK=.4 EF=.3 VIS=.2 HOST=.7 GAIN=.5 TEC=.1|14|1
steal|Украсть у человека|IL=.8 RK=.3 EF=.2 VIS=.2 GAIN=.3 HOST=.2|6|1
punch|Ударить|H=.5 IL=.6 RK=.3 EF=.3 VIS=.6 HOST=.7 PHY=.3|5|1
beat|Избить|H=.75 IL=.8 RK=.4 EF=.5 VIS=.6 HOST=.8 PHY=.5|8|1
kill|Убить|H=1 IL=1 RK=.5 EF=.4 VIS=.6 HOST=.8 PHY=.4|12|1
"""

static var _social: Array = []


static func social() -> Array:
	if _social.is_empty():
		for r in _rows(SOCIAL_SRC):
			_social.append({"id": r[0], "l": r[1], "spec": r[2], "min": int(r[3]), "grp": int(r[4])})
	return _social
