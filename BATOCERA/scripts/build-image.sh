#!/bin/bash
#
# build-image.sh — Gera imagem .img pronta para gravar no SD
#
# Não precisa de sudo — usa fuse2fs para montar ext4 no userspace.
#

# Nenhum set -e: gzip e fdisk retornam exit codes nao-zero em casos normais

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

# -----------------------------------------------------------
# Args
# -----------------------------------------------------------
BOARD="${1:-}"

if [[ -z "$BOARD" || "$BOARD" == "--help" || "$BOARD" == "-h" ]]; then
    echo "Uso: $0 BOARD"
    echo ""
    echo "Gera um .img.gz completo com Batocera + todos os dados do Fintendo."
    echo "Não precisa de sudo (usa fuse2fs)."
    echo ""
    echo "Boards: ${!BOARD_IMAGES[*]}" | tr ' ' '\n' | sort | tr '\n' ' '
    echo ""
    echo ""
    echo "Exemplos:"
    echo "  $0 rpi3bplus"
    echo "  $0 rpi5"
    echo "  $0 orangepi4pro"
    echo ""
    echo "Resultado em: output/fintendo-BOARD.img.gz"
    exit 0
fi

if [[ -z "${BOARD_IMAGES[$BOARD]:-}" ]]; then
    error "Board desconhecido: $BOARD"
    echo "Disponíveis: ${!BOARD_IMAGES[*]}"
    exit 1
fi

# -----------------------------------------------------------
# Verificar dependências
# -----------------------------------------------------------
for cmd in fuse2fs fusermount3 gzip mke2fs e2fsck; do
    if ! command -v "$cmd" &>/dev/null; then
        error "Comando não encontrado: $cmd"
        echo "Instale com: sudo apt install e2fsprogs fuse3"
        exit 1
    fi
done

# -----------------------------------------------------------
# Verificar imagem fonte
# -----------------------------------------------------------
SRC_IMAGE="$IMAGES_DIR/${BOARD_IMAGES[$BOARD]}"
if [[ ! -f "$SRC_IMAGE" ]]; then
    error "Imagem fonte não encontrada: $SRC_IMAGE"
    echo "Rode: bash images/download.sh $BOARD"
    exit 1
fi

# -----------------------------------------------------------
# Verificar dados migrados
# -----------------------------------------------------------
if [[ ! -f "$PROJECT_ROOT/userdata/system/batocera.conf" ]]; then
    error "Dados não migrados. Rode primeiro: make migrate"
    exit 1
fi

# -----------------------------------------------------------
# Calcular tamanho necessário
# -----------------------------------------------------------
echo ""
echo "╔═══════════════════════════════════════════════════════╗"
echo "║   FINTENDO — Geração de Imagem Completa              ║"
echo "╚═══════════════════════════════════════════════════════╝"
echo ""
info "Board: $BOARD"
info "Imagem base: $(basename "$SRC_IMAGE")"

# Calcular tamanho real dos dados (a partir da SHARE montada)
info "Calculando tamanho dos dados..."
DATA_SIZE_KB=$(du -sk "$FINTENDO_ROOT/SHARE/roms" "$FINTENDO_ROOT/SHARE/bios" "$FINTENDO_ROOT/SHARE/saves" "$FINTENDO_ROOT/SHARE/music" 2>/dev/null | awk '{sum+=$1} END {print sum}')
DATA_SIZE_MB=$((DATA_SIZE_KB / 1024))
info "Dados a copiar: ${DATA_SIZE_MB}MB"

# SHARE precisa ter dados + 10% de margem + 200MB overhead
SHARE_SIZE_MB=$(( DATA_SIZE_MB + DATA_SIZE_MB / 10 + 200 ))
info "Partição SHARE: ${SHARE_SIZE_MB}MB"

# Tamanho total = imagem base descompactada + partição SHARE expandida
# A imagem base já tem uma partição SHARE pequena (~512MB)
# Precisamos expandir para SHARE_SIZE_MB
echo ""

# -----------------------------------------------------------
# Preparar diretório de trabalho
# -----------------------------------------------------------
mkdir -p "$OUTPUT_DIR"
WORK_DIR="$OUTPUT_DIR/.work-$BOARD"
MOUNT_DIR="$WORK_DIR/mnt"
IMG_FILE="$WORK_DIR/fintendo-${BOARD}.img"
FINAL_FILE="$OUTPUT_DIR/fintendo-${BOARD}.img.gz"

# Limpar trabalho anterior
if [[ -d "$MOUNT_DIR" ]]; then
    fusermount3 -u "$MOUNT_DIR" 2>/dev/null || true
fi
rm -rf "$WORK_DIR"
mkdir -p "$WORK_DIR" "$MOUNT_DIR"

# -----------------------------------------------------------
# Descompactar imagem base
# -----------------------------------------------------------
info "Descompactando imagem base..."
gzip -d -c "$SRC_IMAGE" > "$IMG_FILE" 2>/dev/null || true

if [[ ! -f "$IMG_FILE" ]]; then
    error "Falha ao descompactar imagem"
    rm -rf "$WORK_DIR"
    exit 1
fi

IMG_SIZE=$(stat --format="%s" "$IMG_FILE")
if [[ $IMG_SIZE -lt 1000000 ]]; then
    error "Imagem descompactada muito pequena ($IMG_SIZE bytes)"
    rm -rf "$WORK_DIR"
    exit 1
fi

IMG_SIZE_MB=$((IMG_SIZE / 1048576))
ok "Imagem descompactada: ${IMG_SIZE_MB}MB"

# -----------------------------------------------------------
# Analisar tabela de partições
# -----------------------------------------------------------
info "Analisando partições..."

# Encontrar a partição SHARE (última partição Linux/ext4)
PART_INFO=$(fdisk -l "$IMG_FILE" 2>/dev/null | grep "^${IMG_FILE}" | tail -1)
SHARE_START=$(echo "$PART_INFO" | awk '{print $2}')
SHARE_END=$(echo "$PART_INFO" | awk '{print $3}')
SHARE_SECTORS=$((SHARE_END - SHARE_START + 1))
SHARE_CURRENT_MB=$((SHARE_SECTORS * 512 / 1048576))

info "Partição SHARE atual: start=$SHARE_START, ${SHARE_CURRENT_MB}MB"

if [[ $SHARE_SIZE_MB -le $SHARE_CURRENT_MB ]]; then
    info "Partição SHARE já é grande o suficiente"
else
    # -----------------------------------------------------------
    # Estratégia: truncar a imagem logo após a partição 1 (BOOT/sistema)
    # e criar uma nova partição SHARE do tamanho necessário
    # -----------------------------------------------------------
    EXPAND_MB=$((SHARE_SIZE_MB - SHARE_CURRENT_MB))
    info "Expandindo imagem em ${EXPAND_MB}MB..."
    dd if=/dev/zero bs=1M count=$EXPAND_MB >> "$IMG_FILE" 2>/dev/null
    NEW_IMG_SIZE=$(stat --format="%s" "$IMG_FILE")
    NEW_IMG_SIZE_MB=$((NEW_IMG_SIZE / 1048576))
    ok "Imagem expandida para ${NEW_IMG_SIZE_MB}MB"

    # Calcular o fim correto (em setores)
    NEW_TOTAL_SECTORS=$((NEW_IMG_SIZE / 512))
    NEW_SHARE_END=$((NEW_TOTAL_SECTORS - 1))
    NEW_SHARE_SECTORS=$((NEW_SHARE_END - SHARE_START + 1))

    info "Reescrevendo tabela de partições..."
    # Obter info da partição 1 para preservá-la
    PART1_INFO=$(fdisk -l "$IMG_FILE" 2>/dev/null | grep "^${IMG_FILE}" | head -1)
    PART1_START=$(echo "$PART1_INFO" | awk '{print $2}')
    # Se tem *, o campo shift
    if echo "$PART1_INFO" | grep -q '\*'; then
        PART1_START=$(echo "$PART1_INFO" | awk '{print $3}')
        PART1_END=$(echo "$PART1_INFO" | awk '{print $4}')
    else
        PART1_END=$(echo "$PART1_INFO" | awk '{print $3}')
    fi

    # Usar sfdisk para reescrever a tabela completa
    # Formato: start, size, type
    {
        echo "label: dos"
        echo "${PART1_START},$((PART1_END - PART1_START + 1)),c"
        echo "${SHARE_START},${NEW_SHARE_SECTORS},83"
    } | sfdisk "$IMG_FILE" --force --no-reread 2>&1 || true

    # Verificar resultado
    PART_INFO_NEW=$(fdisk -l "$IMG_FILE" 2>/dev/null | grep "^${IMG_FILE}" | tail -1)
    SHARE_START_NEW=$(echo "$PART_INFO_NEW" | awk '{print $2}')
    SHARE_END_NEW=$(echo "$PART_INFO_NEW" | awk '{print $3}')
    SHARE_SECTORS_NEW=$((SHARE_END_NEW - SHARE_START_NEW + 1))
    SHARE_FINAL_MB=$((SHARE_SECTORS_NEW * 512 / 1048576))

    if [[ $SHARE_FINAL_MB -lt $SHARE_SIZE_MB ]]; then
        warn "Partição ficou com ${SHARE_FINAL_MB}MB (esperado ${SHARE_SIZE_MB}MB)"
        warn "A imagem pode não ter espaço para todas as ROMs"
    else
        ok "Partição SHARE: ${SHARE_FINAL_MB}MB"
    fi

    # Criar filesystem ext4 do tamanho certo e escrever na posição
    info "Criando filesystem ext4 (${SHARE_FINAL_MB}MB)..."
    dd if=/dev/zero of="$WORK_DIR/share.ext4" bs=1M count=$SHARE_FINAL_MB 2>/dev/null
    mke2fs -t ext4 -L SHARE -m 0 -q "$WORK_DIR/share.ext4"

    # Escrever na imagem
    dd if="$WORK_DIR/share.ext4" of="$IMG_FILE" bs=512 seek=$SHARE_START_NEW conv=notrunc 2>/dev/null
    rm -f "$WORK_DIR/share.ext4"
    ok "Filesystem ext4 criado"
fi

# -----------------------------------------------------------
# Montar partição SHARE via fuse2fs
# -----------------------------------------------------------
# Recalcular offset final (pode ter mudado após expansão)
PART_INFO=$(fdisk -l "$IMG_FILE" 2>/dev/null | grep "^${IMG_FILE}" | tail -1)
SHARE_START=$(echo "$PART_INFO" | awk '{print $2}')
SHARE_OFFSET=$((SHARE_START * 512))

info "Montando partição SHARE via fuse2fs (offset=$SHARE_OFFSET)..."
fuse2fs "$IMG_FILE" "$MOUNT_DIR" -o fakeroot,offset=$SHARE_OFFSET 2>/dev/null || {
    error "Falha ao montar via fuse2fs. Abortando."
    rm -rf "$WORK_DIR"
    exit 1
}

ok "Partição SHARE montada em $MOUNT_DIR"

# -----------------------------------------------------------
# Copiar dados
# -----------------------------------------------------------
info "Copiando dados migrados para a imagem..."
echo ""

# Sistema/config
info "  system/ (batocera.conf, es_input, es_settings)..."
mkdir -p "$MOUNT_DIR/system/.emulationstation"
cp "$PROJECT_ROOT/userdata/system/batocera.conf" "$MOUNT_DIR/system/"
cp "$PROJECT_ROOT/userdata/system/.emulationstation/es_input.cfg" "$MOUNT_DIR/system/.emulationstation/" 2>/dev/null || true
cp "$PROJECT_ROOT/userdata/system/.emulationstation/es_settings.cfg" "$MOUNT_DIR/system/.emulationstation/" 2>/dev/null || true

# BIOS
info "  bios/..."
if [[ -d "$FINTENDO_ROOT/SHARE/bios" ]]; then
    mkdir -p "$MOUNT_DIR/bios"
    cp -aL "$FINTENDO_ROOT/SHARE/bios/"* "$MOUNT_DIR/bios/" 2>/dev/null || true
fi

# ROMs (a parte grande — segue symlinks)
info "  roms/ (isso pode levar vários minutos)..."

# Mapeamento de sistemas
declare -A SYS_MAP=(
    ["fba"]="fbneo" ["fba_libretro"]="fbneo"
    ["snesh"]="snes" ["nesh"]="nes"
    ["megadriveh"]="megadrive" ["tectoy"]="mastersystem"
)

mkdir -p "$MOUNT_DIR/roms"
sys_count=0
for sys_dir in "$FINTENDO_ROOT/SHARE/roms"/*/; do
    [[ -d "$sys_dir" ]] || continue
    sys_name="$(basename "$sys_dir")"
    file_count=$(find "$sys_dir" -maxdepth 1 -type f 2>/dev/null | wc -l)
    subdir_count=$(find "$sys_dir" -maxdepth 1 -type d ! -path "$sys_dir" 2>/dev/null | wc -l)
    [[ $file_count -eq 0 && $subdir_count -eq 0 ]] && continue

    dest_name="${SYS_MAP[$sys_name]:-$sys_name}"
    case "$sys_name" in
        snesh)      dest_path="$MOUNT_DIR/roms/snes/hacks" ;;
        nesh)       dest_path="$MOUNT_DIR/roms/nes/hacks" ;;
        megadriveh) dest_path="$MOUNT_DIR/roms/megadrive/hacks" ;;
        tectoy)     dest_path="$MOUNT_DIR/roms/mastersystem/tectoy" ;;
        *)          dest_path="$MOUNT_DIR/roms/$dest_name" ;;
    esac

    mkdir -p "$dest_path"
    cp -a "$sys_dir"* "$dest_path/" 2>/dev/null || true
    cp -a "$sys_dir".[!.]* "$dest_path/" 2>/dev/null || true
    sys_count=$((sys_count + 1))
    echo -ne "    [$sys_count] $sys_name ($file_count)...\033[K\r"
done
echo -ne "\033[K"
ok "  $sys_count sistemas copiados"

# Saves
info "  saves/..."
if [[ -d "$FINTENDO_ROOT/SHARE/saves" ]]; then
    for save_dir in "$FINTENDO_ROOT/SHARE/saves"/*/; do
        [[ -d "$save_dir" ]] || continue
        save_sys="$(basename "$save_dir")"
        save_count=$(find "$save_dir" -maxdepth 1 -type f 2>/dev/null | wc -l)
        [[ $save_count -eq 0 ]] && continue
        save_dest="${SYS_MAP[$save_sys]:-$save_sys}"
        mkdir -p "$MOUNT_DIR/saves/$save_dest"
        cp -a "$save_dir"* "$MOUNT_DIR/saves/$save_dest/" 2>/dev/null || true
    done
fi

# Música
if [[ -d "$FINTENDO_ROOT/SHARE/music" ]]; then
    music_count=$(find "$FINTENDO_ROOT/SHARE/music" -maxdepth 1 -type f 2>/dev/null | wc -l)
    if [[ $music_count -gt 0 ]]; then
        info "  music/ ($music_count faixas)..."
        mkdir -p "$MOUNT_DIR/music"
        cp -a "$FINTENDO_ROOT/SHARE/music/"* "$MOUNT_DIR/music/" 2>/dev/null || true
    fi
fi

echo ""

# -----------------------------------------------------------
# Desmontar
# -----------------------------------------------------------
info "Desmontando..."
fusermount3 -u "$MOUNT_DIR"
ok "Imagem finalizada"

# -----------------------------------------------------------
# Comprimir
# -----------------------------------------------------------
info "Comprimindo imagem (isso pode levar alguns minutos)..."
FINAL_IMG="$OUTPUT_DIR/fintendo-${BOARD}.img"
mv "$IMG_FILE" "$FINAL_IMG"

gzip -f "$FINAL_IMG" 2>/dev/null || true
FINAL_FILE="${FINAL_IMG}.gz"

if [[ -f "$FINAL_FILE" ]]; then
    FINAL_SIZE=$(du -h "$FINAL_FILE" | cut -f1)
    ok "Imagem comprimida: $FINAL_FILE ($FINAL_SIZE)"
else
    # Se gzip falhou, manter descomprimida
    FINAL_FILE="$FINAL_IMG"
    FINAL_SIZE=$(du -h "$FINAL_FILE" | cut -f1)
    ok "Imagem (não comprimida): $FINAL_FILE ($FINAL_SIZE)"
fi

# Limpar work dir
rm -rf "$WORK_DIR"

echo ""
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo ""
echo "  Imagem pronta: $FINAL_FILE"
echo "  Tamanho: $FINAL_SIZE"
echo ""
echo "  Para gravar no SD card:"
echo "    gunzip -c '$FINAL_FILE' | sudo dd of=/dev/sdX bs=4M status=progress"
echo ""
echo "  Ou use balenaEtcher (aceita .img.gz direto)"
echo ""
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
