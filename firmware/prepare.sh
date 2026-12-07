#!/usr/bin/env bash
# Připraví firmware Živý obraz pro ESPink v3.6 / 2.x + GDEY075Z08 (a 2.x + GDEY075T7) s lokálním serverem.
#  1. naklonuje / aktualizuje upstream zivyobraz-fw na připnutý commit
#  2. aplikuje patche z ./patches (host/port serveru, vypnutá OTA na pokyn
#     serveru, vlastní heslo konfiguračního AP, delší limit překreslení,
#     bez lehkého spánku při překreslení, konfigurace přepsatelná instalátorem,
#     dotykové tlačítko, podepsaná OTA)
#     + vygeneruje src/ota_pubkey.h z ota-key.pem (soukromý klíč pro podepisování OTA;
#     chybí-li, vytvoří se – ZÁLOHOVAT) a ZO_BUILD (id kódu)
#  3. přidá PlatformIO prostředí espink_v36_gdey075z08 s hodnotami z config.env
#
# Serial = UART0 (převodník CH343 na USB-C): logy i Improv (Wi-Fi z webového
# instalátoru) jdou přes kabel; nativní USB ESP32-S3 na desce vyvedené není.
#
# Hodnoty z config.env (a heslo AP z config.local.env) lze přebít proměnnými prostředí:
#   ZO_HOST=192.168.1.20 ./prepare.sh
set -euo pipefail

cd "$(dirname "$0")"

UPSTREAM_URL="https://github.com/MultiTricker/zivyobraz-fw.git"
# Připnutý upstream commit (FW 3.2, 2026-08-14). Při aktualizaci změň a ověř, že patche sedí.
UPSTREAM_COMMIT="3d7a5a518df8deec32d5f53bd784c099857deeb8"
SRC_DIR="zivyobraz-fw"
ENV_NAME="espink_v36_gdey075z08"
ENV_NAME_V2="espink_v2_gdey075z08"  # starší ESPink 2.x se stejným displejem
ENV_NAME_V2_T7="espink_v2_gdey075t7"  # ESPink 2.x + GDEY075T7 (černobílý režim, rychlé překreslení)

# Konfigurace: config.env, ale proměnné prostředí mají přednost
_env_host="${ZO_HOST:-}"
_env_port="${ZO_PORT:-}"
_env_ap="${ZO_AP_PASSWORD:-}"
# shellcheck source=config.env
source ./config.env
ZO_HOST="${_env_host:-$ZO_HOST}"
ZO_PORT="${_env_port:-$ZO_PORT}"

# Tajné hodnoty (necommitují se): config.local.env
# ZO_AP_PASSWORD = heslo konfiguračního AP (WPA2, min. 8 znaků); firmware ho
# ukáže na displeji, když AP spustí. Chybí-li, vygeneruje se náhodné.
if [[ -z "$_env_ap" && ! -f config.local.env ]]; then
  printf '# Necommitovat (je v .gitignore)\nZO_AP_PASSWORD=%s\n' "$(tr -dc 'a-km-z2-9' </dev/urandom | head -c 12)" > config.local.env
  chmod 600 config.local.env
  echo "Vytvořen config.local.env s náhodným heslem AP"
fi
# shellcheck source=/dev/null
[[ -n "$_env_ap" ]] && ZO_AP_PASSWORD="$_env_ap" || source ./config.local.env
if [[ ${#ZO_AP_PASSWORD} -lt 8 || "$ZO_AP_PASSWORD" =~ [\"\\] ]]; then
  echo "ZO_AP_PASSWORD musí mít aspoň 8 znaků a nesmí obsahovat \" ani \\" >&2
  exit 1
fi

if [[ -z "$ZO_HOST" || ! "$ZO_PORT" =~ ^[0-9]+$ ]]; then
  echo "Chybí nebo je neplatné ZO_HOST/ZO_PORT (config.env)" >&2
  exit 1
fi

# Klíč pro podepsanou OTA (patch 08): soukromý se necommituje, veřejný jde do firmwaru
OTA_KEY="ota-key.pem"
OTA_PUB="ota-key.pub.pem"
if [[ ! -f "$OTA_KEY" ]]; then
  (umask 077 && openssl ecparam -name prime256v1 -genkey -noout -out "$OTA_KEY")
  chmod 600 "$OTA_KEY"
  echo "!!! Vytvořen nový podpisový klíč OTA: $(pwd)/$OTA_KEY" >&2
  echo "!!! ZÁLOHUJ ho mimo repo (je v .gitignore). Bez něj nepůjde podepsat další firmware" >&2
  echo "!!! a všechny desky by se musely znovu nahrát přes USB." >&2
fi
openssl ec -in "$OTA_KEY" -pubout -out "$OTA_PUB" 2>/dev/null

if [[ ! -d "$SRC_DIR/.git" ]]; then
  git clone --quiet "$UPSTREAM_URL" "$SRC_DIR"
fi

# Vždy začni z čistého připnutého stavu (zahodí lokální úpravy ve $SRC_DIR!)
git -C "$SRC_DIR" fetch --quiet origin "$UPSTREAM_COMMIT" 2>/dev/null || git -C "$SRC_DIR" fetch --quiet origin
git -C "$SRC_DIR" checkout --quiet --force "$UPSTREAM_COMMIT"
git -C "$SRC_DIR" clean --quiet -fd -e .pio

for p in patches/*.patch; do
  git -C "$SRC_DIR" apply --whitespace=nowarn "../$p"
  echo "Patch: $p"
done

# Veřejný klíč pro ověření podpisu OTA ve firmwaru (src/signed_ota.cpp)
{
  echo "// Vygenerováno ../prepare.sh z ../ota-key.pub.pem – needitovat"
  echo "#pragma once"
  echo "static const char OTA_PUBKEY_PEM[] ="
  sed 's/.*/    "&\\n"/' "$OTA_PUB"
  echo "    ;"
} > "$SRC_DIR/src/ota_pubkey.h"

# ZO_BUILD = id kódu: stejný upstream, patche a klíč => stejné id (USB i OTA build, bez ohledu na IP)
ZO_BUILD=$( { echo "$UPSTREAM_COMMIT"; cat patches/*.patch "$OTA_PUB"; } | sha256sum | cut -c1-12)
echo "$ZO_BUILD" > "$SRC_DIR/.zo_build"
echo "ZO_BUILD: $ZO_BUILD"

cat >> "$SRC_DIR/platformio.ini" <<INI

# ---------------------------------------------------------------------------
# Přidáno ../prepare.sh – LaskaKit ESPink v3.6 (ESP32-S3-WROOM-1-N16R8)
# + Good Display GDEY075Z08 (7.5" 800x480 černá/bílá/červená), lokální server
# ---------------------------------------------------------------------------
[env:${ENV_NAME}]
board = esp32-s3-devkitc-1
board_upload.flash_size = 16MB
board_build.partitions = default_16MB.csv
board_build.arduino.memory_type = qio_opi
build_flags =
    -D BOARD_TYPE=ESPink_V35
    -D DISPLAY_TYPE=GDEY075Z08
    -D COLOR_TYPE=3C
    -D USE_CLIENT_HTTP
    -D ZO_HOST=\\"${ZO_HOST}\\"
    -D ZO_PORT=${ZO_PORT}
    -D ZO_DISABLE_OTA
    -D ZO_SIGNED_OTA
    -D ZO_BUILD=\\"${ZO_BUILD}\\"
    -D ZO_OTA_ENV=\\"${ENV_NAME}\\"
    -D ZO_NO_LIGHT_SLEEP_REFRESH
    -D ZO_AP_PASSWORD=\\"${ZO_AP_PASSWORD}\\"
    -D BOARD_HAS_PSRAM
    -D ARDUINO_USB_MODE=1
    -D ARDUINO_USB_CDC_ON_BOOT=0
lib_deps =
    \${common.lib_deps_builtin}
    \${common.lib_deps}
lib_ignore = \${common.lib_ignore}

# LaskaKit ESPink 2.x (ESP32-WROOM-32, UART přes převodník) + GDEY075Z08
[env:${ENV_NAME_V2}]
board = esp32dev
build_flags =
    -D BOARD_TYPE=ESPink_V2
    -D DISPLAY_TYPE=GDEY075Z08
    -D COLOR_TYPE=3C
    -D USE_CLIENT_HTTP
    -D ZO_HOST=\\"${ZO_HOST}\\"
    -D ZO_PORT=${ZO_PORT}
    -D ZO_DISABLE_OTA
    -D ZO_SIGNED_OTA
    -D ZO_BUILD=\\"${ZO_BUILD}\\"
    -D ZO_OTA_ENV=\\"${ENV_NAME_V2}\\"
    -D ZO_NO_LIGHT_SLEEP_REFRESH
    -D ZO_AP_PASSWORD=\\"${ZO_AP_PASSWORD}\\"
lib_deps =
    \${common.lib_deps_builtin}
    \${common.lib_deps}
lib_ignore = \${common.lib_ignore}

# LaskaKit ESPink 2.x + Good Display GDEY075T7 (7.5" 800x480, černobílý režim –
# překreslení za pár sekund místo ~25 s u 3barevného GDEY075Z08). Add-on musí mít
# u panelu nastavené Barvy displeje = černobílý (červená -> černá).
# Dotykové tlačítko TTP223 (patch 07) na konektoru µŠup SPI: výstup GPIO13, napájení GPIO14.
[env:${ENV_NAME_V2_T7}]
board = esp32dev
build_flags =
    -D BOARD_TYPE=ESPink_V2
    -D DISPLAY_TYPE=GDEY075T7BW
    -D COLOR_TYPE=BW
    -D ZO_TOUCH_PIN=13
    -D ZO_TOUCH_POWER_PIN=14
    -D USE_CLIENT_HTTP
    -D ZO_HOST=\\"${ZO_HOST}\\"
    -D ZO_PORT=${ZO_PORT}
    -D ZO_DISABLE_OTA
    -D ZO_SIGNED_OTA
    -D ZO_BUILD=\\"${ZO_BUILD}\\"
    -D ZO_OTA_ENV=\\"${ENV_NAME_V2_T7}\\"
    -D ZO_NO_LIGHT_SLEEP_REFRESH
    -D ZO_AP_PASSWORD=\\"${ZO_AP_PASSWORD}\\"
lib_deps =
    \${common.lib_deps_builtin}
    \${common.lib_deps}
lib_ignore = \${common.lib_ignore}
INI

echo "Hotovo: server http://${ZO_HOST}:${ZO_PORT}, prostředí ${ENV_NAME}, ${ENV_NAME_V2} a ${ENV_NAME_V2_T7}"
echo "Sestavení:  cd ${SRC_DIR} && pio run -e ${ENV_NAME}"
echo "Nahrání:    cd ${SRC_DIR} && pio run -e ${ENV_NAME} -t upload"
