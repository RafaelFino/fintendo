#!/bin/bash
#
# deploy-to-sd.sh — Grava Batocera + dados Fintendo 2.0 direto no SD card
#
# Faz TUDO no PC, sem precisar ligar nenhuma SBC:
#   1. Grava a imagem stock do Batocera no SD
#   2. Redimensiona a partição SHARE para preencher o SD
#   3. Formata a SHARE como ext4
#   4. Copia todos os dados (ROMs, configs, músicas, etc.)
#   5. Desabilita autoresize no batocera-boot.conf
#
# Uso:
#   ./deploy-to-sd.sh BOARD /dev/sdX
#   ./deploy-to-sd.sh rpi3bplus /dev/sdd
#
# REQUER SUDO para: dd (gravar imagem), sfdisk (redimensionar), mke2fs (formatar)
# A cópia dos dados usa fuse2fs (sem sudo).
#

set -eo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(dirname "$SCRIPT_DIR")"
FINTENDO_ROOT="$(dirname "$PROJECT_ROOT")"
IMAGES_DIR="$FINTENDO_ROOT/images"

export PATH="/usr/sbin:/sbin:$PATH"

# Cores
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
CYAN='\033[0;36m'
BOLD='\033[1m'
NC='\033[0m'
info()  { echo -e "${CYAN}[INFO]${NC} $*"; }
ok()    { echo -e "${GREEN}[OK]${NC} $*"; }
warn()  { echo -e "${YELLOW}[AVISO]${NC} $*"; }
error() { echo -e "${RED}[ERRO]${NC} $*" >&2; }

# -----------------------------------------------------------
# Board images
# -----------------------------------------------------------
declare -A BOARD_IMAGES=(
    ["rpi3"]="raspberrypi/batocera-bcm2837-43.1-20260530.img.gz"
    ["rpi3bplus"]="raspberrypi/batocera-bcm2837-43.1-20260530.img.gz"
    ["rpi4"]="raspberrypi/batocera-bcm2711-43.1-20260530.img.gz"
    ["rpi5"]="raspberrypi/batocera-bcm2712-43.1-20260529.img.gz"
    ["orangepi3lts"]="orangepi/batocera-h6-orangepi-3-lts-40-20240813.img.gz"
    ["orangepi4pro"]="orangepi/batocera-rk3399-orangepi4-lts-40-20240801.img.gz"
    ["orangepi4lts"]="orangepi/batocera-rk3399-orangepi4-lts-40-20240801.img.gz"
    ["orangepi5"]="orangepi/batocera-rk3588-orangepi-5-42-20251015.img.gz"
    ["orangepi5b"]="orangepi/batocera-rk3588-orangepi-5b-41-20241231.img.gz"
    ["odroidc2"]="odroid/batocera-s905-odroidc2-39-20240303.img.gz"
    ["odroidc4"]="odroid/batocera-s905gen3-odroidc4-39-20240303.img.gz"
    ["x86"]="x86/batocera-x86-30-20210302.img.gz"
)

# Mapeamento de sistemas ROM
declare -A SYS_MAP=(
    ["fba"]="fbneo" ["fba_libretro"]="fbneo"
    ["snesh"]="snes" ["nesh"]="nes"
    ["megadriveh"]="megadrive" ["tectoy"]="mastersystem"
)

# Sistemas dispensáveis (excluídos se não couber)
EXPENDABLE_SYSTEMS=("dreamcast" "psp" "saturn" "gamecube" "wii" "nds" "scummvm" "pcenginecd")

# -----------------------------------------------------------
# Args
# -----------------------------------------------------------
BOARD="${1:-}"
DEVICE="${2:-}"

if [[ -z "$BOARD" || -z "$DEVICE" || "$BOARD" == "--help" || "$BOARD" == "-h" ]]; then
    cat << 'EOF'
╔═══════════════════════════════════════════════════════╗
║      FINTENDO 2.0 -- Deploy direto no SD Card         ║
╚═══════════════════════════════════════════════════════╝

Uso: ./deploy-to-sd.sh BOARD /dev/sdX

Faz TUDO no PC sem precisar ligar nenhuma SBC:
  1. Grava Batocera stock no SD
  2. Expande a partição SHARE para o SD inteiro
  3. Formata e copia ROMs, configs, músicas, etc.
  4. Desabilita autoresize

Exemplo:
  ./deploy-to-sd.sh rpi3bplus /dev/sdd

Boards disponíveis:
  rpi3, rpi3bplus, rpi4, rpi5
  orangepi3lts, orangepi4pro, orangepi5, orangepi5b
  odroidc2, odroidc4, x86

ATENÇÃO: Todos os dados no SD serão apagados!
EOF
    echo ""
    echo "Boards: $(echo "${!BOARD_IMAGES[@]}" | tr ' ' '\n' | sort | tr '\n' ' ')"
    exit 0
fi

if [[ -z "${BOARD_IMAGES[$BOARD]:-}" ]]; then
    error "Board desconhecido: $BOARD"
    exit 1
fi

if [[ ! -b "$DEVICE" ]]; then
    error "Dispositivo não encontrado: $DEVICE"
    echo "Use 'lsblk' para ver dispositivos. Exemplo: /dev/sdd"
    exit 1
fi

SRC_IMAGE="$IMAGES_DIR/${BOARD_IMAGES[$BOARD]}"
if [[ ! -f "$SRC_IMAGE" ]]; then
    error "Imagem Batocera não encontrada: $SRC_IMAGE"
    echo "Rode: make download BOARD=$BOARD"
    exit 1
fi

# Verificar fonte de dados
SHARED_USERDATA="$FINTENDO_ROOT/output/.shared-userdata"
if [[ ! -d "$SHARED_USERDATA/roms" ]]; then
    # Tentar a SHARE montada como fallback
    if [[ ! -d "$FINTENDO_ROOT/SHARE/roms" ]]; then
        error "Dados não preparados e partição SHARE não montada"
        echo "Rode primeiro (sem sudo): bash BATOCERA/scripts/build-multi.sh x86"
        echo "Ou monte a SHARE: fuse2fs -o fakeroot,offset=2084296192,ro imagem.img SHARE/"
        exit 1
    fi
fi

# -----------------------------------------------------------
# Confirmação
# -----------------------------------------------------------
echo ""
echo "╔═══════════════════════════════════════════════════════╗"
echo "║      FINTENDO 2.0 -- Deploy direto no SD Card         ║"
echo "╚═══════════════════════════════════════════════════════╝"
echo ""
info "Board:  $BOARD"
info "SD:     $DEVICE"
info "Imagem: $(basename "$SRC_IMAGE")"
echo ""
echo -e "  ${RED}ATENÇÃO: TODOS OS DADOS EM $DEVICE SERÃO APAGADOS!${NC}"
echo ""
read -p "  Confirma? (sim/não): " CONFIRM
if [[ "$CONFIRM" != "sim" && "$CONFIRM" != "s" && "$CONFIRM" != "yes" && "$CONFIRM" != "y" ]]; then
    echo "Cancelado."
    exit 0
fi
echo ""

# -----------------------------------------------------------
# ETAPA 1: Gravar imagem stock no SD
# -----------------------------------------------------------
info "ETAPA 1: Gravando Batocera no SD..."
sudo gunzip -c "$SRC_IMAGE" | sudo dd of="$DEVICE" bs=4M status=progress conv=fsync
sudo sync
ok "Imagem gravada"
echo ""

# -----------------------------------------------------------
# ETAPA 2: Expandir a partição userdata (p2) para o SD inteiro
# -----------------------------------------------------------
info "ETAPA 2: Expandindo partição userdata..."

# Reler tabela de partições
sudo partprobe "$DEVICE" 2>/dev/null || true
sleep 2

# Ler layout atual
PART_DUMP=$(sudo sfdisk -d "$DEVICE" 2>/dev/null || true)
if [[ -z "$PART_DUMP" ]]; then
    error "Não foi possível ler tabela de partições de $DEVICE"
    exit 1
fi

info "Layout atual:"
echo "$PART_DUMP" | grep "start=" || true
echo ""

# Estratégia: manter p1 (boot FAT32) intacta, expandir p2 (userdata) para o restante
# Isso é exatamente o que o Batocera faz no primeiro boot com autoresize=true
P1_START=""
P1_SIZE=""
P2_START=""

while IFS= read -r line; do
    [[ "$line" == *" : start="* ]] || continue
    p_start=$(echo "$line" | grep -oP 'start=\s*\K[0-9]+')
    p_size=$(echo "$line" | grep -oP 'size=\s*\K[0-9]+')
    p_type=$(echo "$line" | grep -oP 'type=\K[0-9a-fA-F]+')
    [[ -z "$p_start" || -z "$p_size" ]] && continue

    if [[ -z "$P1_START" ]]; then
        P1_START="$p_start"
        P1_SIZE="$p_size"
        P1_TYPE="$p_type"
    elif [[ -z "$P2_START" ]]; then
        P2_START="$p_start"
    fi
done <<< "$PART_DUMP"

if [[ -z "$P2_START" ]]; then
    error "Partição 2 não encontrada"
    exit 1
fi

# Reescrever: p1 intacta, p2 expandida (sem tamanho = preenche o restante)
{
    echo "label: dos"
    echo "${P1_START},${P1_SIZE},${P1_TYPE}"
    echo "${P2_START},,83"
} | sudo sfdisk "$DEVICE" --force --no-reread 2>/dev/null || true

sudo partprobe "$DEVICE" 2>/dev/null || true
sleep 2

# Detectar device node da p2
SHARE_DEV=""
for part in "${DEVICE}2" "${DEVICE}p2"; do
    [[ -b "$part" ]] && SHARE_DEV="$part" && break
done

if [[ -z "$SHARE_DEV" ]]; then
    error "Partição 2 não encontrada como device node"
    exit 1
fi

# Forçar releitura da tabela de partições pelo kernel
sudo umount "${DEVICE}"* 2>/dev/null || true
sudo blockdev --rereadpt "$DEVICE" 2>/dev/null || true
sudo partx -u "$DEVICE" 2>/dev/null || true
sleep 3

SHARE_SIZE_BYTES=$(sudo blockdev --getsize64 "$SHARE_DEV" 2>/dev/null || echo 0)
SHARE_SIZE_MB=$((SHARE_SIZE_BYTES / 1048576))

# Se o kernel ainda reporta tamanho antigo, calcular manualmente
if [[ $SHARE_SIZE_MB -lt 1000 ]]; then
    # Calcular a partir da tabela de partições que acabamos de escrever
    SD_TOTAL_SECTORS=$(sudo blockdev --getsz "$DEVICE" 2>/dev/null || echo 0)
    SHARE_SIZE_SECTORS=$((SD_TOTAL_SECTORS - P2_START))
    SHARE_SIZE_MB=$((SHARE_SIZE_SECTORS * 512 / 1048576))
    warn "Kernel não releu tabela — usando tamanho calculado: ${SHARE_SIZE_MB}MB"
fi

ok "Partição userdata: $SHARE_DEV (${SHARE_SIZE_MB}MB)"
echo ""

# -----------------------------------------------------------
# ETAPA 3: Formatar userdata como ext4
# -----------------------------------------------------------
info "ETAPA 3: Formatando userdata como ext4..."

# Desmontar se estiver montada (auto-mount do desktop)
sudo umount "$SHARE_DEV" 2>/dev/null || true
sudo umount "${DEVICE}"* 2>/dev/null || true
sleep 1

sudo mke2fs -t ext4 -L SHARE -m 0 -q -F "$SHARE_DEV"
ok "Formatado"
echo ""

# -----------------------------------------------------------
# ETAPA 4: Montar e copiar dados
# -----------------------------------------------------------
info "ETAPA 4: Copiando dados do Fintendo 2.0..."

MOUNT_DIR=$(mktemp -d /tmp/fintendo-deploy-XXXXXX)
sudo mount "$SHARE_DEV" "$MOUNT_DIR"
if [[ $? -ne 0 ]]; then
    error "Falha ao montar $SHARE_DEV"
    rm -rf "$MOUNT_DIR"
    exit 1
fi

# Usar tamanho real após formatação
AVAIL_MB=$(df -BM "$MOUNT_DIR" 2>/dev/null | tail -1 | awk '{print $4}' | tr -d 'M')
# Fallback se df reportar algo absurdo
if [[ -z "$AVAIL_MB" || $AVAIL_MB -lt 1000 ]]; then
    AVAIL_MB=$((SHARE_SIZE_MB - 100))
fi
info "Espaço disponível na userdata: ${AVAIL_MB}MB"

# Preparar dados (reutilizar .shared-userdata se existir)
SHARED_USERDATA="$FINTENDO_ROOT/output/.shared-userdata"

if [[ -d "$SHARED_USERDATA/roms" ]]; then
    DATA_SIZE_KB=$(du -sk "$SHARED_USERDATA" | cut -f1)
    DATA_SIZE_MB=$((DATA_SIZE_KB / 1024))
    info "Usando dados já preparados: ${DATA_SIZE_MB}MB"
else
    error "Dados não preparados. Rode primeiro:"
    echo "  bash BATOCERA/scripts/build-multi.sh x86  (qualquer board, só para preparar)"
    fusermount3 -u "$MOUNT_DIR" 2>/dev/null || sudo umount "$MOUNT_DIR" 2>/dev/null
    rm -rf "$MOUNT_DIR"
    exit 1
fi

# Verificar se cabe
if [[ -n "$AVAIL_MB" && $DATA_SIZE_MB -gt $AVAIL_MB ]]; then
    warn "Dados (${DATA_SIZE_MB}MB) excedem espaço (${AVAIL_MB}MB)"
    warn "Excluindo sistemas dispensáveis..."
    # Copiar tudo exceto sistemas grandes
    for dir in system bios saves music; do
        if [[ -d "$SHARED_USERDATA/$dir" ]]; then
            info "  $dir/..."
            sudo cp -a "$SHARED_USERDATA/$dir" "$MOUNT_DIR/"
        fi
    done
    # ROMs seletivamente
    info "  roms/ (seletivo)..."
    sudo mkdir -p "$MOUNT_DIR/roms"
    USED_MB=0
    for sys_dir in "$SHARED_USERDATA/roms"/*/; do
        [[ -d "$sys_dir" ]] || continue
        sys_name=$(basename "$sys_dir")
        sys_size_kb=$(du -sk "$sys_dir" | cut -f1)
        sys_size_mb=$((sys_size_kb / 1024))
        # Pular dispensáveis se não couber
        new_total=$((USED_MB + sys_size_mb))
        if [[ $new_total -gt $((AVAIL_MB - 500)) ]]; then
            for exp in "${EXPENDABLE_SYSTEMS[@]}"; do
                if [[ "$sys_name" == "$exp" ]]; then
                    warn "    Pulando $sys_name (${sys_size_mb}MB)"
                    continue 2
                fi
            done
        fi
        sudo cp -a "$sys_dir" "$MOUNT_DIR/roms/"
        USED_MB=$((USED_MB + sys_size_mb))
    done
    ok "  roms/ copiados (${USED_MB}MB)"
else
    # Cabe tudo — copiar direto
    info "Copiando tudo..."
    for dir in system bios roms saves music splash; do
        if [[ -d "$SHARED_USERDATA/$dir" ]]; then
            info "  $dir/..."
            sudo cp -a "$SHARED_USERDATA/$dir" "$MOUNT_DIR/"
        fi
    done
    ok "Dados copiados"
fi

echo ""

# Desmontar
info "Desmontando..."
sudo umount "$MOUNT_DIR"
rm -rf "$MOUNT_DIR"
ok "SHARE desmontada"
echo ""

# -----------------------------------------------------------
# ETAPA 5: Desabilitar autoresize no boot
# -----------------------------------------------------------
info "ETAPA 5: Desabilitando autoresize..."

# Detectar partição de boot (FAT32, tipo c)
BOOT_DEV=""
for part in "${DEVICE}"1 "${DEVICE}p1"; do
    [[ -b "$part" ]] && BOOT_DEV="$part" && break
done

if [[ -n "$BOOT_DEV" ]]; then
    BOOT_MNT=$(mktemp -d /tmp/fintendo-boot-XXXXXX)
    sudo mount "$BOOT_DEV" "$BOOT_MNT"

    if [[ -f "$BOOT_MNT/batocera-boot.conf" ]]; then
        sudo sed -i 's/^autoresize=true/autoresize=false/' "$BOOT_MNT/batocera-boot.conf"
        ok "autoresize=false"
    else
        warn "batocera-boot.conf não encontrado"
    fi

    sudo umount "$BOOT_MNT"
    rm -rf "$BOOT_MNT"
else
    warn "Partição de boot não encontrada — autoresize pode causar problemas"
fi

sudo sync
echo ""
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo ""
ok "FINTENDO 2.0 gravado com sucesso!"
echo ""
echo "  Board: $BOARD"
echo "  SD:    $DEVICE"
echo ""
echo "  Insira o SD na SBC e ligue — pronto para jogar!"
echo ""
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
