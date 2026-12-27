extends RefCounted
## Gesprächsinhalte für Passanten, Verkäufer und Missionskontakte.
## Alle Figuren, Namen und Texte sind fiktiv. Dialekt: Berliner Umgangssprache.
## Ein Dialog ist ein Dictionary:
##   {"speaker": String, "lines": Array[String], "choices": Array[Dictionary]}
## Eine Auswahl ist {"label": String, "action": String, "arg": Variant, "next": Dictionary}.
## "next" zeigt eine Folgeantwort; ohne "next" schließt das Fenster und "action" wird ausgeführt.

const PED_NAMES := [
	"Gerda", "Mehmet", "Sabine", "Kevin", "Lena", "Ahmet", "Jürgen",
	"Bärbel", "Oskar", "Sofia", "Tobi", "Frau Krause", "Herr Nowak", "Yasemin",
]

const CALM_LINES := [
	"Moin! Alles jut bei dir?",
	"Ick warte uff die M10, die kommt nie.",
	"Schöner Tag heute, wa?",
	"Hier riecht's nach Currywurst. Der Späti is um die Ecke.",
	"Lass mich ma durch, ick muss zur U-Bahn!",
	"Die Baustelle da vorne nervt echt.",
	"Berlin is und bleibt die beste Stadt.",
	"Ey, hast du mal Feuer?",
	"Mein Hund pinkelt schon wieder an die Laterne.",
]

const NIGHT_LINES := [
	"Um die Uhrzeit solltest du nich mehr allein sein.",
	"Die Nachtbusse fahren hier nur noch alle halbe Stunde.",
	"Pass uff, da hinten is et dunkel.",
	"Ick geh jetzt heim, bevor's wieder regnet.",
]

const ALARM_LINES := [
	"Hilfe, der Typ is gefährlich!",
	"Ruf die Polizei!",
	"Mensch, Achtung, der hat wat vor!",
]

const FLEE_LINES := [
	"Der dreht durch!",
	"Weg hier, schnell!",
	"Aaah!",
]

const WITNESS_LINES := [
	"Ick hab alles jesehen, ich ruf die 110!",
	"Die Polizei is schon unterwegs!",
]

## ctx: {"wanted": int, "hour": float, "district": String, "night": bool}
static func passant(ped_name: String, ctx: Dictionary) -> Dictionary:
	var wanted := int(ctx.get("wanted", 0))
	if wanted >= 2:
		return {
			"speaker": ped_name,
			"lines": [ALARM_LINES[randi() % ALARM_LINES.size()], "Ich will mit dem nix zu tun haben."],
			"choices": [
				{"label": "Ist schon gut, ich geh.", "action": "panic", "arg": ped_name},
				{"label": "Halt die Klappe und bleib stehen.", "action": "panic", "arg": ped_name,
					"next": {"speaker": ped_name, "lines": ["Hilfe!! Ich rufe jetzt die 110!"], "choices": [
						{"label": "Tschüss.", "action": "close"},
					]}},
			],
		}
	var greeting: String = CALM_LINES[randi() % CALM_LINES.size()]
	if bool(ctx.get("night", false)):
		greeting = NIGHT_LINES[randi() % NIGHT_LINES.size()]
	var district := String(ctx.get("district", "Berlin"))
	var reply := "Du bist hier in %s, Kumpel. Frag ma lieber bei nem Späti nach dem Weg, die kennen sich aus." % district
	var hour := float(ctx.get("hour", 12.0))
	var clock := "Es is %02d:%02d Uhr." % [int(hour), int(fmod(hour, 1.0) * 60.0)]
	return {
		"speaker": ped_name,
		"lines": [greeting],
		"choices": [
			{"label": "Wo bin ich hier eigentlich?", "action": "", "next": {
				"speaker": ped_name, "lines": [reply], "choices": [{"label": "Danke!", "action": "close"}]}},
			{"label": "Wie spät is es?", "action": "", "next": {
				"speaker": ped_name, "lines": [clock], "choices": [{"label": "Danke!", "action": "close"}]}},
			{"label": "Alles klar, tschüss.", "action": "close"},
		],
	}

## shop: {"name": String, "type": String}; scared: Verkäufer hat Angst nach Überfall
static func clerk(shop_name: String, scared: bool, speaker: String = "Verkäufer") -> Dictionary:
	if scared:
		return {
			"speaker": speaker,
			"lines": ["Bitte tu mir nix! Ick hab schon die Polizei jerufen!"],
			"choices": [
				{"label": "Beruhig dich, ich bin schon weg.", "action": "close"},
				{"label": "Gib mir einfach das Geld.", "action": "close", "next": {
					"speaker": speaker, "lines": ["Die Kasse is leer, echt! %s macht bald zu." % shop_name],
					"choices": [{"label": "Okay...", "action": "close"}]}},
			],
		}
	return {
		"speaker": speaker,
		"lines": ["Willkommen bei %s. Was darf's sein?" % shop_name],
		"choices": [
			{"label": "Ich möchte etwas kaufen.", "action": "open_shop"},
			{"label": "Wo ist hier das kalte Zeug?", "action": "", "next": {
				"speaker": speaker, "lines": ["Kühlregal hinten links. Mate ist im Angebot, aber nich für Kinder!"],
				"choices": [{"label": "Danke.", "action": "close"}]}},
			{"label": "Habt ihr Schutzwesten?", "action": "", "next": {
				"speaker": speaker, "lines": ["Hinter der Theke. Fragen Sie nich, wozu. Die sind teuer."],
				"choices": [{"label": "Alles klar.", "action": "close"}]}},
			{"label": "Schönen Tag noch.", "action": "close"},
		],
	}

## contact: {"name": String, "mission_idx": int, "title": String, "briefing": String,
##           "done": bool, "active": bool, "reward": int}
static func contact(c: Dictionary) -> Dictionary:
	var cname := String(c.get("name", "Kontakt"))
	var choices: Array[Dictionary] = []
	if bool(c.get("done", false)):
		return {
			"speaker": cname,
			"lines": ["Du hast den Job sauber erledigt. Wir sehen uns bestimmt wieder."],
			"choices": [{"label": "Bis später.", "action": "close"}],
		}
	if bool(c.get("active", false)):
		return {
			"speaker": cname,
			"lines": ["Du hast schon nen Auftrag laufen. Folg der lila Route auf der Minimap."],
			"choices": [
				{"label": "Wie war der Plan nochmal?", "action": "", "next": {
					"speaker": cname, "lines": [String(c.get("briefing", ""))],
					"choices": [{"label": "Verstanden.", "action": "close"}]}},
				{"label": "Bis später.", "action": "close"},
			],
		}
	choices.append({"label": "Auftrag annehmen: %s (%d €)" % [String(c.get("title", "Auftrag")), int(c.get("reward", 0))],
		"action": "mission", "arg": int(c.get("mission_idx", 0))})
	choices.append({"label": "Erzähl mehr darüber.", "action": "", "next": {
		"speaker": cname, "lines": [String(c.get("briefing", ""))],
		"choices": [
			{"label": "Ich mach's.", "action": "mission", "arg": int(c.get("mission_idx", 0))},
			{"label": "Vielleicht später.", "action": "close"},
		]}})
	choices.append({"label": "Nicht jetzt.", "action": "close"})
	return {
		"speaker": cname,
		"lines": ["Na, du siehst aus, als könntest du Geld gebrauchen. Hast du kurz Zeit?"],
		"choices": choices,
	}

static func witness_line() -> String:
	return WITNESS_LINES[randi() % WITNESS_LINES.size()]

static func flee_line() -> String:
	return FLEE_LINES[randi() % FLEE_LINES.size()]

static func alarm_line() -> String:
	return ALARM_LINES[randi() % ALARM_LINES.size()]

static func calm_line() -> String:
	return CALM_LINES[randi() % CALM_LINES.size()]

static func night_line() -> String:
	return NIGHT_LINES[randi() % NIGHT_LINES.size()]

## Schwarzmarkt am Leopoldplatz (fiktiv): kauft Diebesgut aus Taschendiebstählen.
## ctx: {"have": int, "price": int, "cash": int}
static func market(ctx: Dictionary) -> Dictionary:
	var have := int(ctx.get("have", 0))
	var price := int(ctx.get("price", 150))
	var speaker := "Händler 'Kiste'"
	var choices: Array[Dictionary] = []
	var pistol_price := int(ctx.get("pistol_price", 1100))
	var note := String(ctx.get("note", ""))
	if not bool(ctx.get("has_pistol", false)):
		choices.append({"label": "Pistole kaufen (%d €, Fiktiv)" % pistol_price, "action": "market_buy_pistol", "arg": pistol_price})
	choices.append({"label": "Munition kaufen (15 Schuss, 150 €)", "action": "market_buy_ammo", "arg": 150})
	if have > 0:
		choices.append({"label": "Ware verkaufen (%d × %d € = %d €)" % [have, price, have * price], "action": "market_sell", "arg": have * price})
	else:
		choices.append({"label": "Ich hab gerade nix dabei.", "action": "", "next": {
			"speaker": speaker, "lines": ["Dann komm wieder, wenn du was hast. Kein Stress."],
			"choices": [{"label": "Mach ich.", "action": "close"}]}})
	choices.append({"label": "Wie läuft's hier so?", "action": "", "next": {
		"speaker": speaker, "lines": ["Kiez is Kiez. Ich frag nich, woher die Sachen kommen, und du fragst nich, wohin sie gehen. Fiktives Spiel, Kumpel."],
		"choices": [{"label": "Verstanden.", "action": "close"}]}})
	choices.append({"label": "Bis dann.", "action": "close"})
	var greeting := "Psst. Du hast was für mich? Zeig mal. Heute zahl ich %d € pro Stück." % price
	if note != "":
		greeting += " " + note
	return {
		"speaker": speaker,
		"lines": [greeting],
		"choices": choices,
	}
