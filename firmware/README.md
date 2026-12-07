# Firmware ESPink v3.6 + GDEY075Z08 (Živý obraz s lokálním serverem)

Tento adresář obsahuje open-source firmware [Živý obraz](https://github.com/MultiTricker/zivyobraz-fw) (GPL-3.0) s jedinou úpravou. Zařízení se neptá cloudu `cdn.zivyobraz.eu`, ale add-onu **ESPink Server** v Home Assistantu, který mu po HTTP posílá hotový obrázek a říká, jak dlouho má spát.

- **Deska:** LaskaKit ESPink v3.6 (ESP32-S3-WROOM-1-N16R8). Firmware ji vede jako `ESPink_V35`. Piny se shodují: CS 10, DC 48, RST 45, BUSY 38, SPI CLK 12 / MOSI 11, napájení e-papíru GPIO47, baterie ADC GPIO9 ×1,769, tlačítko GPIO40.
- **Displej:** Good Display GDEY075Z08, 7,5", 800×480, černá/bílá/červená (`DISPLAY_TYPE=GDEY075Z08`, `COLOR_TYPE=3C`).
- **Upstream:** připnutý commit `3d7a5a518df8deec32d5f53bd784c099857deeb8` (FW 3.2, 14. 8. 2026).

## Obsah

| Soubor | Účel |
|---|---|
| `config.env` | **Jediné místo pro nastavení**: IP adresa a port serveru |
| `prepare.sh` | Stáhne upstream, aplikuje patche a přidá PlatformIO prostředí `espink_v36_gdey075z08` |
| `patches/01-local-server.patch` | Umožní nastavit host (`ZO_HOST`) a port (`ZO_PORT`) při sestavení. Bez nich firmware zůstane beze změny. |
| `patches/05-runtime-config.patch` | Host, port a heslo AP v bloku `ZOCFG1`, který webový instalátor add-onu přepíše přímo v binárce |
| `patches/06-sleep-cap.patch` | Omezí spánek z hlavičky `PreciseSleep` na 60 s – 24 h (`-D ZO_MIN_SLEEP_S`, `-D ZO_MAX_SLEEP_S`), aby podvržená odpověď neuspala desku navždy ani ji nebudila dokola. Při oříznutí zapíše varování do logu. |
| `patches/07-touch-button.patch` | Dotykové tlačítko TTP223 a obrazovka po dotyku, obrázky uložené v LittleFS; jen s `-D ZO_TOUCH_PIN` (viz [Dotykové tlačítko](#dotykové-tlačítko-espink-2x-patch-07)) |
| `patches/08-signed-ota.patch` | Podepsaná aktualizace vzduchem (hlavička `OtaUpdate`, ověření SHA-256 a podpisu ECDSA P-256), viz [Podepsaná aktualizace vzduchem](#podepsaná-aktualizace-vzduchem-patch-08) |
| `ota-key.pem` | **Soukromý** klíč pro podpis OTA. Vytvoří ho `prepare.sh`, necommituje se (`.gitignore`) – **zálohovat** |
| `ota-key.pub.pem` | Veřejný klíč (z něj `prepare.sh` generuje `src/ota_pubkey.h`), commitovat lze |
| `build-addon.sh` | Sestaví neutrální binárky pro webový instalátor (ESPink v3.6 = ESP32-S3 a starší ESPink 2.x = ESP32, obě s GDEY075Z08) a zkopíruje je do `app/firmware/<čip>` add-onů; podepsané OTA binárky všech tří prostředí do `app/firmware/ota/` |
| `zivyobraz-fw/` | Vygenerovaný zdrojový kód. Needituj ho, `prepare.sh` ho při každém spuštění vrátí do čistého stavu. |

## Nastavení serveru

V `config.env` nastav IP adresu Home Assistantu a port add-onu:

```sh
ZO_HOST=192.168.1.10
ZO_PORT=8099
```

Zadej IP adresu, ne `homeassistant.local`. Překlad mDNS po probuzení zdržuje, a tím zbytečně spotřebovává baterii. Doporučuju HA přidělit pevnou IP adresu v routeru.

Jednorázově se dá hodnota přebít i proměnnou prostředí: `ZO_HOST=192.168.1.20 ./prepare.sh`.

## Webový instalátor (doporučeno)

Instalátor obsahuje firmware pro **ESPink v3.6** (ESP32-S3, prostředí `espink_v36_gdey075z08`)
i starší **ESPink 2.x** (ESP32-WROOM-32, `espink_v2_gdey075z08`), obojí s displejem
GDEY075Z08; ESP Web Tools vybere podle připojeného čipu. Zdrojový kód a patche jsou
stejné, liší se jen čip a piny desky (upstream `BOARD_TYPE=ESPink_V2`).

V panelu ESPink → **Instalace** se firmware nahraje přes USB-C z prohlížeče (Chrome/Edge)
a hned se zadá i Wi-Fi (Improv). Adresu serveru a heslo AP vloží add-on do binárky
při stažení. Po změně patchů binárku obnov:

```sh
./build-addon.sh          # PIO=/cesta/k/pio, když pio není v PATH
```

`Serial` je od patche 05 na UART0 (`ARDUINO_USB_CDC_ON_BOOT=0`): na USB-C desky je
převodník CH343, ne nativní USB ESP32-S3. Přes kabel tak jdou logy aplikace i Improv.

## Sestavení a nahrání

Potřebuješ PlatformIO (`pipx install platformio` nebo `pip install platformio`).

```sh
./prepare.sh                      # po každé změně config.env nebo patchů
cd zivyobraz-fw
pio run -e espink_v36_gdey075z08              # sestavení
pio run -e espink_v36_gdey075z08 -t upload    # nahrání přes USB-C
pio device monitor -b 115200                  # sériový log (volitelné)
```

USB-C desky vede na převodník CH343 (UART0). Kdyby se nahrávání nechytilo, podrž **BOOT**, stiskni **RESET**, pusť BOOT a spusť upload znovu.

Ověřené sestavení: RAM 29,4 %, flash 15,2 % (~1 MB z 6,25 MB aplikačního oddílu, rozdělení `default_16MB.csv` se dvěma OTA sloty).

### ESPink 2.x s displejem GDEY075T7 (černobílý)

Prostředí `espink_v2_gdey075t7` (`DISPLAY_TYPE=GDEY075T7BW`, `COLOR_TYPE=BW`) je pro
ESPink 2.x, kterému se trojbarevný GDEY075Z08 vymění za černobílý GDEY075T7. Konektor,
rozměry i řadič (UC8179) jsou stejné, stačí přepojit plochý kabel. Černobílé překreslení
trvá jednotky sekund místo ~25 s. V add-onu nastav u panelu **Barvy displeje = černobílý**:
červená se pošle jako černá (kód červené by černobílý firmware vykreslil jako světle šedou).

ESPink 2.x nemá tlačítko BOOT a webový instalátor ho nepřepne do režimu nahrávání, nahrává
se z počítače:

```sh
cd zivyobraz-fw
pio run -e espink_v2_gdey075t7 -t upload   # nebo esptool write_flash se soubory z .pio/build/espink_v2_gdey075t7
```

Klíč desky (X-API-Key) zůstane, pokud se nemaže celá flash; jinak desku v add-onu znovu povol.

## První připojení k WiFi

Upstream firmware nabízí dva způsoby:

1. **WiFiManager (přístupový bod):** když zařízení nezná WiFi nebo se k ní nepřipojí, spustí vlastní AP s názvem `INK_<MAC bez dvojteček>` a heslem z **`config.local.env`** (`ZO_AP_PASSWORD`; při prvním `./prepare.sh` se vygeneruje náhodné, soubor se necommituje). Na displeji se zobrazí název AP, heslo a adresa konfiguračního portálu (`http://192.168.4.1`). Po připojení k AP v portálu vybereš síť a zadáš heslo.
2. **Improv přes sériovou linku:** když zařízení běží v režimu AP, poslouchá zároveň na USB sériové lince protokol Improv. Přihlašovací údaje se tak dají poslat i z prohlížeče přes web s Improv (Chrome/Edge).

Zařízení si navíc pamatuje kanál a BSSID poslední sítě, takže se po probuzení připojí rychleji. Pokud se připojit nepodaří, provede úplné vyhledání sítí.

## Tlačítko

Tlačítko na GPIO40 **nedokáže probudit desku z deep sleepu**, protože GPIO40 není RTC pin. Firmware proto buzení tlačítkem pro `ESPink_V35` výslovně vypíná. Probuzení zajišťuje jen časovač nebo tlačítko **RESET**.

Tlačítko GPIO40 se vyhodnocuje při startu, tedy když ho držíš během stisku RESET:

| Jak dlouho držet | Akce |
|---|---|
| < 2 s | restart |
| 2–6 s | vymaže displej (na uskladnění) a usne |
| > 6 s | smaže uložené WiFi údaje a restartuje (znovu se spustí AP) |

## Dotykové tlačítko (ESPink 2.x, patch 07)

Server (add-on od verze 0.21) umí obrazovku po dotyku a `patches/07-touch-button.patch` ji
přidává do firmwaru. Zapnuté je jen v prostředí `espink_v2_gdey075t7` (`-D ZO_TOUCH_PIN=13`,
`-D ZO_TOUCH_POWER_PIN=14` v `prepare.sh`); ostatní prostředí a binárky webového instalátoru
ho nemají. Sestavení a nahrání přes USB:

```bash
./prepare.sh
cd zivyobraz-fw
pio run -e espink_v2_gdey075t7 -t upload
```

Uložené obrázky jsou v LittleFS v datovém oddílu `spiffs` (první spuštění ho naformátuje).
Ukládá se jen obrázek vykreslený přímým streamováním do displeje; při stránkovaném režimu
(např. s `Rotate`) se neuloží a dotek se vždy ptá serveru.

Jak to funguje:

- **Zapojení** TTP223 (pájecí plošky A i B nepropojené = výstup HIGH po dobu doteku):
  výstup → GPIO13, napájení → GPIO14 (firmware ho drží v HIGH i v deep sleepu přes
  RTC hold – µŠup napájení spíná GPIO2, ve spánku je vypnuté), GND → GND. GPIO13 a 14
  jsou na konektoru µŠup SPI, jsou to RTC piny a nejsou to strapping piny. TTP223 bere
  1,5 µA (max 3 µA).
- **Probuzení**: vedle časovače ext1 `ANY_HIGH` na GPIO13. Do těla požadavku přidá
  `"system": {"wakeupReason": "button"}` (u všech požadavků tohoto probuzení, i `timestampCheck=0`).
- **Odpověď s obrazovkou po dotyku** má hlavičky `Screen: secondary`, `ScreenSeconds: <s>`
  (jak dlouho ji ukázat) a `ScreenMaxAge: <s>` (do jakého stáří ji smí deska ukázat znovu
  z paměti). Jiný `Timestamp` než u hlavního obsahu – **neukládat ho** jako Timestamp hlavního
  obrázku. Bez hlavičky `Screen` je to běžná odpověď (hlavní obsah).
- **Paměť**: oba obrázky (hlavní a po dotyku) jako surový snímek 800×480×1 bit (48 000 B)
  do LittleFS v nevyužitém datovém oddílu; hlavní jen při změně. V RTC paměti: co je na
  displeji, čas stažení obrazovky po dotyku a čas plánovaného probuzení.
- **Chování**: dotek na hlavní obrazovce → obrazovka po dotyku z paměti (je-li mladší než
  `ScreenMaxAge`), jinak Wi-Fi a dotaz se `wakeupReason`. Dotek na obrazovce po dotyku nebo
  uplynutí `ScreenSeconds` → hlavní obrázek z paměti bez Wi-Fi, spánek do plánovaného
  probuzení. Plánované probuzení během obrazovky po dotyku → běžný dotaz, a i při stejném
  `Timestamp` vykreslit hlavní obrázek (z paměti, nebo stažený).

## Podepsaná aktualizace vzduchem (patch 08)

Upstreamová OTA (`X-OTA-Update`) zůstává vypnutá (`ZO_DISABLE_OTA`). Místo ní firmware se
`-D ZO_SIGNED_OTA` (všechna tři naše prostředí) přijme jen binárku podepsanou naším klíčem –
podvržená odpověď v LAN ani upravená binárka neprojde.

- **Klíč**: `ota-key.pem` (ECDSA prime256v1). Když chybí, `prepare.sh` vytvoří nový a vypíše
  upozornění. **Zálohuj ho mimo repo** (správce hesel, šifrovaný disk). Bez něj nepůjde podepsat
  další firmware a desky s veřejným klíčem ze starého by se musely znovu nahrát přes USB.
  Veřejný klíč `ota-key.pub.pem` se zapéká do firmwaru (`src/ota_pubkey.h`, generuje `prepare.sh`).
  `build-addon.sh` bez `ota-key.pem` skončí chybou (nový klíč by nevytvořil).
- **ZO_BUILD**: id kódu = prvních 12 hex ze SHA-256 přes připnutý upstream commit, obsah
  `patches/*.patch` a `ota-key.pub.pem`. Stejný kód má stejné id u USB i OTA buildu, bez ohledu na
  IP serveru. `prepare.sh` ho vypíše a uloží do `zivyobraz-fw/.zo_build`.
- **Protokol**:
  1. Deska posílá v JSON na nejvyšší úrovni `"zoBuild": "<ZO_BUILD>"` a `"otaEnv": "<prostředí>"`
     (např. `espink_v2_gdey075t7`).
  2. Server v odpovědi na `timestampCheck=1` může poslat (i když se `Timestamp` nezměnil)
     `OtaUpdate: <velikost> <sha256 hex> <podpis hex>`; podpis = DER ECDSA P-256 přes SHA-256
     binárky (`openssl dgst -sha256 -sign ota-key.pem`), hex. Velikost musí být do velikosti OTA
     oddílu (ESPink 2.x 1,25 MB), sha 64 hex znaků, podpis nejvýš 72 B (144 hex). Jinak se
     hlavička ignoruje.
  3. Deska zavře spojení a stáhne `GET /ota/<otaEnv>` ze stejného hostu a portu s hlavičkou
     `X-API-Key`; server vrací binárku s `Content-Length` (bez chunked).
  4. Binárka jde rovnou do OTA oddílu a zároveň do SHA-256. Až po celé velikosti se porovná hash
     s hlavičkou a ověří podpis; teprve pak se oddíl aktivuje a deska restartuje. Při jakékoli
     chybě se zápis zahodí a deska pokračuje jako bez OTA (obrázek / spánek).
  5. Při probuzení dotykem (obrazovka po dotyku, patch 07) se OTA neprovádí – server ji nabídne
     znovu při běžném probuzení.
- **Podklady pro server**: `build-addon.sh` zapíše do `app/firmware/ota/` binárky `<env>.bin` a
  `ota.json` ve tvaru `{"<env>": {"build": "<ZO_BUILD>", "size": <int>, "sha256": "<hex>", "sig": "<hex>"}}`.
  Server má OTA nabízet jen desce, jejíž `zoBuild` se liší od `build` (jinak by ji stahovala při
  každém probuzení). Cílové add-ony jdou změnit proměnnou `ADDONS`.
- **Konfigurace přes NVS**: OTA binárka je neutrální (`homeassistant.local`, `8099`, heslo AP
  `zivyobraz` – hodnoty z `build-addon.sh`). Před aktivací nové binárky deska uloží právě
  používaný host, port a heslo AP do NVS (namespace `zocfg`); když to nejde, OTA zruší. Na začátku
  `setup()` neutrální binárka konfiguraci z NVS převezme. Binárka s vlastní konfigurací (webový
  instalátor, USB build s IP z `config.env`) má vždy přednost před NVS.
- **První nahrání musí být přes USB** (webový instalátor nebo `pio run -t upload`) firmwarem
  s patchem 08 – starší firmware hlavičce `OtaUpdate` nerozumí.
- Bez ochrany proti návratu ke starší verzi: podepsanou starší binárku deska přijme, o verzi
  rozhoduje server. Rollback po nefunkčním novém firmwaru firmware nemá (pak USB).

## Návrat na oficiální zivyobraz.eu

Buď nahraj oficiální firmware přes [webový instalátor](https://zivyobraz.eu), nebo sestav tento projekt bez `ZO_HOST`/`ZO_PORT` a bez `-D USE_CLIENT_HTTP`. Firmware pak použije výchozí `cdn.zivyobraz.eu:443` přes HTTPS.

## Protokol

Ověřeno ve zdrojovém kódu upstreamu (`src/http_client.cpp`, `src/main.cpp`, `src/image_handler.cpp`). Server musí odpovídat **přesně** takto:

**Požadavek** (zařízení → server):
- `POST /index.php?timestampCheck=1` při kontrole. Když jde o samostatné stažení obrázku, je to `timestampCheck=0`.
- Hlavičky: `Host: <ZO_HOST>`, `X-API-Key: <klíč uložený v NVS>`, `Content-Type: application/json`, `Connection: close`.
- Tělo je JSON:
  ```json
  {
    "fwVersion": "3.2", "apiVersion": "3.2", "buildDate": "...", "board": "ESPink_V35",
    "system":  { "cpuTemp": 41.0, "resetReason": "deepsleep", "vccVoltage": 3.98 },
    "network": { "ssid": "...", "rssi": -61, "mac": "AA:BB:CC:DD:EE:FF", "apRetries": 0,
                 "ipAddress": "192.168.1.50", "lastDownloadDuration": 812 },
    "display": { "type": "GDEY075Z08", "width": 800, "height": 480, "colorType": "3C",
                 "lastRefreshDuration": 17000 }
  }
  ```
  - `system.vccVoltage` je napětí baterie ve **voltech** (float).
  - `network.rssi` je síla signálu v **dBm** (int).
  - `lastDownloadDuration` a `lastRefreshDuration` jsou v **ms** a posílají se jen tehdy, když jsou větší než 0.
  - S patchem 08 navíc na nejvyšší úrovni `"zoBuild"` a `"otaEnv"` (řetězce), viz [Podepsaná aktualizace vzduchem](#podepsaná-aktualizace-vzduchem-patch-08).

**Odpověď** (server → zařízení):
- Stavový řádek musí začínat přesně `HTTP/1.1 200 OK` nebo `HTTP/1.0 200 OK`. Cokoli jiného zařízení bere jako chybu a usne na **120 s**.
- Hlavičky se hledají podle začátku řádku s rozlišením velkých a malých písmen. Hodnota se čte od pevné pozice, proto je nutný přesně jeden znak mezera za dvojtečkou:
  - `Timestamp: <int>` (`substring(11)`). Když se shoduje s hodnotou uloženou v RTC paměti, zařízení **nepřekresluje** a usne.
  - `PreciseSleep: <sekundy>` (`substring(14)`). Délka spánku. Bez této hlavičky zařízení spí 120 s. Ze spánku se odečte doba stahování a překreslení, nejvýš 60 s.
  - `Rotate: <int>` (volitelné). Jakákoli hodnota vypne přímé streamování a otočí obraz o 180°. **Nepoužívat**, rotaci dělá server.
  - Obrazovka po dotyku (jen náš server a firmware s patchem 07): `Screen: secondary`, `ScreenSeconds`, `ScreenMaxAge`, viz [Dotykové tlačítko](#dotykové-tlačítko-espink-2x-patch-07).
  - Volitelně `X-OTA-Update: <url>` (upstream firmware stáhne a nahraje firmware; **v našem sestavení vypnuto** přes `ZO_DISABLE_OTA` – po HTTP by šlo podvrhnout; místo ní je podepsaná `OtaUpdate: <velikost> <sha256> <podpis>`, viz [Podepsaná aktualizace vzduchem](#podepsaná-aktualizace-vzduchem-patch-08)), `PartialRefresh` (3C panel to neumí), `ForceWifiFullScan`, `ShowNoWifiError: 0|1`.
- **Tělo musí následovat hned za hlavičkami už v odpovědi na `timestampCheck=1`.** Firmware nechává spojení otevřené a obrázek z něj rovnou streamuje. Když `Timestamp` beze změny, tělo zahodí.
- `Transfer-Encoding: chunked` **není podporované**, protože tělo se čte jako surové bajty. Server musí poslat `Content-Length`.
- Když přímé streamování nejde použít, zařízení si obrázek stáhne znovu přes `timestampCheck=0`, případně i několikrát (stránkovaný režim). Server proto musí stejný obrázek vracet opakovaně, ne generovat nový.
- Formát obrázku se pozná podle prvních 2 bajtů těla. Před nimi může být nejvýš ~1 kB „smetí“.
  - **Z2** (doporučený): ASCII `Z2` a za ním bajty `(barva << 6) | počet`, kde počet je 1–63. Barvy: `0` bílá, `1` černá, `2` červená. Pixely jdou po řádcích v nativní orientaci panelu, tedy **800×480 na šířku**. Běh může přecházet přes konec řádku.
  - PNG: barvy se mapují podle prahu. Červená je, když `r ≥ 128`, `r > g+80` a `r > b+80`. Jinak se počítá jas `(77r+150g+29b)>>8` a hodnota ≤ 160 znamená černou.
  - Dále Z1 (1 bajt barvy a 1 bajt počtu) a Z3 (3 bity barvy a 5 bitů počtu).

## Bezpečnostní úpravy (patches/02-hardening.patch)

- `ZO_DISABLE_OTA` – hlavička `X-OTA-Update` se ignoruje. Spojení se serverem je
  nešifrované HTTP, takže by podvržená odpověď v LAN mohla nahrát cizí firmware.
  Firmware nahráváme přes USB, nebo podepsanou OTA (patch 08).
- `ZO_AP_PASSWORD` – vlastní heslo konfiguračního AP místo veřejně známého
  `zivyobraz` (z `config.local.env`, který se necommituje).

## Zastavené překreslení na baterii (patches/03, 04)

Příznak: na baterii panel po inverzním blikání a mazání (~10 s) přestane pracovat,
displej zůstane bílý a firmware po 20 s ohlásí vypršení čekání (`refresh_ms` ≈ 20 000
u `sensor.espink_baterie`). S připojeným USB se to neděje.

- `03-busy-timeout.patch` – limit čekání na dokončení překreslení 45 s místo 20 s
  (rezerva pro pomalejší překreslení v chladu; zastavený panel ale neopraví).
- `04-no-light-sleep-refresh.patch` + `-D ZO_NO_LIGHT_SLEEP_REFRESH` – během
  překreslení procesor neusíná do lehkého spánku (s USB se lehký spánek neuplatní,
  proto to tam fungovalo). Spotřeba během překreslení o něco vyšší.
