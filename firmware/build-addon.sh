#!/usr/bin/env bash
# Sestaví firmware pro webový instalátor add-onu ESPink Server – pro ESPink v3.6
# (ESP32-S3) i starší ESPink 2.x (ESP32); instalátor vybere podle připojeného čipu.
# Binárky jsou neutrální (bez IP adresy a hesla AP) – add-on při stažení přepíše
# blok ZOCFG1 (patch 05) hodnotami ze své stránky Instalace.
# Navíc podepsané OTA binárky všech prostředí (patch 08) do app/firmware/ota/<env>.bin
# + ota.json (build, size, sha256, sig) – podpis soukromým klíčem ota-key.pem.
#   PIO=/cesta/k/pio ./build-addon.sh
#   ADDONS="/jiny/addon" ./build-addon.sh   (cílové add-ony, výchozí ../espink_server ../espink_dev)
set -euo pipefail
cd "$(dirname "$0")"
PIO="${PIO:-pio}"
ADDONS="${ADDONS:-../espink_server ../espink_dev}"
OTA_KEY="ota-key.pem"
# prepare.sh by chybějící klíč vytvořil nový – tady to musí být ten zálohovaný
if [[ ! -f "$OTA_KEY" ]]; then
  echo "Chybí $OTA_KEY (soukromý klíč pro podpis OTA) – obnov ho ze zálohy" >&2
  exit 1
fi
ZO_HOST=homeassistant.local ZO_PORT=8099 ZO_AP_PASSWORD=zivyobraz ./prepare.sh
BOOT_APP0="$HOME/.platformio/packages/framework-arduinoespressif32/tools/partitions/boot_app0.bin"
# prostředí PlatformIO -> podadresář v app/firmware (= chipFamily v manifestu)
declare -A CHIPS=([espink_v36_gdey075z08]=esp32s3 [espink_v2_gdey075z08]=esp32)
# OTA i pro prostředí mimo instalátor
OTA_ENVS=(espink_v36_gdey075z08 espink_v2_gdey075z08 espink_v2_gdey075t7)
ZO_BUILD="$(cat zivyobraz-fw/.zo_build)"
for env in "${OTA_ENVS[@]}"; do
  (cd zivyobraz-fw && "$PIO" run -e "$env")
done
for addon in $ADDONS; do
  out="$addon/app/firmware"
  rm -f "$out"/*.bin
  for env in "${!CHIPS[@]}"; do
    B="zivyobraz-fw/.pio/build/$env"
    mkdir -p "$out/${CHIPS[$env]}"
    cp "$B/bootloader.bin" "$B/partitions.bin" "$B/firmware.bin" "$out/${CHIPS[$env]}/"
    cp "$BOOT_APP0" "$out/${CHIPS[$env]}/boot_app0.bin"
  done
  {
    echo "{"
    echo "  \"firmware\": \"$(grep -o 'firmware = "[^"]*"' zivyobraz-fw/src/main.cpp | cut -d'"' -f2)\","
    echo "  \"upstream\": \"$(git -C zivyobraz-fw rev-parse --short HEAD)\","
    echo "  \"patches\": [$(ls patches/*.patch | xargs -n1 basename | sed 's/.*/"&"/' | paste -sd,)],"
    echo "  \"boards\": [\"ESPink v3.6 (ESP32-S3)\", \"ESPink 2.x (ESP32)\"],"
    echo "  \"built\": \"$(date -Iseconds)\""
    echo "}"
  } > "$out/build.json"

  # podepsané OTA binárky; podpis = DER ECDSA P-256 přes SHA-256 binárky, hex
  rm -rf "$out/ota"
  mkdir -p "$out/ota"
  sep=""
  {
    echo "{"
    for env in "${OTA_ENVS[@]}"; do
      bin="$out/ota/$env.bin"
      cp "zivyobraz-fw/.pio/build/$env/firmware.bin" "$bin"
      size=$(stat -c %s "$bin")
      sha=$(sha256sum "$bin" | cut -d' ' -f1)
      sig=$(openssl dgst -sha256 -sign "$OTA_KEY" "$bin" | od -An -v -tx1 | tr -d ' \n')
      printf '%s  "%s": {"build": "%s", "size": %s, "sha256": "%s", "sig": "%s"}' \
        "$sep" "$env" "$ZO_BUILD" "$size" "$sha" "$sig"
      sep=$',\n'
    done
    printf '\n}\n'
  } > "$out/ota/ota.json"
done
echo "Firmware zkopírován do add-onů ($ADDONS): app/firmware/esp32s3, app/firmware/esp32, app/firmware/ota (ZO_BUILD $ZO_BUILD)"
