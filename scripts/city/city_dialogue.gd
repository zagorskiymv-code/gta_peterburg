extends Resource

@export var actions: PackedStringArray = [
	"Поздороваться", "Спросить дорогу", "Узнать последние новости", "Попросить помощи",
	"Предложить помощь", "Извиниться", "Пригрозить", "Попрощаться",
]


func reply(action: int, friendly: bool, hour: int, temperament: String, area: String, news: String) -> String:
	match action:
		0:
			if not friendly:
				return "Сударь, нам с вами говорить не о чем."
			if hour >= 19 or hour < 5:
				return "Добрый вечер. Потише, люди уже спят."
			return "Моё почтение!" if temperament == "сдержанный" else "Здравствуйте! Как нынче поживаете?"
		1:
			return "Вы сейчас здесь — %s. К Невскому держитесь широкой мостовой." % area
		2:
			return "Слыхали? %s" % news if not news.is_empty() else "На этой улице покуда тихо."
		3:
			return "Если знаете, что случилось, я вас выслушаю." if friendly else "Поищите кого-нибудь другого."
		4:
			return "Благодарствую. Осмотритесь вокруг, может, кому и нужна подмога."
		5:
			return "Бог с вами. Будем считать, что объяснились."
		6:
			return "Попрошу не шуметь." if temperament == "вспыльчивый" else "Оставьте меня в покое."
	return "Всего доброго, сударь."
