#!/bin/bash
#
# build-multi.sh — Gera imagens para múltiplos boards reaproveitando dados
#
# Otimização: copia os dados (ROMs, BIOS, saves) UMA VEZ e reutiliza
# para cada board, evitando re-copiar 25GB+ por imagem.
#
# Uso:
#   ./build-multi.sh BOARD1 BOARD2 ...
#   ./build-multi.sh rpi3 rpi3bplus orangepi4pro rpi5
#

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(dirname "$SCRIPT_DIR")"
FINTENDO_ROOT="$(dirname "$PROJECT_ROOT")"
IMAGES_DIR="$FINTENDO_ROOT/images"
OUTPUT_DIR="$FINTENDO_ROOT/output"

# Garantir que /usr/sbin está no PATH (mke2fs, sfdisk, fdisk)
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
    ["x86"]="x86/batocera-x86-30-20210302.img.gz"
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
BOARDS=("$@")

if [[ ${#BOARDS[@]} -eq 0 || "${BOARDS[0]}" == "--help" || "${BOARDS[0]}" == "-h" ]]; then
    echo "Uso: $0 BOARD1 [BOARD2 ...]"
    echo ""
    echo "Gera imagens para múltiplos boards reaproveitando dados (mais rápido)."
    echo ""
    echo "Exemplo: $0 rpi3 rpi3bplus orangepi4pro rpi5"
    echo ""
    echo "Boards: $(echo "${!BOARD_IMAGES[@]}" | tr ' ' '\n' | sort | tr '\n' ' ')"
    exit 0
fi

# Validar boards
for BOARD in "${BOARDS[@]}"; do
    if [[ -z "${BOARD_IMAGES[$BOARD]:-}" ]]; then
        error "Board desconhecido: $BOARD"
        echo "Disponíveis: $(echo "${!BOARD_IMAGES[@]}" | tr ' ' '\n' | sort | tr '\n' ' ')"
        exit 1
    fi
    SRC_IMAGE="$IMAGES_DIR/${BOARD_IMAGES[$BOARD]}"
    if [[ ! -f "$SRC_IMAGE" ]]; then
        error "Imagem Batocera não encontrada para '$BOARD': $SRC_IMAGE"
        echo "Rode: make download BOARD=$BOARD"
        exit 1
    fi
done

# Verificar dependências
for cmd in fuse2fs fusermount3 gzip mke2fs sfdisk; do
    if ! command -v "$cmd" &>/dev/null; then
        error "Comando não encontrado: $cmd"
        echo "Instale com: sudo apt install e2fsprogs fuse3 fdisk"
        exit 1
    fi
done

# Verificar dados fonte
if [[ ! -d "$FINTENDO_ROOT/SHARE/roms" ]]; then
    error "Partição SHARE não montada (sem ROMs)"
    echo "Rode: make mount"
    exit 1
fi

# Tamanho máximo da imagem: cabe em SD de 32GB
# Cartões de 32GB variam de 29.1-29.8 GiB. Usamos 29800MB como limite
# seguro que funciona com qualquer cartão 32GB do mercado.
MAX_IMAGE_MB=29800

# Sistemas pesados que podem ser excluídos para caber no SD, ordenados por
# "menos provável de rodar bem em SBCs menores" primeiro
EXPENDABLE_SYSTEMS=("dreamcast" "psp" "saturn" "gamecube" "wii" "nds" "scummvm" "pcenginecd")

echo ""
echo "╔═══════════════════════════════════════════════════════╗"
echo "║        FINTENDO 2.0 -- Build Multi-Board              ║"
echo "╚═══════════════════════════════════════════════════════╝"
echo ""
info "Boards: ${BOARDS[*]}"
info "Máximo por imagem: ${MAX_IMAGE_MB}MB (SD 32GB)"
echo ""

mkdir -p "$OUTPUT_DIR"
SHARED_USERDATA="$OUTPUT_DIR/.shared-userdata"

# ═══════════════════════════════════════════════════════════════
# ETAPA 1: Preparar dados compartilhados (UMA VEZ)
# ═══════════════════════════════════════════════════════════════
if [[ -d "$SHARED_USERDATA" && -d "$SHARED_USERDATA/roms" ]]; then
    DATA_SIZE_KB=$(du -sk "$SHARED_USERDATA" | cut -f1)
    DATA_SIZE_MB=$((DATA_SIZE_KB / 1024))
    ok "Reutilizando dados já preparados: ${DATA_SIZE_MB}MB"
else
    info "ETAPA 1: Preparando dados Fintendo 2.0 (uma vez para todos os boards)..."
    echo ""
    rm -rf "$SHARED_USERDATA"
    mkdir -p "$SHARED_USERDATA"

    # ─── 1.1 Sistema (batocera.conf, ES configs) ─────────────────
    info "  [1/8] Configuração do sistema..."
    mkdir -p "$SHARED_USERDATA/system/.emulationstation"

    # batocera.conf (versão Fintendo 2.0 otimizada)
    if [[ -f "$PROJECT_ROOT/userdata/system/batocera.conf" ]]; then
        cp "$PROJECT_ROOT/userdata/system/batocera.conf" "$SHARED_USERDATA/system/"
    else
        error "batocera.conf não encontrado em BATOCERA/userdata/system/"
        exit 1
    fi

    # es_input.cfg (perfis de joystick — formato idêntico)
    cp "$FINTENDO_ROOT/SHARE/system/.emulationstation/es_input.cfg" \
        "$SHARED_USERDATA/system/.emulationstation/" 2>/dev/null || true

    # es_settings.cfg (convertido: paths recalbox → batocera)
    if [[ -f "$FINTENDO_ROOT/SHARE/system/.emulationstation/es_settings.cfg" ]]; then
        sed \
            -e 's|/recalbox/share/|/userdata/|g' \
            -e 's|/recalbox/scripts/|/usr/bin/|g' \
            -e 's|/recalbox/recalbox\.|/userdata/system/batocera.|g' \
            -e 's|value="rpi3"|value="auto"|g' \
            "$FINTENDO_ROOT/SHARE/system/.emulationstation/es_settings.cfg" \
            > "$SHARED_USERDATA/system/.emulationstation/es_settings.cfg"
    fi
    ok "  batocera.conf + es_input.cfg + es_settings.cfg"

    # ─── 1.2 Configs de emuladores ───────────────────────────────
    info "  [2/8] Configs de emuladores (retroarch, mupen64, ppsspp, shadersets)..."
    if [[ -d "$FINTENDO_ROOT/SHARE/system/configs" ]]; then
        cp -a "$FINTENDO_ROOT/SHARE/system/configs" "$SHARED_USERDATA/system/"
        # Converter paths /recalbox/share/ → /userdata/ nos configs
        find "$SHARED_USERDATA/system/configs" -type f \( -name "*.cfg" -o -name "*.ini" -o -name "*.conf" \) \
            -exec sed -i \
                -e 's|/recalbox/share/system/|/userdata/system/|g' \
                -e 's|/recalbox/share/bios/|/userdata/bios/|g' \
                -e 's|/recalbox/share/roms/|/userdata/roms/|g' \
                -e 's|/recalbox/share/|/userdata/|g' \
                -e 's|/recalbox/share_init/shaders/|/usr/share/batocera/shaders/|g' \
                -e 's|/recalbox/share_init/cheats/|/userdata/cheats/|g' \
                -e 's|/recalbox/share_init/system/|/userdata/system/|g' \
                -e 's|/recalbox/share_init/|/usr/share/batocera/|g' \
            {} +
        configs_count=$(find "$SHARED_USERDATA/system/configs" -type f | wc -l)
        ok "  configs/ ($configs_count arquivos, paths convertidos)"
    fi

    # ─── 1.3 Configs de emuladores extras (.hatari, .linapple, scummvm) ───
    info "  [3/8] Configs de emuladores clássicos (Hatari, Linapple, ScummVM)..."
    # Hatari (Atari ST)
    if [[ -f "$FINTENDO_ROOT/SHARE/system/.hatari/hatari.cfg" ]]; then
        mkdir -p "$SHARED_USERDATA/system/.hatari"
        cp -a "$FINTENDO_ROOT/SHARE/system/.hatari/"* "$SHARED_USERDATA/system/.hatari/"
    fi
    # Linapple (Apple II)
    if [[ -d "$FINTENDO_ROOT/SHARE/system/.linapple" ]]; then
        mkdir -p "$SHARED_USERDATA/system/.linapple"
        cp -a "$FINTENDO_ROOT/SHARE/system/.linapple/"* "$SHARED_USERDATA/system/.linapple/"
    fi
    # ScummVM
    if [[ -f "$FINTENDO_ROOT/SHARE/system/.config/scummvm/scummvm.ini" ]]; then
        mkdir -p "$SHARED_USERDATA/system/.config/scummvm"
        cp "$FINTENDO_ROOT/SHARE/system/.config/scummvm/scummvm.ini" \
            "$SHARED_USERDATA/system/.config/scummvm/"
    fi
    ok "  .hatari/ .linapple/ scummvm.ini"

    # ─── 1.4 Temas do EmulationStation ───────────────────────────
    if [[ -d "$FINTENDO_ROOT/SHARE/system/.emulationstation/themes" ]]; then
        themes_count=$(find "$FINTENDO_ROOT/SHARE/system/.emulationstation/themes" -type f 2>/dev/null | wc -l)
        if [[ $themes_count -gt 0 ]]; then
            info "  [4/8] Temas ES ($themes_count arquivos)..."
            cp -a "$FINTENDO_ROOT/SHARE/system/.emulationstation/themes" \
                "$SHARED_USERDATA/system/.emulationstation/"
            ok "  themes/"
        else
            info "  [4/8] Temas ES: usando tema padrão do Batocera"
        fi
    else
        info "  [4/8] Temas ES: usando tema padrão do Batocera"
    fi

    # ─── 1.5 BIOS ────────────────────────────────────────────────
    info "  [5/8] BIOS..."
    mkdir -p "$SHARED_USERDATA/bios"
    cp -a "$FINTENDO_ROOT/SHARE/bios/"* "$SHARED_USERDATA/bios/" 2>/dev/null || true
    bios_count=$(find "$SHARED_USERDATA/bios" -type f | wc -l)
    ok "  bios/ ($bios_count arquivos)"

    # ─── 1.6 ROMs + Gamelists + Imagens de scrape ────────────────
    info "  [6/8] ROMs com gamelists e imagens (pode levar vários minutos)..."
    mkdir -p "$SHARED_USERDATA/roms"
    sys_count=0
    for sys_dir in "$FINTENDO_ROOT/SHARE/roms"/*/; do
        [[ -d "$sys_dir" ]] || continue
        sys_name="$(basename "$sys_dir")"

        file_count=$(find "$sys_dir" -maxdepth 1 -type f 2>/dev/null | wc -l)
        subdir_count=$(find "$sys_dir" -maxdepth 1 -type d ! -path "$sys_dir" 2>/dev/null | wc -l)
        [[ $file_count -eq 0 && $subdir_count -eq 0 ]] && continue

        dest_name="${SYS_MAP[$sys_name]:-$sys_name}"
        case "$sys_name" in
            snesh)      dest_path="$SHARED_USERDATA/roms/snes/hacks" ;;
            nesh)       dest_path="$SHARED_USERDATA/roms/nes/hacks" ;;
            megadriveh) dest_path="$SHARED_USERDATA/roms/megadrive/hacks" ;;
            tectoy)     dest_path="$SHARED_USERDATA/roms/mastersystem/tectoy" ;;
            *)          dest_path="$SHARED_USERDATA/roms/$dest_name" ;;
        esac

        mkdir -p "$dest_path"
        # Copia ROMs + downloaded_images/ + gamelist.xml (tudo recursivo)
        cp -a "$sys_dir"* "$dest_path/" 2>/dev/null || true
        cp -a "$sys_dir".[!.]* "$dest_path/" 2>/dev/null || true
        sys_count=$((sys_count + 1))
        printf "\r\033[K    [%d] %s (%d arquivos)" "$sys_count" "$sys_name" "$file_count"
    done
    echo ""
    ok "  roms/ ($sys_count sistemas)"

    # Converter gamelists com paths absolutos (/recalbox/share/roms/...)
    info "  Convertendo paths nas gamelists..."
    gamelist_fixed=0
    find "$SHARED_USERDATA/roms" -name "gamelist.xml" -type f | while read -r gl; do
        if grep -q "/recalbox/share" "$gl" 2>/dev/null; then
            sed -i \
                -e 's|/recalbox/share/roms/[^/]*/|./|g' \
                -e 's|/recalbox/share/|/userdata/|g' \
                "$gl"
            gamelist_fixed=$((gamelist_fixed + 1))
        fi
    done
    # Converter gamelists de sistemas hack (ajustar paths para subpasta)
    if [[ -f "$SHARED_USERDATA/roms/snes/hacks/gamelist.xml" ]]; then
        bash "$SCRIPT_DIR/convert-gamelists.sh" \
            "$FINTENDO_ROOT/SHARE/roms" "$SHARED_USERDATA/roms" 2>/dev/null || true
    fi
    gamelists_total=$(find "$SHARED_USERDATA/roms" -name "gamelist.xml" -type f | wc -l)
    images_total=$(find "$SHARED_USERDATA/roms" -path "*/downloaded_images/*" -type f | wc -l)
    ok "  $gamelists_total gamelists + $images_total imagens de scrape"

    # ─── 1.7 Saves ───────────────────────────────────────────────
    info "  [7/8] Saves..."
    if [[ -d "$FINTENDO_ROOT/SHARE/saves" ]]; then
        for save_dir in "$FINTENDO_ROOT/SHARE/saves"/*/; do
            [[ -d "$save_dir" ]] || continue
            save_sys="$(basename "$save_dir")"
            save_count=$(find "$save_dir" -maxdepth 1 -type f 2>/dev/null | wc -l)
            [[ $save_count -eq 0 ]] && continue
            save_dest="${SYS_MAP[$save_sys]:-$save_sys}"
            mkdir -p "$SHARED_USERDATA/saves/$save_dest"
            cp -a "$save_dir"* "$SHARED_USERDATA/saves/$save_dest/" 2>/dev/null || true
        done
    fi
    saves_count=$(find "$SHARED_USERDATA/saves" -type f 2>/dev/null | wc -l)
    ok "  saves/ ($saves_count arquivos)"

    # ─── 1.8 SSH (authorized_keys) ───────────────────────────────
    info "  [8/10] Chaves SSH..."
    mkdir -p "$SHARED_USERDATA/system/ssh"
    curl -sL "https://github.com/rafaelfino.keys" > "$SHARED_USERDATA/system/ssh/authorized_keys" 2>/dev/null
    if [[ -s "$SHARED_USERDATA/system/ssh/authorized_keys" ]]; then
        keys_count=$(wc -l < "$SHARED_USERDATA/system/ssh/authorized_keys")
        ok "  ssh/authorized_keys ($keys_count chaves)"
    else
        warn "  Não foi possível baixar chaves SSH (sem internet?)"
    fi

    # ─── 1.9 Splash screen ──────────────────────────────────────
    info "  [9/10] Splash screen..."
    if [[ -d "$PROJECT_ROOT/userdata/splash" ]]; then
        mkdir -p "$SHARED_USERDATA/splash"
        cp -a "$PROJECT_ROOT/userdata/splash/"* "$SHARED_USERDATA/splash/"
        ok "  splash/ (vídeo + legenda Fintendo 2.0)"
    fi

    # ─── 1.10 Música (BGM do EmulationStation) ───────────────────
    info "  [10/10] Músicas BGM..."
    if [[ -d "$FINTENDO_ROOT/SHARE/music" ]]; then
        music_count=$(find "$FINTENDO_ROOT/SHARE/music" -maxdepth 1 -type f 2>/dev/null | wc -l)
        if [[ $music_count -gt 0 ]]; then
            mkdir -p "$SHARED_USERDATA/music"
            cp -a "$FINTENDO_ROOT/SHARE/music/"* "$SHARED_USERDATA/music/" 2>/dev/null || true
            ok "  music/ ($music_count faixas)"
        fi
    fi

    DATA_SIZE_KB=$(du -sk "$SHARED_USERDATA" | cut -f1)
    DATA_SIZE_MB=$((DATA_SIZE_KB / 1024))
    echo ""
    echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
    ok "Fintendo 2.0 — Dados preparados: ${DATA_SIZE_MB}MB"
    echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
fi

echo ""

# ═══════════════════════════════════════════════════════════════
# ETAPA 2: Gerar imagem para cada board
# ═══════════════════════════════════════════════════════════════
DATA_SIZE_KB=$(du -sk "$SHARED_USERDATA" | cut -f1)
DATA_SIZE_MB=$((DATA_SIZE_KB / 1024))
SHARE_SIZE_MB_IDEAL=$(( DATA_SIZE_MB + DATA_SIZE_MB * 10 / 100 + 128 ))

SUCCEEDED=()
FAILED=()

for BOARD in "${BOARDS[@]}"; do
    echo ""
    echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
    echo -e "  ${BOLD}Gerando imagem: $BOARD${NC}"
    echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
    echo ""

    SRC_IMAGE="$IMAGES_DIR/${BOARD_IMAGES[$BOARD]}"
    WORK_DIR="$OUTPUT_DIR/.work-$BOARD"
    MOUNT_DIR="$WORK_DIR/mnt"
    IMG_FILE="$WORK_DIR/fintendo2-${BOARD}.img"

    # Limpar trabalho anterior
    fusermount3 -u "$MOUNT_DIR" 2>/dev/null || true
    rm -rf "$WORK_DIR"
    mkdir -p "$WORK_DIR" "$MOUNT_DIR"

    # --- Descompactar imagem base ---
    info "Descompactando imagem base..."
    gzip -d -c "$SRC_IMAGE" > "$IMG_FILE" 2>/dev/null || true

    if [[ ! -f "$IMG_FILE" ]]; then
        error "Falha ao descompactar imagem para $BOARD"
        FAILED+=("$BOARD")
        continue
    fi

    IMG_SIZE=$(stat --format="%s" "$IMG_FILE" 2>/dev/null || wc -c < "$IMG_FILE")
    IMG_SIZE_MB=$((IMG_SIZE / 1048576))
    ok "Imagem base: ${IMG_SIZE_MB}MB"

    # --- Partição SHARE ---
    info "Configurando partição SHARE..."

    # Detectar layout de partições usando sfdisk -d (output estruturado, independente de locale)
    # Formato: /path : start=X, size=Y, type=Z
    SFDISK_DUMP=$(sfdisk -d "$IMG_FILE" 2>/dev/null)

    LAST_END=0
    PART_COUNT=0
    SFDISK_ENTRIES=""
    while IFS= read -r line; do
        # Pular linhas de header (label:, device:, etc)
        [[ "$line" == *" : start="* ]] || continue

        p_start=$(echo "$line" | grep -oP 'start=\s*\K[0-9]+')
        p_size=$(echo "$line" | grep -oP 'size=\s*\K[0-9]+')
        p_type=$(echo "$line" | grep -oP 'type=\K[0-9a-fA-F]+')

        # Ignorar protective GPT (type ee) e entradas inválidas
        [[ "$p_type" == "ee" ]] && continue
        [[ -z "$p_start" || -z "$p_size" ]] && continue
        [[ "$p_start" -lt 2 ]] 2>/dev/null && continue

        PART_COUNT=$((PART_COUNT + 1))
        p_end=$((p_start + p_size - 1))
        SFDISK_ENTRIES+="${p_start},${p_size},${p_type}"$'\n'

        [[ $p_end -gt $LAST_END ]] && LAST_END=$p_end
    done <<< "$SFDISK_DUMP"

    if [[ $LAST_END -eq 0 ]]; then
        error "Não foi possível detectar partições para $BOARD"
        rm -rf "$WORK_DIR"
        FAILED+=("$BOARD")
        continue
    fi

    # SHARE começa 1 setor após o fim da última partição, alinhada a 2048 setores
    SHARE_START=$(( (LAST_END + 1 + 2047) / 2048 * 2048 ))
    SHARE_START_BYTES=$((SHARE_START * 512))
    BOOT_OVERHEAD_MB=$((SHARE_START_BYTES / 1048576))

    info "Partições de boot/sistema: ${BOOT_OVERHEAD_MB}MB ($PART_COUNT partições)"
    info "SHARE começará no setor $SHARE_START"
    SHARE_SIZE_MB=$SHARE_SIZE_MB_IDEAL
    TOTAL_SIZE_BYTES=$((SHARE_START_BYTES + SHARE_SIZE_MB * 1048576))
    TOTAL_SIZE_MB=$((TOTAL_SIZE_BYTES / 1048576))

    # Aplicar cap de 32GB
    if [[ $TOTAL_SIZE_MB -gt $MAX_IMAGE_MB ]]; then
        warn "Imagem (${TOTAL_SIZE_MB}MB) excede ${MAX_IMAGE_MB}MB — aplicando cap"
        MAX_SHARE_BYTES=$((MAX_IMAGE_MB * 1048576 - SHARE_START_BYTES))
        MAX_SHARE_MB=$((MAX_SHARE_BYTES / 1048576))

        if [[ $MAX_SHARE_MB -lt $DATA_SIZE_MB ]]; then
            # Dados não cabem — tentar excluir sistemas dispensáveis
            EXCESS_MB=$((DATA_SIZE_MB - MAX_SHARE_MB))
            warn "Excesso de ${EXCESS_MB}MB — excluindo sistemas para caber..."

            EXCLUDED_DIR="$WORK_DIR/excluded"
            mkdir -p "$EXCLUDED_DIR"
            FREED_MB=0
            EXCLUDED_LIST=()

            for sys in "${EXPENDABLE_SYSTEMS[@]}"; do
                # Verificar se o sistema existe nos dados compartilhados
                SYS_DIR="$SHARED_USERDATA/roms/$sys"
                if [[ -d "$SYS_DIR" ]]; then
                    SYS_SIZE_KB=$(du -sk "$SYS_DIR" | cut -f1)
                    SYS_SIZE_MB=$((SYS_SIZE_KB / 1024))
                    if [[ $SYS_SIZE_MB -gt 0 ]]; then
                        # Mover para diretório de excluídos (preservar para outros boards)
                        mv "$SYS_DIR" "$EXCLUDED_DIR/$sys"
                        FREED_MB=$((FREED_MB + SYS_SIZE_MB))
                        EXCLUDED_LIST+=("$sys(${SYS_SIZE_MB}MB)")
                        warn "  Excluído: $sys (${SYS_SIZE_MB}MB) — liberou ${FREED_MB}MB"

                        if [[ $((DATA_SIZE_MB - FREED_MB)) -le $MAX_SHARE_MB ]]; then
                            break
                        fi
                    fi
                fi
            done

            # Recalcular com dados reduzidos
            EFFECTIVE_DATA_MB=$((DATA_SIZE_MB - FREED_MB))
            if [[ $EFFECTIVE_DATA_MB -gt $MAX_SHARE_MB ]]; then
                error "Mesmo excluindo sistemas dispensáveis, dados (${EFFECTIVE_DATA_MB}MB) > SHARE (${MAX_SHARE_MB}MB)"
                error "Excluídos: ${EXCLUDED_LIST[*]}"
                # Restaurar excluídos
                for sys in "${EXPENDABLE_SYSTEMS[@]}"; do
                    [[ -d "$EXCLUDED_DIR/$sys" ]] && mv "$EXCLUDED_DIR/$sys" "$SHARED_USERDATA/roms/$sys"
                done
                rm -rf "$WORK_DIR"
                FAILED+=("$BOARD")
                continue
            fi

            warn "Sistemas excluídos para $BOARD: ${EXCLUDED_LIST[*]}"
            # Ajustar SHARE ao efetivo
            SHARE_SIZE_MB=$MAX_SHARE_MB
        else
            SHARE_SIZE_MB=$MAX_SHARE_MB
        fi

        TOTAL_SIZE_BYTES=$((SHARE_START_BYTES + SHARE_SIZE_MB * 1048576))
        TOTAL_SIZE_MB=$((TOTAL_SIZE_BYTES / 1048576))
        warn "SHARE: ${SHARE_SIZE_MB}MB — Imagem final: ${TOTAL_SIZE_MB}MB (SD 32GB)"
    fi

    info "Imagem final: ${TOTAL_SIZE_MB}MB"

    # Redimensionar imagem para caber: boot + SHARE
    truncate -s "$TOTAL_SIZE_BYTES" "$IMG_FILE"

    # Reescrever tabela de partições preservando boot/sistema + nova SHARE
    TOTAL_SECTORS=$((TOTAL_SIZE_BYTES / 512))
    SHARE_SECTORS=$((TOTAL_SECTORS - SHARE_START))

    info "Escrevendo tabela de partições..."
    {
        echo "label: dos"
        echo -n "$SFDISK_ENTRIES"
        echo "${SHARE_START},${SHARE_SECTORS},83"
    } | sfdisk "$IMG_FILE" --force --no-reread 2>/dev/null || true

    # Criar ext4
    SHARE_OFFSET=$((SHARE_START * 512))
    SHARE_BLOCKS=$((SHARE_SECTORS * 512 / 4096))

    info "Criando filesystem ext4..."
    mke2fs -t ext4 -L SHARE -m 0 -b 4096 -q \
        -E offset=$SHARE_OFFSET \
        "$IMG_FILE" "$SHARE_BLOCKS" 2>/dev/null

    if [[ $? -ne 0 ]]; then
        warn "mke2fs offset fallback..."
        SHARE_FILE="$WORK_DIR/share.ext4"
        truncate -s $((SHARE_SECTORS * 512)) "$SHARE_FILE"
        mke2fs -t ext4 -L SHARE -m 0 -b 4096 -q "$SHARE_FILE" "$SHARE_BLOCKS"
        dd if="$SHARE_FILE" of="$IMG_FILE" bs=1048576 \
            seek=$((SHARE_OFFSET / 1048576)) conv=notrunc 2>/dev/null
        rm -f "$SHARE_FILE"
    fi

    # Montar com fuse2fs
    info "Montando e copiando dados..."
    fuse2fs "$IMG_FILE" "$MOUNT_DIR" -o fakeroot,offset=$SHARE_OFFSET 2>/dev/null
    if [[ $? -ne 0 ]]; then
        error "Falha ao montar via fuse2fs para $BOARD"
        rm -rf "$WORK_DIR"
        FAILED+=("$BOARD")
        continue
    fi

    # Copiar dados compartilhados
    cp -a "$SHARED_USERDATA"/* "$MOUNT_DIR/" 2>/dev/null || true
    cp -a "$SHARED_USERDATA"/.[!.]* "$MOUNT_DIR/" 2>/dev/null || true

    # Desmontar
    fusermount3 -u "$MOUNT_DIR"
    ok "Dados gravados"

    # Restaurar sistemas excluídos (para o próximo board)
    if [[ -d "$WORK_DIR/excluded" ]]; then
        for exc_dir in "$WORK_DIR/excluded"/*/; do
            [[ -d "$exc_dir" ]] || continue
            exc_name=$(basename "$exc_dir")
            mv "$exc_dir" "$SHARED_USERDATA/roms/$exc_name"
        done
    fi

    # --- Desabilitar autoresize no batocera-boot.conf (partição FAT32) ---
    info "Desabilitando autoresize na partição de boot..."
    BOOT_OFFSET=$(($(echo "$SFDISK_ENTRIES" | head -1 | cut -d, -f1) * 512))
    BOOT_SIZE=$(($(echo "$SFDISK_ENTRIES" | head -1 | cut -d, -f2) * 512))

    # Usar mtools para acessar FAT32 sem montar (via offset)
    export MTOOLS_SKIP_CHECK=1
    MTOOLSRC="$WORK_DIR/mtoolsrc"
    echo "drive c: file=\"$IMG_FILE\" offset=$BOOT_OFFSET" > "$MTOOLSRC"
    export MTOOLSRC

    # Extrair batocera-boot.conf, modificar, e reinjetar
    BOOT_CONF="$WORK_DIR/batocera-boot.conf"
    mcopy -i "$IMG_FILE@@$BOOT_OFFSET" ::/batocera-boot.conf "$BOOT_CONF" 2>/dev/null || true

    if [[ -f "$BOOT_CONF" ]]; then
        # Desabilitar autoresize e splash (já vem sem splash customizado)
        sed -i \
            -e 's/^autoresize=true/autoresize=false/' \
            -e 's/^autoresize=yes/autoresize=false/' \
            "$BOOT_CONF"
        # Garantir que autoresize está false
        if ! grep -q "^autoresize=" "$BOOT_CONF"; then
            echo "autoresize=false" >> "$BOOT_CONF"
        fi
        # Reinjetar o arquivo modificado
        mcopy -i "$IMG_FILE@@$BOOT_OFFSET" -o "$BOOT_CONF" ::/batocera-boot.conf 2>/dev/null
        ok "autoresize=false configurado"
    else
        warn "batocera-boot.conf não encontrado na partição de boot"
    fi
    unset MTOOLSRC

    # --- Mover imagem final ---
    FINAL_IMG="$OUTPUT_DIR/fintendo2-${BOARD}.img"
    mv "$IMG_FILE" "$FINAL_IMG"
    rm -rf "$WORK_DIR"

    FINAL_SIZE=$(du -h "$FINAL_IMG" | cut -f1)
    ok "Pronto: $FINAL_IMG ($FINAL_SIZE)"
    SUCCEEDED+=("$BOARD:$FINAL_IMG:$FINAL_SIZE")
done

# ═══════════════════════════════════════════════════════════════
# Resumo final
# ═══════════════════════════════════════════════════════════════
echo ""
echo ""
echo "╔═══════════════════════════════════════════════════════╗"
echo "║               RESULTADO FINAL                         ║"
echo "╚═══════════════════════════════════════════════════════╝"
echo ""

if [[ ${#SUCCEEDED[@]} -gt 0 ]]; then
    echo -e "  ${GREEN}Imagens geradas com sucesso:${NC}"
    echo ""
    for entry in "${SUCCEEDED[@]}"; do
        board=$(echo "$entry" | cut -d: -f1)
        file=$(echo "$entry" | cut -d: -f2)
        size=$(echo "$entry" | cut -d: -f3)
        printf "    %-15s %s (%s)\n" "$board" "$file" "$size"
    done
    echo ""
    echo "  Para gravar no SD:"
    echo "    sudo dd if=output/fintendo2-BOARD.img of=/dev/sdX bs=4M status=progress"
    echo ""
    echo "  Ou use balenaEtcher (aceita .img direto)"
fi

if [[ ${#FAILED[@]} -gt 0 ]]; then
    echo ""
    echo -e "  ${RED}Falhas:${NC} ${FAILED[*]}"
fi

echo ""
