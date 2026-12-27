extends RefCounted
## Complete game state and 16 original, 100% fictional Berlin missions (Alt-Tegel to Leopoldplatz & Wedding).
const VERSION := 4

const MISSIONS := [
	{
		"id": "kiez_einstand",
		"category": "Story",
		"title": "Kiez-Einstand in Alt-Tegel",
		"briefing": "Kumpel Marco wartet am Treffpunkt. Hole die versiegelte Tasche ab und bring sie zur Werkstatt.",
		"reward": 250,
		"rep": 1,
		"requires_car": false,
		"stages": 2,
		"heat_stage": 0,
		"heat_amount": 0,
		"time_limit": 0.0,
		"preferred_tiles": ["tegel", "tegel_sued"],
	},
	{
		"id": "berlin_taxi_1",
		"category": "Taxi",
		"title": "Berliner Taxi: Schnellfahrt Borsigwerke",
		"briefing": "Steig in ein Auto (am besten ein Taxi), hol den Fahrgast ab und bring ihn rechtzeitig Richtung Borsigwerke.",
		"reward": 320,
		"rep": 1,
		"requires_car": true,
		"stages": 2,
		"heat_stage": 0,
		"heat_amount": 0,
		"time_limit": 115.0,
		"preferred_tiles": ["tegel", "borsig"],
	},
	{
		"id": "spaeti_express",
		"category": "Kurier",
		"title": "Späti-Express-Tour (3 Stopps)",
		"briefing": "Liefere drei Kisten Getränke quer durch den Norden Berlins aus – je schneller, desto besser.",
		"reward": 420,
		"rep": 2,
		"requires_car": true,
		"stages": 3,
		"heat_stage": 0,
		"heat_amount": 0,
		"time_limit": 165.0,
		"preferred_tiles": ["tegel", "tegel_ost", "borsig"],
	},
	{
		"id": "kratzerfrei",
		"category": "Überführung",
		"title": "Edel-Überführung ohne Kratzer",
		"briefing": "Bringe den Kundenwagen sicher nach Alt-Reinickendorf. Vermeide Unfälle für den vollen Bonus!",
		"reward": 500,
		"rep": 2,
		"requires_car": true,
		"stages": 2,
		"heat_stage": 0,
		"heat_amount": 0,
		"time_limit": 150.0,
		"preferred_tiles": ["borsig", "alt_reinickendorf"],
		"no_damage_bonus": 200,
	},
	{
		"id": "schatten_paket",
		"category": "Story",
		"title": "Nachtlieferung am Tegel-Kanal",
		"briefing": "Fiktiver Auftrag: Hole das Paket am Kanal ab. Vorsicht – eine Streife könnte Verdacht schöpfen!",
		"reward": 650,
		"rep": 3,
		"requires_car": true,
		"stages": 2,
		"heat_stage": 1,
		"heat_amount": 2,
		"time_limit": 180.0,
		"preferred_tiles": ["tegel_kanal", "holzhauser_sued"],
	},
	{
		"id": "strassenrennen_nord",
		"category": "Rennen",
		"title": "Nord-Berlin Straßenrennen (5 Checkpoints)",
		"briefing": "Jage durch 5 Kontrollpunkte quer durch Reinickendorf, bevor die Uhr abläuft!",
		"reward": 750,
		"rep": 3,
		"requires_car": true,
		"stages": 5,
		"heat_stage": 2,
		"heat_amount": 1,
		"time_limit": 165.0,
		"preferred_tiles": ["scharnweber", "eichborndamm", "alt_reinickendorf", "residenzstrasse", "borsig"],
	},
	{
		"id": "heisser_wagen",
		"category": "Story",
		"title": "Heißer Wagen für die Kiez-Werkstatt",
		"briefing": "Besorge ein Fahrzeug am Zielpunkt, schüttle die Fahndung ab und liefere es in der Werkstatt ab.",
		"reward": 820,
		"rep": 3,
		"requires_car": true,
		"stages": 2,
		"heat_stage": 1,
		"heat_amount": 2,
		"time_limit": 0.0,
		"preferred_tiles": ["wittenau", "borsig"],
		"require_zero_wanted_finish": true,
	},
	{
		"id": "taxi_vip",
		"category": "Taxi",
		"title": "VIP-Transfer Kurt-Schumacher-Platz",
		"briefing": "Langer Flughafenzubringer-Transfer bis Kurt-Schumacher-Platz unter Zeitdruck.",
		"reward": 680,
		"rep": 2,
		"requires_car": true,
		"stages": 2,
		"heat_stage": 0,
		"heat_amount": 0,
		"time_limit": 170.0,
		"preferred_tiles": ["tegel_sued", "kurt_schumacher"],
	},
	{
		"id": "werkstatt_bergung",
		"category": "Kurier",
		"title": "Ersatzteil-Notdienst (3 Werkstätten)",
		"briefing": "Hole dringend benötigte Bremsscheiben in Wittenau und liefere sie an zwei Kiez-Werkstätten.",
		"reward": 580,
		"rep": 2,
		"requires_car": true,
		"stages": 3,
		"heat_stage": 0,
		"heat_amount": 0,
		"time_limit": 185.0,
		"preferred_tiles": ["wittenau", "wilhelmsruh_west", "residenzstrasse"],
	},
	{
		"id": "flucht_scharnweber",
		"category": "Story",
		"title": "Heißer Abgang Scharnweberstraße",
		"briefing": "Die Übergabe platzt – Fahndungsstufe 3! Entkomme den Streifenwagen und erreiche den Unterschlupf.",
		"reward": 1100,
		"rep": 4,
		"requires_car": true,
		"stages": 2,
		"heat_stage": 1,
		"heat_amount": 3,
		"time_limit": 0.0,
		"preferred_tiles": ["scharnweber", "scharnweber_sued"],
		"require_zero_wanted_finish": true,
	},
	{
		"id": "grand_circuit",
		"category": "Rennen",
		"title": "Großer Berlin-Nord Grand Prix (6 Checkpoints)",
		"briefing": "Hochgeschwindigkeits-Rundkurs über 6 Bezirke. Schnapp dir den Pankow RS Sportwagen!",
		"reward": 1400,
		"rep": 5,
		"requires_car": true,
		"stages": 6,
		"heat_stage": 3,
		"heat_amount": 1,
		"time_limit": 225.0,
		"preferred_tiles": ["tegel", "wittenau", "alt_reinickendorf", "residenzstrasse", "kurt_schumacher", "borsig"],
	},
	{
		"id": "finale_kurt_schumacher",
		"category": "Story",
		"title": "Kiez-Coup: Kurt-Schumacher-Platz",
		"briefing": "3 Etappen, harte Verfolgung, hohe Belohnung. Nutze die Kiez-Werkstatt zum Umlackieren!",
		"reward": 2000,
		"rep": 7,
		"requires_car": true,
		"stages": 3,
		"heat_stage": 2,
		"heat_amount": 4,
		"time_limit": 0.0,
		"preferred_tiles": ["residenzstrasse", "kurt_schumacher", "tegel"],
		"require_zero_wanted_finish": true,
	},
	{
		"id": "u6_sev_schicht",
		"category": "U6 SEV",
		"title": "U6 Schienenersatzverkehr: Alt-Tegel → Leopoldplatz",
		"briefing": "Übernimm einen gelben U6-SEV-Bus und fahre die Ersatzstrecke über Borsigwerke & Kurt-Schumacher bis Leopoldplatz!",
		"reward": 920,
		"rep": 4,
		"requires_car": true,
		"stages": 4,
		"heat_stage": 0,
		"heat_amount": 0,
		"time_limit": 260.0,
		"preferred_tiles": ["tegel", "borsig", "kurt_schumacher", "leopoldplatz"],
	},
	{
		"id": "muellerstrasse_tour",
		"category": "Story",
		"title": "Müllerstraße-Express: Seestraße & Wedding",
		"briefing": "Fiktiver Kurierauftrag durch die neuen Wedding-Bezirke: Afrikanische Str., Müllerstraße und Leopoldplatz.",
		"reward": 1150,
		"rep": 4,
		"requires_car": true,
		"stages": 3,
		"heat_stage": 2,
		"heat_amount": 2,
		"time_limit": 220.0,
		"preferred_tiles": ["afrikanische_str", "muellerstrasse", "leopoldplatz"],
	},
	{
		"id": "baustellen_slalom",
		"category": "Rennen",
		"title": "U6-Baustellen-Slalom: Wedding-Run",
		"briefing": "Weiche den Berliner Baustellen & Ampeln aus! 4 Checkpoints von Kurt-Schumacher bis Osloer Straße & Wedding.",
		"reward": 1350,
		"rep": 5,
		"requires_car": true,
		"stages": 4,
		"heat_stage": 2,
		"heat_amount": 1,
		"time_limit": 195.0,
		"preferred_tiles": ["kurt_schumacher", "muellerstrasse", "osloer_strasse", "wedding_mitte"],
	},
	{
		"id": "wedding_showdown",
		"category": "Story",
		"title": "Großes Finale: Leopoldplatz → Alt-Tegel",
		"briefing": "Der größte Coup über alle 52 Kacheln: Start im Wedding, 4★ Fahndung, Flucht bis nach Alt-Tegel!",
		"reward": 2800,
		"rep": 10,
		"requires_car": true,
		"stages": 3,
		"heat_stage": 1,
		"heat_amount": 4,
		"time_limit": 0.0,
		"preferred_tiles": ["leopoldplatz", "scharnweber", "tegel"],
		"require_zero_wanted_finish": true,
	},
	{
		"id": "mitte_kurier",
		"category": "Kurier",
		"title": "Mitte-Kurier: Hauptbahnhof bis Gendarmenmarkt",
		"briefing": "Ein Dokumentenumschlag vom Hauptbahnhof muss über die Friedrichstraße zum Gendarmenmarkt. Fiktiver Auftrag, keine echte Adresse: Schnell, aber ohne Unfälle.",
		"reward": 480,
		"rep": 2,
		"requires_car": false,
		"stages": 2,
		"heat_stage": 0,
		"heat_amount": 0,
		"time_limit": 0.0,
		"preferred_tiles": ["hauptbahnhof", "gendarmenmarkt"],
	},
]

var cash := 500
var reputation := 0
var health := 100.0
var armor := 25.0
var wanted := 0
var quiet_seconds := 0.0
var mission := -1
var mission_stage := 0
var mission_timer := 0.0
var completed: Array[String] = []
var robberies_done := 0
var has_scanner := false
var weapon_tier := 0 # aktuell ausgerüstete Waffe: 0=Fäuste, 1=Baseballschläger, 2=Elektro-Taser, 3=Messer, 4=Pistole
var owned_weapons: Array[int] = [0] # Waffen, die du besitzt (wechselbar mit Taste Y)
var ammo := 0 # Munition für die Pistole
var inventory := {"fictional_goods": 0, "repair_kits": 0, "broetchen": 1, "brot": 0, "stolen_tvs": 0}
var message := "Willkommen in OpenBerlin3D 0.4! Besuche Bäckerei, Späti, TV-Laden, Waffenladen & Auto-Center (E)!"

func current_mission() -> Dictionary:
	if mission < 0 or mission >= MISSIONS.size():
		return {}
	return MISSIONS[mission]

func begin_mission(index: int) -> bool:
	if mission >= 0 or index < 0 or index >= MISSIONS.size():
		return false
	var m: Dictionary = MISSIONS[index]
	mission = index
	mission_stage = 1
	mission_timer = float(m.get("time_limit", 0.0))
	message = "[%s] %s: %s" % [m.category, m.title, m.briefing]
	return true

func tick_mission(delta: float) -> void:
	if mission < 0:
		return
	var m: Dictionary = MISSIONS[mission]
	if float(m.get("time_limit", 0.0)) > 0.0:
		mission_timer -= delta
		if mission_timer <= 0.0:
			mission_timer = 0.0
			message = "Zeit abgelaufen! Auftrag „%s“ fehlgeschlagen." % m.title
			mission = -1
			mission_stage = 0
			inventory.fictional_goods = 0

func reach_marker(in_car: bool, car_integrity: float = 100.0) -> Dictionary:
	if mission < 0:
		return {"advanced": false, "completed": false}
	var m: Dictionary = MISSIONS[mission]
	if m.requires_car and not in_car:
		message = "Für diesen Auftrag benötigst du ein Fahrzeug (E zum Einsteigen)."
		return {"advanced": false, "completed": false}
	var total_stages := int(m.get("stages", 2))
	if mission_stage == total_stages and bool(m.get("require_zero_wanted_finish", false)) and wanted > 0:
		message = "Erst die Polizei abschütteln oder in der Kiez-Werkstatt (grüner Marker) umlackieren!"
		return {"advanced": false, "completed": false}

	if mission_stage < total_stages:
		if int(m.get("heat_stage", 0)) == mission_stage and int(m.get("heat_amount", 0)) > 0:
			raise_wanted(int(m.heat_amount))
			inventory.fictional_goods = 1
		mission_stage += 1
		if bool(m.get("require_zero_wanted_finish", false)) and mission_stage == total_stages and wanted > 0:
			message = "Etappe %d/%d: Polizei abschütteln und ab zum Zielpunkt!" % [mission_stage, total_stages]
		else:
			message = "Etappe %d/%d: Folge der lila GPS-Route zum nächsten Marker!" % [mission_stage, total_stages]
		return {"advanced": true, "completed": false}

	var bonus := 0
	if m.has("no_damage_bonus") and car_integrity >= 90.0:
		bonus += int(m.no_damage_bonus)
	if float(m.get("time_limit", 0.0)) > 0.0 and mission_timer > 15.0:
		bonus += int(mission_timer * 2.0)
	var total_pay := int(m.reward) + bonus
	cash += total_pay
	reputation += int(m.get("rep", 1))
	if not completed.has(m.id):
		completed.append(m.id)
	inventory.fictional_goods = 0
	message = "✓ %s geschafft! +%d €%s (+%d Ruf)" % [
		m.title, total_pay,
		(" (inkl. %d € Bonus)" % bonus) if bonus > 0 else "",
		int(m.get("rep", 1)),
	]
	mission = -1
	mission_stage = 0
	mission_timer = 0.0
	return {"advanced": true, "completed": true}

func damage_player(amount: float) -> bool:
	## Absorbs damage with Armor first, then Health. Returns true if KO (hospital respawn needed).
	if amount <= 0.0:
		return false
	var rem := amount
	if armor > 0.0:
		var absorbed := minf(armor, rem * 0.75)
		armor -= absorbed
		rem -= absorbed
	health = maxf(0.0, health - rem)
	return health <= 0.0

func heal_player(hp_add: float, armor_add: float = 0.0) -> void:
	health = clampf(health + hp_add, 0.0, 100.0)
	armor = clampf(armor + armor_add, 0.0, 100.0)

func hospital_respawn() -> void:
	var bill := mini(cash, 120)
	cash -= bill
	health = 100.0
	armor = 0.0
	wanted = 0
	quiet_seconds = 0.0
	mission = -1
	mission_stage = 0
	mission_timer = 0.0
	message = "Entlassen aus dem Virchow-Klinikum (-%d € Behandlungskosten)." % bill

func spend_cash(cost: int) -> bool:
	if cash < cost:
		message = "Zu wenig Geld (%d € benötigt, du hast %d €)." % [cost, cash]
		return false
	cash -= cost
	return true

func raise_wanted(amount: int) -> void:
	wanted = clampi(wanted + amount, 0, 5)
	quiet_seconds = 0.0

func clear_wanted_garage(cost: int = 120) -> bool:
	if cash < cost:
		message = "Zu wenig Geld für Werkstatt-Service (%d € nötig)." % cost
		return false
	cash -= cost
	wanted = 0
	quiet_seconds = 0.0
	message = "Kiez-Werkstatt: Fahrzeug repariert & neu lackiert (-%d €). Fahndung gelöscht!" % cost
	return true

func eat_snack() -> bool:
	if int(inventory.get("brot", 0)) > 0:
		inventory.brot = int(inventory.brot) - 1
		heal_player(40.0, 0.0)
		message = "🍞 Frisches Kiez-Brot gegessen (+40 HP · noch %d Brot, %d Brötchen)." % [int(inventory.brot), int(inventory.broetchen)]
		return true
	if int(inventory.get("broetchen", 0)) > 0:
		inventory.broetchen = int(inventory.broetchen) - 1
		heal_player(20.0, 0.0)
		message = "🥐 Berliner Schrippe gegessen (+20 HP · noch %d Brötchen)." % int(inventory.broetchen)
		return true
	message = "Kein Proviant im Inventar! Geh in die Kiez-Bäckerei (goldenes Schild)."
	return false

const WEAPON_NAMES := {0: "Fäuste", 1: "Schläger", 2: "Elektro-Taser", 3: "Messer", 4: "Pistole"}

func weapon_label() -> String:
	if weapon_tier == 4:
		return "Pistole (%d Schuss)" % ammo
	return String(WEAPON_NAMES.get(weapon_tier, "Fäuste"))

func grant_weapon(tier: int) -> void:
	## Waffe kaufen/erhalten: wird besessen und sofort ausgerüstet.
	if not owned_weapons.has(tier):
		owned_weapons.append(tier)
	weapon_tier = tier

func cycle_weapon() -> String:
	## Taste Y: zur nächsten besessenen Waffe wechseln.
	if owned_weapons.size() <= 1:
		return "Du hast nur deine Fäuste. Kauf eine Waffe im Laden oder Schwarzmarkt."
	var idx := owned_weapons.find(weapon_tier)
	weapon_tier = owned_weapons[(idx + 1) % owned_weapons.size()]
	return "Ausgerüstet: %s" % weapon_label()

func add_ammo(count: int) -> void:
	ammo = mini(ammo + count, 200)

func update_heat(delta: float, detected: bool) -> void:
	if wanted == 0:
		return
	if detected:
		quiet_seconds = 0.0
		return
	quiet_seconds += delta * (1.42 if has_scanner else 1.0)
	var cool_time := 14.0 + wanted * 2.0
	if quiet_seconds >= cool_time:
		wanted -= 1
		quiet_seconds = 0.0
		if wanted == 0:
			message = "Fahndung erfolgreich abgeschüttelt!"
		else:
			message = "Fahndung gesunken auf Stufe %d." % wanted

func caught() -> void:
	var fine := mini(cash, 150 + wanted * 50)
	cash -= fine
	health = 100.0
	wanted = 0
	quiet_seconds = 0.0
	mission = -1
	mission_stage = 0
	mission_timer = 0.0
	inventory.fictional_goods = 0
	message = "Festgenommen (-%d € Strafe). Neustart in Alt-Tegel." % fine

func snapshot() -> Dictionary:
	return {
		"version": VERSION,
		"cash": cash,
		"reputation": reputation,
		"health": int(health),
		"armor": int(armor),
		"robberies_done": robberies_done,
		"has_scanner": has_scanner,
		"weapon_tier": weapon_tier,
		"owned_weapons": owned_weapons.duplicate(),
		"ammo": ammo,
		"broetchen": int(inventory.get("broetchen", 0)),
		"brot": int(inventory.get("brot", 0)),
		"stolen_tvs": int(inventory.get("stolen_tvs", 0)),
		"completed": completed.duplicate(),
	}

func restore(data: Variant) -> bool:
	if not data is Dictionary:
		return false
	var ver := int(data.get("version", 0))
	if ver < 1 or ver > VERSION:
		return false
	for key in ["cash", "reputation", "health"]:
		if not data.get(key) is float and not data.get(key) is int:
			return false
	if not data.get("completed") is Array:
		return false
	cash = clampi(int(data.cash), 0, 1000000000)
	reputation = clampi(int(data.reputation), 0, 1000000)
	health = clampf(float(data.health), 1.0, 100.0)
	armor = clampf(float(data.get("armor", 0)), 0.0, 100.0)
	robberies_done = maxi(0, int(data.get("robberies_done", 0)))
	has_scanner = bool(data.get("has_scanner", false))
	weapon_tier = clampi(int(data.get("weapon_tier", 0)), 0, 4)
	owned_weapons.clear()
	for w in data.get("owned_weapons", [0]):
		if (w is int or w is float) and int(w) >= 0 and int(w) <= 4 and not owned_weapons.has(int(w)):
			owned_weapons.append(int(w))
	if not owned_weapons.has(0):
		owned_weapons.append(0)
	if not owned_weapons.has(weapon_tier):
		owned_weapons.append(weapon_tier)
	ammo = clampi(int(data.get("ammo", 0)), 0, 200)
	inventory.broetchen = maxi(0, int(data.get("broetchen", 1)))
	inventory.brot = maxi(0, int(data.get("brot", 0)))
	inventory.stolen_tvs = maxi(0, int(data.get("stolen_tvs", 0)))
	completed.clear()
	for id in data.completed:
		if id is String:
			completed.append(id)
	wanted = 0
	quiet_seconds = 0.0
	mission = -1
	mission_stage = 0
	mission_timer = 0.0
	inventory.fictional_goods = 0
	message = "Spielstand geladen (%d € · %d/%d Missionen)." % [cash, completed.size(), MISSIONS.size()]
	return true
