#!/bin/bash
#
# download.sh — Baixa imagens Batocera para todos os boards suportados
#
# Uso:
#   ./download.sh              Baixar todas as imagens
#   ./download.sh rpi          Baixar apenas Raspberry Pi
#   ./download.sh orangepi     Baixar apenas Orange Pi
#   ./download.sh odroid       Baixar apenas Odroid
#   ./download.sh rockchip     Baixar apenas Rock/Radxa
#   ./download.sh BOARD_ID     Baixar um board específico
#

set -eo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# -----------------------------------------------------------
# Catálogo de imagens
# Formato: BOARD_ID|PASTA|ARQUIVO|URL
# -----------------------------------------------------------
CATALOG=(
    # ── Raspberry Pi ──
    "rpi3|raspberrypi|batocera-bcm2837-43.1-20260530.img.gz|https://updates.batocera.org/bcm2837/stable/last/batocera-bcm2837-43.1-20260530.img.gz"
    "rpi4|raspberrypi|batocera-bcm2711-43.1-20260530.img.gz|https://updates.batocera.org/bcm2711/stable/last/batocera-bcm2711-43.1-20260530.img.gz"
    "rpi5|raspberrypi|batocera-bcm2712-43.1-20260529.img.gz|https://updates.batocera.org/bcm2712/stable/last/batocera-bcm2712-43.1-20260529.img.gz"

    # ── Orange Pi ──
    "orangepi3lts|orangepi|batocera-h6-orangepi-3-lts-40-20240813.img.gz|https://updates.batocera.org/orangepi-3-lts/stable/last/batocera-h6-orangepi-3-lts-40-20240813.img.gz"
    "orangepi4|orangepi|batocera-rk3399-orangepi4-lts-40-20240801.img.gz|https://updates.batocera.org/orangepi4-lts/stable/last/batocera-rk3399-orangepi4-lts-40-20240801.img.gz"
    "orangepi5|orangepi|batocera-rk3588-orangepi-5-42-20251015.img.gz|https://updates.batocera.org/orangepi-5/stable/last/batocera-rk3588-orangepi-5-42-20251015.img.gz"
    "orangepi5b|orangepi|batocera-rk3588-orangepi-5b-41-20241231.img.gz|https://updates.batocera.org/orangepi-5b/stable/last/batocera-rk3588-orangepi-5b-41-20241231.img.gz"
    "orangepi5plus|orangepi|batocera-rk3588-orangepi-5-plus-41-20241231.img.gz|https://updates.batocera.org/orangepi-5-plus/stable/last/batocera-rk3588-orangepi-5-plus-41-20241231.img.gz"
    "orangepi5pro|orangepi|batocera-rk3588-orangepi-5-pro-41-20241231.img.gz|https://updates.batocera.org/orangepi-5-pro/stable/last/batocera-rk3588-orangepi-5-pro-41-20241231.img.gz"

    # ── Odroid ──
    "odroidc2|odroid|batocera-s905-odroidc2-39-20240303.img.gz|https://updates.batocera.org/odroidc2/stable/last/batocera-s905-odroidc2-39-20240303.img.gz"
    "odroidc4|odroid|batocera-s905gen3-odroidc4-39-20240303.img.gz|https://updates.batocera.org/odroidc4/stable/last/batocera-s905gen3-odroidc4-39-20240303.img.gz"
    "odroidn2|odroid|batocera-s922x-odroidn2-43-20260507.img.gz|https://updates.batocera.org/odroidn2/stable/last/batocera-s922x-odroidn2-43-20260507.img.gz"
    "odroidn2plus|odroid|batocera-s922x-odroidn2plus-43.1-20260601.img.gz|https://updates.batocera.org/odroidn2plus/stable/last/batocera-s922x-odroidn2plus-43.1-20260601.img.gz"
    "odroidxu4|odroid|batocera-xu4-odroidxu4-43.1-20260530.img.gz|https://updates.batocera.org/odroidxu4/stable/last/batocera-xu4-odroidxu4-43.1-20260530.img.gz"

    # ── Rock / Radxa / Pine64 ──
    "rock5b|rockchip|batocera-rk3588-rock-5b-42-20251015.img.gz|https://updates.batocera.org/rock-5b/stable/last/batocera-rk3588-rock-5b-42-20251015.img.gz"
    "rock5a|rockchip|batocera-rk3588-rock-5a-41-20241231.img.gz|https://updates.batocera.org/rock-5a/stable/last/batocera-rk3588-rock-5a-41-20241231.img.gz"
    "rock5c|rockchip|batocera-rk3588-rock-5c-41-20241231.img.gz|https://updates.batocera.org/rock-5c/stable/last/batocera-rk3588-rock-5c-41-20241231.img.gz"
    "rockpro64|rockchip|batocera-rk3399-rockpro64-40-20240801.img.gz|https://updates.batocera.org/rockpro64/stable/last/batocera-rk3399-rockpro64-40-20240801.img.gz"

    # ── x86/x64 ──
    "x86|x86|batocera-x86-30-20210302.img.gz|https://updates.batocera.org/x86_64/stable/last/batocera-x86-30-20210302.img.gz"
)

# -----------------------------------------------------------
# Funções
# -----------------------------------------------------------
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
CYAN='\033[0;36m'
NC='\033[0m'

info()  { echo -e "${CYAN}[INFO]${NC} $*"; }
ok()    { echo -e "${GREEN}[OK]${NC} $*"; }
skip()  { echo -e "${YELLOW}[SKIP]${NC} $*"; }
err()   { echo -e "${RED}[ERRO]${NC} $*" >&2; }

download_entry() {
    local entry="$1"
    local board_id folder filename url
    IFS='|' read -r board_id folder filename url <<< "$entry"

    local dest_dir="$SCRIPT_DIR/$folder"
    local dest_file="$dest_dir/$filename"

    mkdir -p "$dest_dir"

    if [[ -f "$dest_file" ]]; then
        local size
        size=$(du -h "$dest_file" | cut -f1)
        skip "$board_id — $filename ($size) já existe"
        return 0
    fi

    info "Baixando $board_id → $folder/$filename"
    if wget -c --show-progress -O "$dest_file" "$url"; then
        ok "$board_id — concluído"
    else
        err "$board_id — falha no download"
        rm -f "$dest_file"
        return 1
    fi
}

list_catalog() {
    echo ""
    echo "╔═══════════════════════════════════════════════════════════╗"
    echo "║       Catálogo de Imagens Batocera Disponíveis            ║"
    echo "╚═══════════════════════════════════════════════════════════╝"
    echo ""
    printf "  %-14s %-12s %-50s %s\n" "BOARD" "PASTA" "ARQUIVO" "STATUS"
    printf "  %-14s %-12s %-50s %s\n" "──────────────" "────────────" "──────────────────────────────────────────────────" "──────"
    for entry in "${CATALOG[@]}"; do
        local board_id folder filename url
        IFS='|' read -r board_id folder filename url <<< "$entry"
        local status="falta"
        if [[ -f "$SCRIPT_DIR/$folder/$filename" ]]; then
            local size
            size=$(du -h "$SCRIPT_DIR/$folder/$filename" | cut -f1)
            status="OK ($size)"
        fi
        printf "  %-14s %-12s %-50s %s\n" "$board_id" "$folder/" "$filename" "$status"
    done
    echo ""
}

show_help() {
    cat <<EOF
Uso: $0 [FILTRO]

FILTROS:
  (vazio)       Baixar todas as imagens
  rpi           Apenas Raspberry Pi (3B/3B+, 4B, 5)
  orangepi      Apenas Orange Pi (3 LTS, 4, 5, 5B, 5 Plus, 5 Pro)
  odroid        Apenas Odroid (C2, C4, N2, N2+, XU4)
  rockchip      Apenas Rock/Radxa (5A, 5B, 5C, Pro64)
  x86           Apenas PC x86/x64
  BOARD_ID      Um board específico (ex: orangepi5, rpi4, odroidn2plus)
  --list        Listar catálogo com status
  --help        Mostrar esta ajuda

EXEMPLOS:
  $0                    # Baixar tudo (~30GB)
  $0 rpi                # Baixar RPi 3/4/5 (~6GB)
  $0 orangepi5          # Baixar só Orange Pi 5
  $0 --list             # Ver o que tem e o que falta

ESTRUTURA DE DESTINO:
  images/
  ├── raspberrypi/      # bcm2837, bcm2711, bcm2712
  ├── orangepi/         # h6, rk3399, rk3588
  ├── odroid/           # s905, s905gen3, s922x, xu4
  ├── rockchip/         # rk3588, rk3399
  └── x86/              # x86_64
EOF
}

# -----------------------------------------------------------
# Main
# -----------------------------------------------------------
FILTER="${1:-all}"

case "$FILTER" in
    --help|-h)
        show_help
        exit 0
        ;;
    --list|-l)
        list_catalog
        exit 0
        ;;
esac

echo ""
echo "╔═══════════════════════════════════════════════════════╗"
echo "║     FINTENDO — Download de Imagens Batocera           ║"
echo "╚═══════════════════════════════════════════════════════╝"
echo ""

DOWNLOADED=0
SKIPPED=0
FAILED=0

for entry in "${CATALOG[@]}"; do
    local_board_id=$(echo "$entry" | cut -d'|' -f1)
    local_folder=$(echo "$entry" | cut -d'|' -f2)

    # Aplicar filtro
    case "$FILTER" in
        all)
            ;; # sem filtro
        rpi|raspberrypi)
            [[ "$local_folder" == "raspberrypi" ]] || continue ;;
        orangepi)
            [[ "$local_folder" == "orangepi" ]] || continue ;;
        odroid)
            [[ "$local_folder" == "odroid" ]] || continue ;;
        rockchip|rock)
            [[ "$local_folder" == "rockchip" ]] || continue ;;
        x86)
            [[ "$local_folder" == "x86" ]] || continue ;;
        *)
            # Filtro por board_id específico
            [[ "$local_board_id" == "$FILTER" ]] || continue ;;
    esac

    if download_entry "$entry"; then
        # Checa se foi skip ou download
        local_filename=$(echo "$entry" | cut -d'|' -f3)
        if [[ -f "$SCRIPT_DIR/$local_folder/$local_filename" ]]; then
            DOWNLOADED=$((DOWNLOADED + 1))
        fi
    else
        FAILED=$((FAILED + 1))
    fi
done

echo ""
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo "  Concluído. Total processados: $((DOWNLOADED + FAILED))"
if [[ $FAILED -gt 0 ]]; then
    err "$FAILED downloads falharam"
fi
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
