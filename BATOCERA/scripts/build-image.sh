#!/bin/bash
#
# build-image.sh — Gera imagem .img.gz pronta para gravar no SD
#
# Estratégia simples:
#   1. Preparar todos os dados na pasta output/.work/userdata/
#   2. Medir o tamanho exato
#   3. Descompactar imagem base do Batocera
#   4. Criar partição SHARE do tamanho certo
#   5. Criar ext4, montar com fuse2fs, copiar dados, desmontar
#   6. Comprimir resultado final
#
# Não precisa de sudo (usa fuse2fs para montar ext4 no userspace).
#
# Uso:
#   ./build-image.sh BOARD
#   ./build-image.sh rpi3bplus
#

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(dirname "$SCRIPT_DIR")"
FINTENDO_ROOT="$(dirname "$PROJECT_ROOT")"
IMAGES_DIR="$FINTENDO_ROOT/images"
OUTPUT_DIR="$FINTENDO_ROOT/output"

# Cores
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
CYAN='\033[0;36m'
NC='\033[0m'
info()  { echo -e "${CYAN}[INFO]${NC} $*"; }
ok()    { echo -e "${GREEN}[OK]${NC} $*"; }
warn()  { echo -e "${YELLOW}[AVISO]${NC} $*"; }
error() { echo -e "${RED}[ERRO]${NC} $*" >&2; }

# -----------------------------------------------------------
# Mapeamento de boards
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
    ["orangepi5plus"]="orangepi/batocera-rk3588-orangepi-5-plus-41-20241231.img.gz"
    ["orangepi5pro"]="orangepi/batocera-rk3588-orangepi-5-pro-41-20241231.img.gz"
    ["odroidc2"]="odroid/batocera-s905-odroidc2-39-20240303.img.gz"
    ["odroidc4"]="odroid/batocera-s905gen3-odroidc4-39-20240303.img.gz"
    ["odroidn2"]="odroid/batocera-s922x-odroidn2-43-20260507.img.gz"
    ["odroidn2plus"]="odroid/batocera-s922x-odroidn2plus-43.1-20260601.img.gz"
    ["odroidxu4"]="odroid/batocera-xu4-odroidxu4-43.1-20260530.img.gz"
    ["rock5b"]="rockchip/batocera-rk3588-rock-5b-42-20251015.img.gz"
    ["rock5a"]="rockchip/batocera-rk3588-rock-5a-41-20241231.img.gz"
    ["rock5c"]="rockchip/batocera-rk3588-rock-5c-41-20241231.img.gz"
    ["rockpro64"]="rockchip/batocera-rk3399-rockpro64-40-20240801.img.gz"
)

# Mapeamento de sistemas ROM
declare -A SYS_MAP=(
    ["fba"]="fbneo" ["fba_libretro"]="fbneo"
    ["snesh"]="snes" ["nesh"]="nes"
    ["megadriveh"]="megadrive" ["tectoy"]="mastersystem"
)

# -----------------------------------------------------------
# Args
# -----------------------------------------------------------
BOARD="${1:-}"

if [[ -z "$BOARD" || "$BOARD" == "--help" || "$BOARD" == "-h" ]]; then
    echo "Uso: $0 BOARD"
    echo ""
    echo "Gera output/fintendo-BOARD.img.gz pronto para gravar no SD."
    echo "Não precisa de sudo."
    echo ""
    echo "Boards: $(echo "${!BOARD_IMAGES[@]}" | tr ' ' '\n' | sort | tr '\n' ' ')"
    echo ""
    echo "Exemplo: $0 rpi3bplus"
    exit 0
fi

if [[ -z "${BOARD_IMAGES[$BOARD]:-}" ]]; then
    error "Board desconhecido: $BOARD"
    echo "Disponíveis: $(echo "${!BOARD_IMAGES[@]}" | tr ' ' '\n' | sort | tr '\n' ' ')"
    exit 1
fi

# -----------------------------------------------------------
# Verificar dependências
# -----------------------------------------------------------
for cmd in fuse2fs fusermount3 gzip mke2fs sfdisk; do
    if ! command -v "$cmd" &>/dev/null; then
        error "Comando não encontrado: $cmd"
        echo "Instale com: sudo apt install e2fsprogs fuse3 fdisk"
        exit 1
    fi
done

# -----------------------------------------------------------
# Verificar dados fonte
# -----------------------------------------------------------
SRC_IMAGE="$IMAGES_DIR/${BOARD_IMAGES[$BOARD]}"
if [[ ! -f "$SRC_IMAGE" ]]; then
    error "Imagem Batocera não encontrada: $SRC_IMAGE"
    echo "Rode: make download BOARD=$BOARD"
    exit 1
fi

if [[ ! -d "$FINTENDO_ROOT/SHARE/roms" ]]; then
    error "Partição SHARE não montada (sem ROMs)"
    echo "Rode: make mount"
    exit 1
fi

# -----------------------------------------------------------
# Setup
# -----------------------------------------------------------
echo ""
echo "╔═══════════════════════════════════════════════════════╗"
echo "║   FINTENDO — Build de Imagem Completa                ║"
echo "╚═══════════════════════════════════════════════════════╝"
echo ""
info "Board: $BOARD"
info "Base: $(basename "$SRC_IMAGE")"
echo ""

mkdir -p "$OUTPUT_DIR"
WORK_DIR="$OUTPUT_DIR/.work-$BOARD"
MOUNT_DIR="$WORK_DIR/mnt"
USERDATA_DIR="$WORK_DIR/userdata"
IMG_FILE="$WORK_DIR/fintendo-${BOARD}.img"

# Limpar trabalho anterior
fusermount3 -u "$MOUNT_DIR" 2>/dev/null || true
rm -rf "$WORK_DIR"
mkdir -p "$WORK_DIR" "$MOUNT_DIR" "$USERDATA_DIR"

# ═══════════════════════════════════════════════════════════════
# ETAPA 1: Preparar dados no filesystem local
# ═══════════════════════════════════════════════════════════════
info "ETAPA 1: Preparando dados localmente..."
echo ""

# Config
info "  Copiando system/..."
mkdir -p "$USERDATA_DIR/system/.emulationstation"
if [[ -f "$PROJECT_ROOT/userdata/system/batocera.conf" ]]; then
    cp "$PROJECT_ROOT/userdata/system/batocera.conf" "$USERDATA_DIR/system/"
else
    bash "$SCRIPT_DIR/convert-config.sh" \
        "$FINTENDO_ROOT/SHARE/system/recalbox.conf" \
        "$USERDATA_DIR/system/batocera.conf" > /dev/null
fi
cp "$FINTENDO_ROOT/SHARE/system/.emulationstation/es_input.cfg" \
    "$USERDATA_DIR/system/.emulationstation/" 2>/dev/null || true
# Converter es_settings
if [[ -f "$FINTENDO_ROOT/SHARE/system/.emulationstation/es_settings.cfg" ]]; then
    sed \
        -e 's|/recalbox/share/|/userdata/|g' \
        -e 's|/recalbox/scripts/|/usr/bin/|g' \
        -e 's|/recalbox/recalbox\.|/userdata/system/batocera.|g' \
        -e 's|value="rpi3"|value="auto"|g' \
        "$FINTENDO_ROOT/SHARE/system/.emulationstation/es_settings.cfg" \
        > "$USERDATA_DIR/system/.emulationstation/es_settings.cfg"
fi
ok "  system/"

# BIOS
info "  Copiando bios/..."
mkdir -p "$USERDATA_DIR/bios"
cp -a "$FINTENDO_ROOT/SHARE/bios/"* "$USERDATA_DIR/bios/" 2>/dev/null || true
ok "  bios/ ($(find "$USERDATA_DIR/bios" -type f | wc -l) arquivos)"

# ROMs
info "  Copiando roms/ (pode levar vários minutos)..."
mkdir -p "$USERDATA_DIR/roms"
sys_count=0
for sys_dir in "$FINTENDO_ROOT/SHARE/roms"/*/; do
    [[ -d "$sys_dir" ]] || continue
    sys_name="$(basename "$sys_dir")"

    # Pular diretórios vazios
    file_count=$(find "$sys_dir" -maxdepth 1 -type f 2>/dev/null | wc -l)
    subdir_count=$(find "$sys_dir" -maxdepth 1 -type d ! -path "$sys_dir" 2>/dev/null | wc -l)
    [[ $file_count -eq 0 && $subdir_count -eq 0 ]] && continue

    # Mapear nome
    dest_name="${SYS_MAP[$sys_name]:-$sys_name}"
    case "$sys_name" in
        snesh)      dest_path="$USERDATA_DIR/roms/snes/hacks" ;;
        nesh)       dest_path="$USERDATA_DIR/roms/nes/hacks" ;;
        megadriveh) dest_path="$USERDATA_DIR/roms/megadrive/hacks" ;;
        tectoy)     dest_path="$USERDATA_DIR/roms/mastersystem/tectoy" ;;
        *)          dest_path="$USERDATA_DIR/roms/$dest_name" ;;
    esac

    mkdir -p "$dest_path"
    cp -a "$sys_dir"* "$dest_path/" 2>/dev/null || true
    cp -a "$sys_dir".[!.]* "$dest_path/" 2>/dev/null || true
    sys_count=$((sys_count + 1))
    printf "\r\033[K    [%d] %s (%d arquivos)" "$sys_count" "$sys_name" "$file_count"
done
echo ""
ok "  roms/ ($sys_count sistemas)"

# Saves
info "  Copiando saves/..."
if [[ -d "$FINTENDO_ROOT/SHARE/saves" ]]; then
    for save_dir in "$FINTENDO_ROOT/SHARE/saves"/*/; do
        [[ -d "$save_dir" ]] || continue
        save_sys="$(basename "$save_dir")"
        save_count=$(find "$save_dir" -maxdepth 1 -type f 2>/dev/null | wc -l)
        [[ $save_count -eq 0 ]] && continue
        save_dest="${SYS_MAP[$save_sys]:-$save_sys}"
        mkdir -p "$USERDATA_DIR/saves/$save_dest"
        cp -a "$save_dir"* "$USERDATA_DIR/saves/$save_dest/" 2>/dev/null || true
    done
fi
ok "  saves/"

# Música
if [[ -d "$FINTENDO_ROOT/SHARE/music" ]]; then
    music_count=$(find "$FINTENDO_ROOT/SHARE/music" -maxdepth 1 -type f 2>/dev/null | wc -l)
    if [[ $music_count -gt 0 ]]; then
        info "  Copiando music/..."
        mkdir -p "$USERDATA_DIR/music"
        cp -a "$FINTENDO_ROOT/SHARE/music/"* "$USERDATA_DIR/music/" 2>/dev/null || true
        ok "  music/ ($music_count faixas)"
    fi
fi

echo ""

# ═══════════════════════════════════════════════════════════════
# ETAPA 2: Medir tamanho exato
# ═══════════════════════════════════════════════════════════════
info "ETAPA 2: Calculando tamanho..."
DATA_SIZE_KB=$(du -sk "$USERDATA_DIR" | cut -f1)
DATA_SIZE_MB=$((DATA_SIZE_KB / 1024))

# Margem: dados + 15% + 256MB (metadados ext4, inodes, journal)
SHARE_SIZE_MB=$(( DATA_SIZE_MB + DATA_SIZE_MB * 15 / 100 + 256 ))
info "Dados: ${DATA_SIZE_MB}MB → Partição SHARE: ${SHARE_SIZE_MB}MB"
echo ""

# ═══════════════════════════════════════════════════════════════
# ETAPA 3: Descompactar imagem base
# ═══════════════════════════════════════════════════════════════
info "ETAPA 3: Descompactando imagem base..."
gzip -d -c "$SRC_IMAGE" > "$IMG_FILE" 2>/dev/null || true

if [[ ! -f "$IMG_FILE" ]]; then
    error "Falha ao descompactar"
    exit 1
fi

IMG_SIZE=$(stat --format="%s" "$IMG_FILE" 2>/dev/null || wc -c < "$IMG_FILE")
IMG_SIZE_MB=$((IMG_SIZE / 1048576))
ok "Imagem base: ${IMG_SIZE_MB}MB"

# ═══════════════════════════════════════════════════════════════
# ETAPA 4: Expandir imagem e recriar partição SHARE
# ═══════════════════════════════════════════════════════════════
info "ETAPA 4: Configurando partição SHARE..."

# Obter início da partição SHARE (última partição Linux)
PART_INFO=$(fdisk -l "$IMG_FILE" 2>/dev/null | grep "^${IMG_FILE}" | tail -1)
SHARE_START=$(echo "$PART_INFO" | awk '{print $2}')

# Calcular tamanho total necessário
SHARE_START_BYTES=$((SHARE_START * 512))
SHARE_SIZE_BYTES=$((SHARE_SIZE_MB * 1048576))
TOTAL_SIZE_BYTES=$((SHARE_START_BYTES + SHARE_SIZE_BYTES))
TOTAL_SIZE_MB=$((TOTAL_SIZE_BYTES / 1048576))

# Redimensionar imagem para o tamanho exato
info "Redimensionando imagem para ${TOTAL_SIZE_MB}MB..."
truncate -s "$TOTAL_SIZE_BYTES" "$IMG_FILE"

# Obter info da partição 1 (BOOT/sistema)
PART1_INFO=$(fdisk -l "$IMG_FILE" 2>/dev/null | grep "^${IMG_FILE}" | head -1)
if echo "$PART1_INFO" | grep -q '\*'; then
    PART1_START=$(echo "$PART1_INFO" | awk '{print $3}')
    PART1_END=$(echo "$PART1_INFO" | awk '{print $4}')
else
    PART1_START=$(echo "$PART1_INFO" | awk '{print $2}')
    PART1_END=$(echo "$PART1_INFO" | awk '{print $3}')
fi
PART1_SECTORS=$((PART1_END - PART1_START + 1))

# Reescrever tabela de partições
TOTAL_SECTORS=$((TOTAL_SIZE_BYTES / 512))
SHARE_SECTORS=$((TOTAL_SECTORS - SHARE_START))

info "Escrevendo tabela de partições..."
{
    echo "label: dos"
    echo "${PART1_START},${PART1_SECTORS},c"
    echo "${SHARE_START},${SHARE_SECTORS},83"
} | sfdisk "$IMG_FILE" --force --no-reread 2>/dev/null || true

# Verificar
PART_FINAL=$(fdisk -l "$IMG_FILE" 2>/dev/null | grep "^${IMG_FILE}" | tail -1)
SHARE_END_FINAL=$(echo "$PART_FINAL" | awk '{print $3}')
SHARE_SECTORS_FINAL=$((SHARE_END_FINAL - SHARE_START + 1))
SHARE_MB_FINAL=$((SHARE_SECTORS_FINAL * 512 / 1048576))
ok "Partição SHARE: ${SHARE_MB_FINAL}MB (inicio setor $SHARE_START)"

# ═══════════════════════════════════════════════════════════════
# ETAPA 5: Criar ext4 e copiar dados
# ═══════════════════════════════════════════════════════════════
info "ETAPA 5: Criando filesystem ext4 e copiando dados..."

# Criar ext4 direto na imagem usando offset
SHARE_OFFSET=$((SHARE_START * 512))
SHARE_BLOCKS=$((SHARE_SECTORS_FINAL * 512 / 4096))

# Tentar mke2fs com -E offset (e2fsprogs >= 1.45)
mke2fs -t ext4 -L SHARE -m 0 -b 4096 -q \
    -E offset=$SHARE_OFFSET \
    "$IMG_FILE" "$SHARE_BLOCKS" 2>/dev/null

if [[ $? -ne 0 ]]; then
    # Fallback: criar arquivo separado e injetar
    warn "mke2fs offset não suportado, usando fallback..."
    SHARE_FILE="$WORK_DIR/share.ext4"
    truncate -s $((SHARE_SECTORS_FINAL * 512)) "$SHARE_FILE"
    mke2fs -t ext4 -L SHARE -m 0 -b 4096 -q "$SHARE_FILE" "$SHARE_BLOCKS"
    dd if="$SHARE_FILE" of="$IMG_FILE" bs=1048576 \
        seek=$((SHARE_OFFSET / 1048576)) conv=notrunc 2>/dev/null
    rm -f "$SHARE_FILE"
fi

# Montar com fuse2fs
info "Montando filesystem..."
fuse2fs "$IMG_FILE" "$MOUNT_DIR" -o fakeroot,offset=$SHARE_OFFSET 2>/dev/null
if [[ $? -ne 0 ]]; then
    error "Falha ao montar via fuse2fs"
    rm -rf "$WORK_DIR"
    exit 1
fi

# Verificar espaço
AVAIL_MB=$(df -BM "$MOUNT_DIR" 2>/dev/null | tail -1 | awk '{print $4}' | tr -d 'M')
info "Filesystem montado: ${AVAIL_MB}MB disponível, ${DATA_SIZE_MB}MB necessário"

if [[ -n "$AVAIL_MB" && $AVAIL_MB -lt $DATA_SIZE_MB ]]; then
    error "Espaço insuficiente! (${AVAIL_MB}MB < ${DATA_SIZE_MB}MB)"
    fusermount3 -u "$MOUNT_DIR"
    rm -rf "$WORK_DIR"
    exit 1
fi

# Copiar tudo de uma vez
info "Copiando dados para a imagem..."
cp -a "$USERDATA_DIR"/* "$MOUNT_DIR/" 2>/dev/null || true
cp -a "$USERDATA_DIR"/.[!.]* "$MOUNT_DIR/" 2>/dev/null || true

# Desmontar (flush)
info "Desmontando e sincronizando..."
fusermount3 -u "$MOUNT_DIR"
ok "Dados gravados na imagem"

echo ""

# ═══════════════════════════════════════════════════════════════
# ETAPA 6: Comprimir
# ═══════════════════════════════════════════════════════════════
info "ETAPA 6: Comprimindo imagem final..."
FINAL_IMG="$OUTPUT_DIR/fintendo-${BOARD}.img"
mv "$IMG_FILE" "$FINAL_IMG"

# Limpar work dir (libera os ~25GB de dados copiados)
rm -rf "$WORK_DIR"

gzip -f "$FINAL_IMG" 2>/dev/null || true

FINAL_FILE="${FINAL_IMG}.gz"
if [[ -f "$FINAL_FILE" ]]; then
    FINAL_SIZE=$(du -h "$FINAL_FILE" | cut -f1)
else
    FINAL_FILE="$FINAL_IMG"
    FINAL_SIZE=$(du -h "$FINAL_FILE" | cut -f1)
fi

echo ""
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo ""
ok "Imagem pronta: $FINAL_FILE ($FINAL_SIZE)"
echo ""
echo "  Para gravar no SD card:"
echo "    gunzip -c '$FINAL_FILE' | sudo dd of=/dev/sdX bs=4M status=progress"
echo ""
echo "  Ou use balenaEtcher (aceita .img.gz direto)"
echo ""
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
