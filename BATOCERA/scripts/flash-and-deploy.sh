#!/bin/bash
#
# flash-and-deploy.sh
# Grava imagem Batocera no SD card e faz deploy dos dados migrados
#
# Fluxo:
#   1. Selecionar board (RPi 3B+, RPi 5, Orange Pi 4 Pro)
#   2. Detectar SD card
#   3. Gravar imagem (dd ou pv)
#   4. Montar partição SHARE
#   5. Copiar dados migrados (ROMs, BIOS, saves, configs)
#   6. Desmontar
#
# IMPORTANTE: Este script precisa de sudo para gravar no SD e montar partições
#
# Uso:
#   sudo ./flash-and-deploy.sh              # Modo interativo
#   sudo ./flash-and-deploy.sh --board rpi3bplus --device /dev/sdX
#   sudo ./flash-and-deploy.sh --deploy-only --device /dev/sdX
#

set -eo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(dirname "$SCRIPT_DIR")"
FINTENDO_ROOT="$(dirname "$PROJECT_ROOT")"
IMAGES_ROOT="$FINTENDO_ROOT/images"

# -----------------------------------------------------------
# Cores para output
# -----------------------------------------------------------
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
CYAN='\033[0;36m'
NC='\033[0m' # No Color

info()  { echo -e "${CYAN}[INFO]${NC} $*"; }
ok()    { echo -e "${GREEN}[OK]${NC} $*"; }
warn()  { echo -e "${YELLOW}[AVISO]${NC} $*"; }
error() { echo -e "${RED}[ERRO]${NC} $*" >&2; }

# -----------------------------------------------------------
# Mapeamento de boards e imagens
# -----------------------------------------------------------
declare -A BOARD_IMAGES=(
    # Raspberry Pi
    ["rpi3"]="raspberrypi/batocera-bcm2837-43.1-20260530.img.gz"
    ["rpi3bplus"]="raspberrypi/batocera-bcm2837-43.1-20260530.img.gz"
    ["rpi4"]="raspberrypi/batocera-bcm2711-43.1-20260530.img.gz"
    ["rpi5"]="raspberrypi/batocera-bcm2712-43.1-20260529.img.gz"
    # Orange Pi
    ["orangepi3lts"]="orangepi/batocera-h6-orangepi-3-lts-40-20240813.img.gz"
    ["orangepi4pro"]="orangepi/batocera-rk3399-orangepi4-lts-40-20240801.img.gz"
    ["orangepi4lts"]="orangepi/batocera-rk3399-orangepi4-lts-40-20240801.img.gz"
    ["orangepi5"]="orangepi/batocera-rk3588-orangepi-5-42-20251015.img.gz"
    ["orangepi5b"]="orangepi/batocera-rk3588-orangepi-5b-41-20241231.img.gz"
    ["orangepi5plus"]="orangepi/batocera-rk3588-orangepi-5-plus-41-20241231.img.gz"
    ["orangepi5pro"]="orangepi/batocera-rk3588-orangepi-5-pro-41-20241231.img.gz"
    # Odroid
    ["odroidc2"]="odroid/batocera-s905-odroidc2-39-20240303.img.gz"
    ["odroidc4"]="odroid/batocera-s905gen3-odroidc4-39-20240303.img.gz"
    ["odroidn2"]="odroid/batocera-s922x-odroidn2-43-20260507.img.gz"
    ["odroidn2plus"]="odroid/batocera-s922x-odroidn2plus-43.1-20260601.img.gz"
    ["odroidxu4"]="odroid/batocera-xu4-odroidxu4-43.1-20260530.img.gz"
    # Rock Pi / Radxa
    ["rock5b"]="rockchip/batocera-rk3588-rock-5b-42-20251015.img.gz"
    ["rock5a"]="rockchip/batocera-rk3588-rock-5a-41-20241231.img.gz"
    ["rock5c"]="rockchip/batocera-rk3588-rock-5c-41-20241231.img.gz"
    ["rockpro64"]="rockchip/batocera-rk3399-rockpro64-40-20240801.img.gz"
    # Banana Pi
    ["bananapi"]="rockchip/batocera-rk3588-rock-5b-42-20251015.img.gz"
    # x86/x64 (PC genérico)
    ["x86"]="x86/batocera-x86-30-20210302.img.gz"
)

declare -A BOARD_NAMES=(
    ["rpi3"]="Raspberry Pi 3B"
    ["rpi3bplus"]="Raspberry Pi 3B+"
    ["rpi4"]="Raspberry Pi 4B"
    ["rpi5"]="Raspberry Pi 5"
    ["orangepi3lts"]="Orange Pi 3 LTS"
    ["orangepi4pro"]="Orange Pi 4 Pro"
    ["orangepi4lts"]="Orange Pi 4 LTS"
    ["orangepi5"]="Orange Pi 5"
    ["orangepi5b"]="Orange Pi 5B"
    ["orangepi5plus"]="Orange Pi 5 Plus"
    ["orangepi5pro"]="Orange Pi 5 Pro"
    ["odroidc2"]="Odroid C2"
    ["odroidc4"]="Odroid C4"
    ["odroidn2"]="Odroid N2"
    ["odroidn2plus"]="Odroid N2+"
    ["odroidxu4"]="Odroid XU4"
    ["rock5b"]="Rock 5B (Radxa)"
    ["rock5a"]="Rock 5A (Radxa)"
    ["rock5c"]="Rock 5C (Radxa)"
    ["rockpro64"]="RockPro64 (Pine64)"
    ["bananapi"]="Banana Pi (RK3588)"
    ["x86"]="PC x86/x64"
)

declare -A BOARD_NOTES=(
    ["rpi3"]="BCM2837, Cortex-A53 4x 1.2GHz, 1GB. Roda até PSX/N64."
    ["rpi3bplus"]="BCM2837B0, Cortex-A53 4x 1.4GHz, 1GB. WiFi 5GHz, Gigabit."
    ["rpi4"]="BCM2711, Cortex-A72 4x 1.5GHz. Roda PSP, Dreamcast, N64 full."
    ["rpi5"]="BCM2712, Cortex-A76 4x 2.4GHz. PSP/Dreamcast/Saturn perfeitos."
    ["orangepi3lts"]="Allwinner H6, Cortex-A53 4x 1.8GHz, 2GB. WiFi integrado."
    ["orangepi4pro"]="RK3399, A72+A53 6-core, 4GB. Excelente custo-benefício."
    ["orangepi4lts"]="RK3399, A72+A53 6-core. Mesma imagem do Orange Pi 4 Pro."
    ["orangepi5"]="RK3588S, 8-core, até 32GB. Monstro. GameCube/Wii parcial."
    ["orangepi5b"]="RK3588S + eMMC integrado. Performance igual ao OPi5."
    ["orangepi5plus"]="RK3588, dual HDMI, NVMe. Top de linha Orange Pi."
    ["orangepi5pro"]="RK3588S, WiFi 6, BT 5.0. Versão premium do OPi5."
    ["odroidc2"]="Amlogic S905, Cortex-A53, 2GB. Equivalente ao RPi3."
    ["odroidc4"]="Amlogic S905X3, Cortex-A55, 4GB. Bom para até PSX/N64."
    ["odroidn2"]="Amlogic S922X, A73+A53, 4GB. Dreamcast/PSP/Saturn."
    ["odroidn2plus"]="S922X com clock maior. Melhor Odroid para retrogaming."
    ["odroidxu4"]="Exynos 5422, A15+A7, 2GB. Board legado mas capaz."
    ["rock5b"]="RK3588, 8-core, NVMe, até 16GB. Equivalente ao OPi5 Plus."
    ["rock5a"]="RK3588S, compacta. Ótima alternativa ao OPi5."
    ["rock5c"]="RK3588S, formato RPi. Drop-in replacement."
    ["rockpro64"]="RK3399, 4GB. Equivalente ao Orange Pi 4."
    ["bananapi"]="Verificar modelo exato. Imagem genérica RK3588."
    ["x86"]="Qualquer PC x86/x64. Imagem antiga (v30). Melhor usar USB boot."
)

# -----------------------------------------------------------
# Parse de argumentos
# -----------------------------------------------------------
BOARD=""
DEVICE=""
DEPLOY_ONLY=0
SKIP_FLASH=0
NO_CONFIRM=0

while [[ $# -gt 0 ]]; do
    case "$1" in
        --board)
            BOARD="$2"; shift 2 ;;
        --device)
            DEVICE="$2"; shift 2 ;;
        --deploy-only)
            DEPLOY_ONLY=1; shift ;;
        --skip-flash)
            SKIP_FLASH=1; shift ;;
        --yes|-y)
            NO_CONFIRM=1; shift ;;
        --help|-h)
            cat <<EOF
Uso: sudo $0 [OPÇÕES]

OPÇÕES:
  --board BOARD       Board alvo (ver lista abaixo)
  --device /dev/sdX   Dispositivo SD card
  --deploy-only       Apenas copiar dados (SD já tem Batocera gravado e bootado)
  --skip-flash        Pular gravação, só fazer deploy
  --yes, -y           Não pedir confirmação
  --help, -h          Mostrar esta ajuda

BOARDS DISPONÍVEIS:
  rpi3, rpi3bplus, rpi4, rpi5,
  orangepi3lts, orangepi4pro, orangepi4lts, orangepi5, orangepi5b, orangepi5plus, orangepi5pro,
  odroidc2, odroidc4, odroidn2, odroidn2plus, odroidxu4,
  rock5b, rock5a, rock5c, rockpro64, bananapi, x86

EXEMPLOS:
  sudo $0                                    # Modo interativo
  sudo $0 --board rpi3bplus --device /dev/sdc
  sudo $0 --deploy-only --device /dev/sdc    # Só copiar dados

FLUXO RECOMENDADO:
  1. sudo $0 --board rpi3bplus --device /dev/sdX
     (grava imagem + avisa para fazer primeiro boot)
  2. Inserir SD no board, ligar, esperar 2min, desligar
  3. Inserir SD no PC novamente
  4. sudo $0 --deploy-only --device /dev/sdX
     (copia ROMs, BIOS, saves, configs)

EOF
            exit 0 ;;
        *)
            error "Opção desconhecida: $1"
            exit 1 ;;
    esac
done

# -----------------------------------------------------------
# Verificar root
# -----------------------------------------------------------
if [[ $EUID -ne 0 ]]; then
    error "Este script precisa de sudo/root para gravar no SD card"
    echo "  Uso: sudo $0 $*"
    exit 1
fi

# -----------------------------------------------------------
# Detectar usuário real (para manter ownership correta)
# -----------------------------------------------------------
REAL_USER="${SUDO_USER:-$USER}"
REAL_UID=$(id -u "$REAL_USER" 2>/dev/null || echo 1000)
REAL_GID=$(id -g "$REAL_USER" 2>/dev/null || echo 1000)

# -----------------------------------------------------------
# Selecionar board (se não informado)
# -----------------------------------------------------------
if [[ -z "$BOARD" && $DEPLOY_ONLY -eq 0 ]]; then
    echo ""
    echo "╔═══════════════════════════════════════════════════════╗"
    echo "║      FINTENDO -- Flash & Deploy Batocera              ║"
    echo "╚═══════════════════════════════════════════════════════╝"
    echo ""
    echo "Selecione o board de destino:"
    echo ""
    echo "  ── Raspberry Pi ──────────────────────────────────────"
    echo "   1) Raspberry Pi 3B           (A53, 1GB)"
    echo "   2) Raspberry Pi 3B+          (A53, 1GB, WiFi 5GHz)"
    echo "   3) Raspberry Pi 4B           (A72, 1-8GB)"
    echo "   4) Raspberry Pi 5            (A76, 1-8GB)"
    echo ""
    echo "  ── Orange Pi ─────────────────────────────────────────"
    echo "   5) Orange Pi 3 LTS           (H6, 2GB)"
    echo "   6) Orange Pi 4 Pro / 4 LTS   (RK3399, 4GB)"
    echo "   7) Orange Pi 5               (RK3588S, 4-32GB)"
    echo "   8) Orange Pi 5B              (RK3588S + eMMC)"
    echo "   9) Orange Pi 5 Plus          (RK3588, dual HDMI)"
    echo "  10) Orange Pi 5 Pro           (RK3588S, WiFi 6)"
    echo ""
    echo "  ── Odroid ────────────────────────────────────────────"
    echo "  11) Odroid C2                  (S905, 2GB)"
    echo "  12) Odroid C4                  (S905X3, 4GB)"
    echo "  13) Odroid N2                  (S922X, 4GB)"
    echo "  14) Odroid N2+                 (S922X, 4GB)"
    echo "  15) Odroid XU4                 (Exynos 5422, 2GB)"
    echo ""
    echo "  ── Rock Pi / Radxa / Outros ──────────────────────────"
    echo "  16) Rock 5B                    (RK3588, até 16GB)"
    echo "  17) Rock 5A                    (RK3588S, compacta)"
    echo "  18) Rock 5C                    (RK3588S, formato RPi)"
    echo "  19) RockPro64                  (RK3399, 4GB)"
    echo "  20) Banana Pi (RK3588)         (genérico)"
    echo "  21) PC x86/x64                 (USB boot)"
    echo ""
    read -p "Escolha [1-21]: " choice
    case "$choice" in
        1)  BOARD="rpi3" ;;
        2)  BOARD="rpi3bplus" ;;
        3)  BOARD="rpi4" ;;
        4)  BOARD="rpi5" ;;
        5)  BOARD="orangepi3lts" ;;
        6)  BOARD="orangepi4pro" ;;
        7)  BOARD="orangepi5" ;;
        8)  BOARD="orangepi5b" ;;
        9)  BOARD="orangepi5plus" ;;
        10) BOARD="orangepi5pro" ;;
        11) BOARD="odroidc2" ;;
        12) BOARD="odroidc4" ;;
        13) BOARD="odroidn2" ;;
        14) BOARD="odroidn2plus" ;;
        15) BOARD="odroidxu4" ;;
        16) BOARD="rock5b" ;;
        17) BOARD="rock5a" ;;
        18) BOARD="rock5c" ;;
        19) BOARD="rockpro64" ;;
        20) BOARD="bananapi" ;;
        21) BOARD="x86" ;;
        *)  error "Opção inválida"; exit 1 ;;
    esac
fi

if [[ -n "$BOARD" ]]; then
    info "Board selecionado: ${BOARD_NAMES[$BOARD]}"
    info "Nota: ${BOARD_NOTES[$BOARD]}"
    echo ""
fi

# -----------------------------------------------------------
# Detectar dispositivos SD
# -----------------------------------------------------------
detect_sd_devices() {
    echo "Dispositivos removíveis detectados:"
    echo ""
    local found=0
    for dev in /dev/sd?; do
        [[ -b "$dev" ]] || continue
        # Verificar se é removível
        local removable
        removable=$(cat "/sys/block/$(basename "$dev")/removable" 2>/dev/null || echo "0")
        local size
        size=$(lsblk -bno SIZE "$dev" 2>/dev/null | head -1)
        local size_gb=""
        if [[ -n "$size" && "$size" -gt 0 ]]; then
            size_gb="$(echo "scale=1; $size / 1073741824" | bc 2>/dev/null || echo "?")"
        fi
        local model
        model=$(lsblk -no MODEL "$dev" 2>/dev/null | head -1 | xargs)

        if [[ "$removable" == "1" ]] || [[ -n "$model" && "$size" -lt 137438953472 ]]; then
            echo "  $dev  ${size_gb}GB  $model"
            found=$((found + 1))
        fi
    done

    # Também checar mmcblk
    for dev in /dev/mmcblk?; do
        [[ -b "$dev" ]] || continue
        local size
        size=$(lsblk -bno SIZE "$dev" 2>/dev/null | head -1)
        local size_gb=""
        if [[ -n "$size" && "$size" -gt 0 ]]; then
            size_gb="$(echo "scale=1; $size / 1073741824" | bc 2>/dev/null || echo "?")"
        fi
        echo "  $dev  ${size_gb}GB  (SD/MMC)"
        found=$((found + 1))
    done

    if [[ $found -eq 0 ]]; then
        warn "Nenhum dispositivo removível detectado."
        echo "  Insira o SD card e tente novamente."
        echo "  Ou especifique manualmente com --device /dev/sdX"
    fi
    echo ""
}

if [[ -z "$DEVICE" ]]; then
    detect_sd_devices
    read -p "Dispositivo SD card (ex: /dev/sdc): " DEVICE
fi

# Validar dispositivo
if [[ ! -b "$DEVICE" ]]; then
    error "Dispositivo não encontrado: $DEVICE"
    exit 1
fi

# Proteção: nunca gravar em /dev/sda (geralmente é o disco do sistema)
if [[ "$DEVICE" == "/dev/sda" || "$DEVICE" == "/dev/nvme0n1" ]]; then
    error "RECUSADO: $DEVICE parece ser o disco do sistema!"
    exit 1
fi

# -----------------------------------------------------------
# MODO: Deploy Only (SD já tem Batocera)
# -----------------------------------------------------------
if [[ $DEPLOY_ONLY -eq 1 || $SKIP_FLASH -eq 1 ]]; then
    info "Modo: Deploy only (copiando dados para SD existente)"
    echo ""

    # Detectar partição SHARE (geralmente a maior ext4 ou a última)
    SHARE_PART=""

    # Tentar padrões comuns
    for part in "${DEVICE}3" "${DEVICE}2" "${DEVICE}p3" "${DEVICE}p2"; do
        if [[ -b "$part" ]]; then
            local_fstype=$(blkid -o value -s TYPE "$part" 2>/dev/null || true)
            if [[ "$local_fstype" == "ext4" ]]; then
                local_label=$(blkid -o value -s LABEL "$part" 2>/dev/null || true)
                local_size=$(lsblk -bno SIZE "$part" 2>/dev/null | head -1)
                # SHARE é a maior ext4 ou a que tem label SHARE/BATOCERA
                if [[ "$local_label" == "SHARE" || "$local_label" == "BATOCERA" || "$local_size" -gt 1073741824 ]]; then
                    SHARE_PART="$part"
                    break
                fi
            fi
        fi
    done

    if [[ -z "$SHARE_PART" ]]; then
        # Fallback: pegar a última partição ext4
        for part in $(lsblk -lnpo NAME,TYPE "$DEVICE" | grep "part" | awk '{print $1}' | tac); do
            local_fstype=$(blkid -o value -s TYPE "$part" 2>/dev/null || true)
            if [[ "$local_fstype" == "ext4" || "$local_fstype" == "btrfs" ]]; then
                SHARE_PART="$part"
                break
            fi
        done
    fi

    if [[ -z "$SHARE_PART" ]]; then
        error "Não foi possível encontrar a partição SHARE no SD card."
        echo "  Certifique-se de que:"
        echo "  1. O SD card tem uma imagem Batocera gravada"
        echo "  2. Você fez pelo menos um boot no board (para criar a partição SHARE)"
        exit 1
    fi

    info "Partição SHARE encontrada: $SHARE_PART"

    # Montar
    MOUNT_POINT="/tmp/batocera_share_$$"
    mkdir -p "$MOUNT_POINT"
    mount "$SHARE_PART" "$MOUNT_POINT" || {
        error "Falha ao montar $SHARE_PART"
        rmdir "$MOUNT_POINT"
        exit 1
    }

    ok "Partição montada em $MOUNT_POINT"
    echo ""

    # Verificar espaço disponível
    AVAIL_KB=$(df -k "$MOUNT_POINT" | tail -1 | awk '{print $4}')
    AVAIL_GB=$(echo "scale=1; $AVAIL_KB / 1048576" | bc 2>/dev/null || echo "?")
    info "Espaço disponível: ${AVAIL_GB}GB"

    # Verificar se tem espaço suficiente (~25GB para ROMs)
    if [[ "$AVAIL_KB" -lt 26000000 ]]; then
        warn "Espaço pode ser insuficiente para todas as ROMs (25GB necessários)"
        warn "SD card precisa ter pelo menos 32GB"
        if [[ $NO_CONFIRM -eq 0 ]]; then
            read -p "Continuar mesmo assim? [s/N] " confirm
            [[ "$confirm" =~ ^[sS]$ ]] || { umount "$MOUNT_POINT"; rmdir "$MOUNT_POINT"; exit 0; }
        fi
    fi

    # Executar migração com --deploy
    info "Copiando dados migrados..."
    echo ""

    # Rodar o migrate.sh apontando para o mount point
    # Mas como migrate.sh opera no BATOCERA/userdata, vou copiar direto

    # 1. batocera.conf
    info "Copiando batocera.conf..."
    mkdir -p "$MOUNT_POINT/system"
    cp "$PROJECT_ROOT/userdata/system/batocera.conf" "$MOUNT_POINT/system/" 2>/dev/null || \
        bash "$SCRIPT_DIR/convert-config.sh" "$FINTENDO_ROOT/SHARE/system/recalbox.conf" "$MOUNT_POINT/system/batocera.conf"
    ok "batocera.conf"

    # 2. es_input.cfg (controles)
    info "Copiando configuração de controles..."
    mkdir -p "$MOUNT_POINT/system/.emulationstation"
    cp "$FINTENDO_ROOT/SHARE/system/.emulationstation/es_input.cfg" \
       "$MOUNT_POINT/system/.emulationstation/" 2>/dev/null && ok "es_input.cfg" || warn "es_input.cfg não encontrado"

    # 3. BIOS
    info "Copiando BIOS..."
    if [[ -d "$FINTENDO_ROOT/SHARE/bios" ]]; then
        mkdir -p "$MOUNT_POINT/bios"
        cp -a "$FINTENDO_ROOT/SHARE/bios/"* "$MOUNT_POINT/bios/" 2>/dev/null
        bios_count=$(find "$MOUNT_POINT/bios" -maxdepth 1 -type f | wc -l)
        ok "$bios_count arquivos de BIOS"
    fi

    # 4. ROMs (a parte demorada)
    info "Copiando ROMs (isso pode levar vários minutos)..."
    echo ""

    # Usar o mapeamento de sistemas
    declare -A SYS_MAP=(
        ["fba"]="fbneo"
        ["fba_libretro"]="fbneo"
        ["snesh"]="snes"
        ["nesh"]="nes"
        ["megadriveh"]="megadrive"
        ["tectoy"]="mastersystem"
    )

    ROMS_DEST="$MOUNT_POINT/roms"
    mkdir -p "$ROMS_DEST"

    total_copied=0
    for sys_dir in "$FINTENDO_ROOT/SHARE/roms"/*/; do
        [[ -d "$sys_dir" ]] || continue
        sys_name="$(basename "$sys_dir")"

        # Pular diretórios vazios
        file_count=$(find "$sys_dir" -maxdepth 1 -type f 2>/dev/null | wc -l)
        subdir_count=$(find "$sys_dir" -maxdepth 1 -type d ! -path "$sys_dir" 2>/dev/null | wc -l)
        [[ $file_count -eq 0 && $subdir_count -eq 0 ]] && continue

        # Mapear nome
        dest_name="${SYS_MAP[$sys_name]:-$sys_name}"

        # Sistemas hack -> subpasta
        case "$sys_name" in
            snesh)      dest_path="$ROMS_DEST/snes/hacks" ;;
            nesh)       dest_path="$ROMS_DEST/nes/hacks" ;;
            megadriveh) dest_path="$ROMS_DEST/megadrive/hacks" ;;
            tectoy)     dest_path="$ROMS_DEST/mastersystem/tectoy" ;;
            *)          dest_path="$ROMS_DEST/$dest_name" ;;
        esac

        mkdir -p "$dest_path"
        echo -ne "  Copiando $sys_name -> $(basename "$dest_path")/ ($file_count arquivos)...\r"
        cp -a "$sys_dir"* "$dest_path/" 2>/dev/null || true
        cp -a "$sys_dir".[!.]* "$dest_path/" 2>/dev/null || true
        total_copied=$((total_copied + file_count))
    done
    echo ""
    ok "$total_copied arquivos de ROMs copiados"
    echo ""

    # 5. Saves
    info "Copiando saves..."
    if [[ -d "$FINTENDO_ROOT/SHARE/saves" ]]; then
        for save_dir in "$FINTENDO_ROOT/SHARE/saves"/*/; do
            [[ -d "$save_dir" ]] || continue
            save_sys="$(basename "$save_dir")"
            save_count=$(find "$save_dir" -maxdepth 1 -type f 2>/dev/null | wc -l)
            [[ $save_count -eq 0 ]] && continue

            save_dest="${SYS_MAP[$save_sys]:-$save_sys}"
            mkdir -p "$MOUNT_POINT/saves/$save_dest"
            cp -a "$save_dir"* "$MOUNT_POINT/saves/$save_dest/" 2>/dev/null || true
        done
        ok "Saves copiados"
    fi

    # 6. Música
    if [[ -d "$FINTENDO_ROOT/SHARE/music" ]]; then
        music_count=$(find "$FINTENDO_ROOT/SHARE/music" -maxdepth 1 -type f 2>/dev/null | wc -l)
        if [[ $music_count -gt 0 ]]; then
            info "Copiando música de fundo..."
            mkdir -p "$MOUNT_POINT/music"
            cp -a "$FINTENDO_ROOT/SHARE/music/"* "$MOUNT_POINT/music/" 2>/dev/null || true
            ok "$music_count faixas de música"
        fi
    fi

    echo ""

    # Sync e desmontar
    info "Sincronizando dados no SD card..."
    sync
    umount "$MOUNT_POINT"
    rmdir "$MOUNT_POINT"

    echo ""
    echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
    ok "Deploy concluído com sucesso!"
    echo ""
    echo "  Insira o SD card no board e ligue."
    echo "  Tudo deve aparecer no EmulationStation."
    echo ""
    echo "  Lembre-se de configurar WiFi manualmente:"
    echo "  Menu → Network Settings → WiFi"
    echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"

    exit 0
fi

# -----------------------------------------------------------
# MODO: Flash + instrução de deploy
# -----------------------------------------------------------

IMAGE_FILE="$IMAGES_ROOT/${BOARD_IMAGES[$BOARD]}"

if [[ ! -f "$IMAGE_FILE" ]]; then
    warn "Imagem não encontrada localmente: $(basename "$IMAGE_FILE")"
    echo ""
    # Tentar baixar usando o script de download
    local_board_id="$BOARD"
    info "Tentando baixar via images/download.sh..."
    if bash "$IMAGES_ROOT/download.sh" "$local_board_id"; then
        # Verificar se baixou
        if [[ -f "$IMAGE_FILE" ]]; then
            ok "Download concluído"
        else
            error "Download falhou. Baixe manualmente:"
            echo "  cd $IMAGES_ROOT && bash download.sh $local_board_id"
            exit 1
        fi
    else
        error "Download falhou. Baixe manualmente:"
        echo "  cd $IMAGES_ROOT && bash download.sh $local_board_id"
        exit 1
    fi
fi

info "Imagem: $(basename "$IMAGE_FILE")"
info "Dispositivo: $DEVICE"
echo ""

# Mostrar info do SD card
SD_SIZE=$(lsblk -bno SIZE "$DEVICE" 2>/dev/null | head -1)
SD_SIZE_GB=$(echo "scale=1; $SD_SIZE / 1073741824" | bc 2>/dev/null || echo "?")
SD_MODEL=$(lsblk -no MODEL "$DEVICE" 2>/dev/null | head -1 | xargs)
info "SD Card: ${SD_SIZE_GB}GB ${SD_MODEL}"

if [[ $(echo "$SD_SIZE_GB < 32" | bc 2>/dev/null || echo 0) -eq 1 ]]; then
    warn "SD card menor que 32GB. Suas ROMs ocupam 25GB."
    warn "Recomendado: SD card de 64GB ou maior."
fi

echo ""
echo "╔═══════════════════════════════════════════════════════════╗"
echo "║  ATENCAO: TODOS OS DADOS NO SD CARD SERAO APAGADOS!       ║"
echo "║  Dispositivo: $DEVICE"
echo "║  Tamanho: ${SD_SIZE_GB}GB ${SD_MODEL}"
echo "╚═══════════════════════════════════════════════════════════╝"
echo ""

if [[ $NO_CONFIRM -eq 0 ]]; then
    read -p "Confirma gravação? Digite 'SIM' para continuar: " confirm
    if [[ "$confirm" != "SIM" ]]; then
        echo "Operação cancelada."
        exit 0
    fi
fi

# Desmontar partições existentes do dispositivo
info "Desmontando partições existentes..."
for part in "${DEVICE}"?* "${DEVICE}p"?*; do
    [[ -b "$part" ]] && umount "$part" 2>/dev/null || true
done

# Gravar imagem
info "Gravando imagem no SD card..."
info "Isso pode levar 5-15 minutos dependendo da velocidade do SD."
echo ""

if command -v pv &>/dev/null; then
    # Com progress bar
    pv "$IMAGE_FILE" | gunzip | dd of="$DEVICE" bs=4M conv=fsync status=none
else
    # Sem progress bar
    gunzip -c "$IMAGE_FILE" | dd of="$DEVICE" bs=4M conv=fsync status=progress
fi

sync

ok "Imagem gravada com sucesso!"
echo ""

# Informar próximos passos
cat <<NEXT
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

  IMAGEM GRAVADA: ${BOARD_NAMES[$BOARD]}

  PRÓXIMOS PASSOS:

  1. Insira o SD card no ${BOARD_NAMES[$BOARD]}
  2. Ligue o board e aguarde ~2 minutos
     (Batocera vai redimensionar a partição SHARE)
  3. Desligue o board (segure power ou pelo menu)
  4. Insira o SD card de volta neste PC
  5. Execute o deploy dos dados:

     sudo $0 --deploy-only --device $DEVICE

  Isso vai copiar todas as ROMs, BIOS, saves e configs.

━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
NEXT

exit 0
