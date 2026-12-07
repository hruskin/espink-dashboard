"""Ukázková data pro vývoj bez Home Assistantu (MOCK=1)."""
from datetime import datetime, timedelta


def raw(needs: dict, now: datetime) -> dict:
    """Ukázková data pro entity z layout.needs(); neznámé senzory dostanou číslo."""
    tz = now.tzinfo
    today = now.date()

    def at(days: int, h: int, m: int = 0) -> str:
        return (datetime.combine(today + timedelta(days=days), datetime.min.time(), tz)
                + timedelta(hours=h, minutes=m)).isoformat()

    def allday(days: int, length: int = 1) -> dict:
        d = today + timedelta(days=days)
        return {"start": {"date": d.isoformat()}, "end": {"date": (d + timedelta(days=length)).isoformat()}}

    deps = []
    for i, (route, head, plat, delay) in enumerate([
        ("339", "Praha,Budějovická", "D", 3), ("335", "Kamenice,kult.dům", "A", 4),
        ("337", "Praha,Budějovická", "D", 0), ("335", "Praha,Budějovická", "D", 0),
        ("339", "Praha,Budějovická", "D", 1), ("335", "Praha,Budějovická", "B", 0),
    ]):
        sched = now + timedelta(minutes=4 + i * 11)
        deps.append({
            "route": route, "headsign": head, "platform": plat, "delay_min": delay,
            "delay_available": True, "canceled": i == 4,
            "scheduled": sched.isoformat(), "predicted": (sched + timedelta(minutes=delay)).isoformat(),
        })

    states = {
        "sensor.temperature_10": {"state": "11.9", "attributes": {}},
        "sensor.humidity_11": {"state": "63", "attributes": {}},
        "sensor.zahrada_meteo_denni_uhrn_srazek": {"state": "2.4", "attributes": {}},
        "weather.chmu_home_predpoved": {"state": "partlycloudy", "attributes": {"temperature": 10.6}},
        "sensor.odjezdova_tabule_krizkovy_ujezdec_odjezdy": {
            "state": now.isoformat(), "attributes": {"stop_name": "Křížkový Újezdec", "departures": deps}},
        "binary_sensor.chmu_home_vystrahy_chmu": {"state": "on", "attributes": {"alerts": [
            {"label": "Silný vítr", "icon": "mdi:weather-windy", "severity": "Moderate",
             "start": at(0, 6), "end": at(1, 6)},
            {"label": "Bouřky", "icon": "mdi:weather-lightning", "severity": "Minor", "start": at(0, 14), "end": at(0, 22)}]}},
        "sensor.odjezdova_tabule_krizkovy_ujezdec_vyluky": {
            "state": "1", "attributes": {"infotexts": [{"text": "Omezení provozu linky 335"}]}},
    }
    monday = today - timedelta(days=today.weekday())
    menu = {
        "pondeli": "🥐 **Přesnídávka:** Cornflakes, mléko\n\n🍲 **Oběd:** Kmínová polévka s vejcem\nHovězí maso vařené, křenová omáčka, houskový knedlík\n\n🍎 **Svačina:** Rohlík, pomazánka tvarohová s bryndzou, zelenina",
        "utery": "🥐 **Přesnídávka:** Bageta světlá, Lučina Skyr, ovoce\n\n🍲 **Oběd:** Hráškový krém\nKuřecí srbská směs, dušená rýže\n\n🍎 **Svačina:** Chléb, pomazánka tuňáková, zelenina",
        "streda": "🥐 **Přesnídávka:** Veka, pomazánkové máslo, mozzarela, cherry rajčátka\n\n🍲 **Oběd:** Kuřecí vývar se zeleninou , masem a celestýnskými nudlemi\nVepřové na kmíně, bramborové motánky\n\n🍎 **Svačina:** Houska, sýr Kiri, zelenina",
        "ctvrtek": "🥐 **Přesnídávka:** Chlébíček kukuřičný, tyčinky sýrové Sýráci, ovoce\n\n🍲 **Oběd:** Kulajda\nSmažené rybí prsty, vařené brambory s petrželkou\n\n🍎 **Svačina:** Chléb, pomazánka brokolicová, zelenina",
        "patek": "🥐 **Přesnídávka:** Chléb slunečnicový s máslem a strouhaným sýrem, mléko\n\n🍲 **Oběd:** Hovězí vývar se zeleninou, masem a těstovinou\nVařená šunka, čočka na kyselo, okurka\n\n🍎 **Svačina:** Banketka uzlík světlý, jogurt Tvaroháček",
    }
    states["sensor.vecernicek"] = {"state": "Ludvík a Eda", "attributes": {
        "serial": "Krysáci", "datum": today.isoformat(), "cas": "18:45"}}
    # blok Text z entity (šablonový senzor s Markdownem v atributu, viz HA/denni-prehled-template.yaml)
    states["sensor.denni_prehled"] = {"state": now.strftime("%H:%M"), "attributes": {"souhrn": (
        "## Dobrý den, Martine a Terezo 👋\n\nVenku je **-3,9 °C** a 91 % vlhkost, ČHMÚ hlásí *oblačno*.\n\n"
        "🟠 **Výstraha ČHMÚ: Náledí** (do 9. 12. 00:00) – Kluzké komunikace.\n\n"
        "📅 Dnes: **Dana - vaječňák**, zítra: **08:00 Vánoční procházka**. Svátek má Ambrož.\n\n"
        "🏠 Uvnitř: obývák **22,6 °C** (1577 ppm CO₂), ložnice **23,1 °C** (1511 ppm CO₂).\n"
        "💨 Vzduch je vydýchaný – vyvětrej obývák a ložnici.\n\n"
        "✅ Žádný spotřebič neběží.\n⚡ Nízký tarif ještě 01:06.\n\n"
        "🚌 Do Prahy: **14:54** (za 51 min) · na Kamenici: **14:17** (za 15 min)\n\n"
        "<small>🌅 Slunce vyjde v 07:42, zapadne v 16:04.</small>")}}
    states["sensor.jidelnicek_skolka"] = {"state": "Aktuální", "attributes": {
        "obdobi_od": monday.isoformat(), "je_aktualni": True, **menu}}
    for cal, icon in [("calendar.rodina", "mdi:home-heart"), ("calendar.skolka", "mdi:school"),
                      ("calendar.plavani", "mdi:swim"), ("calendar.narozeniny_2", "mdi:cake-variant"),
                      ("calendar.svoz_popelnice", "mdi:trash-can"), ("calendar.martin_hruska", "mdi:account")]:
        states[cal] = {"state": "off", "attributes": {"icon": icon}}
    forecast = []
    for i, (cond, hi, lo, pr) in enumerate([("partlycloudy", 14, 4, 0), ("rainy", 12, 6, 4.2),
                                            ("cloudy", 11, 5, 0.3), ("sunny", 16, 3, 0), ("pouring", 9, 6, 12)]):
        forecast.append({"datetime": at(i, 12), "condition": cond, "temperature": hi, "templow": lo, "precipitation": pr})

    events = {
        "calendar.rodina": [
            {"summary": "Babička na návštěvě", **allday(0)},
            {"summary": "Večeře u Novákových", "start": {"dateTime": at(0, 18, 30)}, "end": {"dateTime": at(0, 21)}},
            {"summary": "Dovolená Šumava", **allday(3, 3)},
        ],
        "calendar.martin_hruska": [
            {"summary": "Servis auta – výměna pneumatik", "start": {"dateTime": at(1, 9)}, "end": {"dateTime": at(1, 10)}},
            {"summary": "⚠️ Omezený provoz – 7:00–12:30", "start": {"dateTime": at(2, 8, 30)}, "end": {"dateTime": at(2, 9)}},
        ],
        "calendar.skolka": [
            {"summary": "👟 Návštěva tělocvičny – sraz 7:40", "start": {"dateTime": at(0, 23)}, "end": {"dateTime": at(0, 23, 30)}},
            {"summary": "♻️ Setkání malého Ekotýmu – v 10:00 ve třídě Berušek, přineste prázdné plastové lahve a víčka", "start": {"dateTime": at(2, 9, 30)}, "end": {"dateTime": at(2, 11)}},
        ],
        "calendar.plavani": [
            {"summary": "🏃 Atletika – závody 🏅", "start": {"dateTime": at(1, 16)}, "end": {"dateTime": at(1, 17)}},
        ],
        "calendar.narozeniny_2": [{"summary": "🎂 Narozeniny – Petr", **allday(2)}],
        "calendar.svoz_popelnice": [{"summary": "Svoz – papír", **allday(1)}],
        "calendar.jmenne_svatky_ceske": [{"summary": "Štefan", **allday(0)}],
        "calendar.ceske_statni_svatky": [{"summary": "Den vzniku samostatného čs. státu", **allday(4)}],
    }
    for e in needs["states"]:
        if e not in states:
            states[e] = ({"state": "partlycloudy", "attributes": {"temperature": 10.6}} if e.startswith("weather.")
                         else {"state": "21.4", "attributes": {}})
    return {
        "states": {e: states[e] for e in needs["states"]},
        "events": {c: events.get(c, []) for c in needs["calendars"]},
        "forecasts": {w: forecast for w in needs["forecasts"]},
    }
