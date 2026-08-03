#!/bin/bash
#
# migrate.sh — Script principal de migração Recalbox -> Batocera
#
# Este script orquestra toda a migração do projeto fintendo:
#   1. Converte recalbox.conf -> batocera.conf
#   2. Migra ROMs, BIOS e saves (com renomeação de sistemas)
#   3. Converte gamelists e configurações do EmulationStation
#
# Uso:
#   ./migrate.sh                  # Migração com symlinks (rápida, para dev)
#   ./migrate.sh --copy           # Migração com cópia (para deploy no SD)
#   ./migrate.sh --deploy /mnt/sd # Copia tudo para a partição SHARE do Batocera
#
# Pré-requisitos:
#   - Partições do SD do Recalbox montadas (SHARE/)
#   - bash 4+ (para arrays associativos)
#

set -eo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(dirname "$SCRIPT_DIR")"

# -----------------------------------------------------------
# Parse de argumentos
# -----------------------------------------------------------
MODE="--symlink"
DEPLOY_PATH=""

case "${1:-}" in
    --copy)
        MODE="--copy"
        ;;
    --move)
        MODE="--move"
        ;;
    --symlink)
        MODE="--symlink"
        ;;
    --deploy)
        MODE="--copy"
        DEPLOY_PATH="${2:-}"
        if [[ -z "$DEPLOY_PATH" ]]; then
            echo "ERRO: --deploy requer o caminho da partição SHARE do Batocera"
            echo "Uso: $0 --deploy /caminho/para/share"
            exit 1
        fi
        if [[ ! -d "$DEPLOY_PATH" ]]; then
            echo "ERRO: Caminho não encontrado: $DEPLOY_PATH"
            exit 1
        fi
        ;;
    --help|-h)
        cat <<EOF
Uso: $0 [MODO] [OPÇÕES]

MODOS:
  --symlink       Cria links simbólicos (padrão, rápido, para desenvolvimento)
  --copy          Copia todos os arquivos (para preparar deploy)
  --move          Move os arquivos (libera espaço na origem)
  --deploy PATH   Copia e faz deploy direto na partição SHARE montada do Batocera

EXEMPLOS:
  $0                          # Preparar migração local com symlinks
  $0 --copy                   # Preparar migração com cópia real dos arquivos
  $0 --deploy /mnt/batocera   # Deploy direto no SD card montado

ESTRUTURA GERADA:
  BATOCERA/userdata/
  ├── bios/                   # BIOS dos emuladores
  ├── roms/                   # ROMs organizadas por sistema
  │   ├── snes/
  │   ├── nes/
  │   ├── fbneo/              # (antigo fba/fba_libretro)
  │   └── ...
  ├── saves/                  # Save states e saves
  ├── system/
  │   ├── batocera.conf       # Configuração principal
  │   └── .emulationstation/  # Controles, gamelists, settings
  ├── screenshots/
  └── music/

EOF
        exit 0
        ;;
    "")
        ;;
    *)
        echo "Opção desconhecida: $1"
        echo "Use $0 --help para ver as opções"
        exit 1
        ;;
esac

# -----------------------------------------------------------
# Paths
# -----------------------------------------------------------
SHARE_DIR="$PROJECT_ROOT/../SHARE"
ROMS_SRC="$SHARE_DIR/roms"
OUTPUT_DIR="$PROJECT_ROOT/userdata"

# Validar que as fontes existem
if [[ ! -d "$ROMS_SRC" ]]; then
    echo "ERRO: Diretório de ROMs não encontrado: $ROMS_SRC"
    echo "Certifique-se de que a partição SHARE está montada."
    exit 1
fi

# -----------------------------------------------------------
# Banner
# -----------------------------------------------------------
cat <<'BANNER'

  ╔═══════════════════════════════════════════════════════════╗
  ║      FINTENDO -- Migracao Recalbox -> Batocera            ║
  ║                                                           ║
  ║  Recalbox 18.07 (rpi3) -> Batocera 39+ (multi-board)      ║
  ╚═══════════════════════════════════════════════════════════╝

BANNER

echo "Configuração:"
echo "  Modo:         $MODE"
echo "  Origem:       $SHARE_DIR"
echo "  Destino:      $OUTPUT_DIR"
if [[ -n "$DEPLOY_PATH" ]]; then
    echo "  Deploy para:  $DEPLOY_PATH"
fi
echo ""
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo ""

# -----------------------------------------------------------
# Limpar saída anterior (se existir)
# -----------------------------------------------------------
if [[ -d "$OUTPUT_DIR/roms" ]]; then
    echo "[CLEAN] Removendo migração anterior..."
    rm -rf "$OUTPUT_DIR/roms" "$OUTPUT_DIR/bios" "$OUTPUT_DIR/saves"
    rm -f "$OUTPUT_DIR/system/batocera.conf"
    rm -rf "$OUTPUT_DIR/system/.emulationstation"
    echo ""
fi

# -----------------------------------------------------------
# ETAPA 1: Converter configuração
# -----------------------------------------------------------
echo "━━━ ETAPA 1/3: Convertendo configuração ━━━"
echo ""
bash "$SCRIPT_DIR/convert-config.sh" \
    "$SHARE_DIR/system/recalbox.conf" \
    "$OUTPUT_DIR/system/batocera.conf"
echo ""

# -----------------------------------------------------------
# ETAPA 2: Migrar ROMs, BIOS e Saves
# -----------------------------------------------------------
echo "━━━ ETAPA 2/3: Migrando ROMs, BIOS e saves ━━━"
echo ""
bash "$SCRIPT_DIR/migrate-roms.sh" "$MODE" "$ROMS_SRC" "$OUTPUT_DIR/roms"
echo ""

# -----------------------------------------------------------
# ETAPA 3: Converter gamelists e configs do EmulationStation
# -----------------------------------------------------------
echo "━━━ ETAPA 3/3: Convertendo gamelists e EmulationStation ━━━"
echo ""
bash "$SCRIPT_DIR/convert-gamelists.sh" "$ROMS_SRC" "$OUTPUT_DIR/roms"
echo ""

# -----------------------------------------------------------
# Copiar extras (music, screenshots)
# -----------------------------------------------------------
echo "━━━ EXTRAS ━━━"
echo ""

MUSIC_SRC="$SHARE_DIR/music"
if [[ -d "$MUSIC_SRC" ]] && [[ $(find "$MUSIC_SRC" -maxdepth 1 -type f 2>/dev/null | wc -l) -gt 0 ]]; then
    echo "==> Copiando música de fundo..."
    mkdir -p "$OUTPUT_DIR/music"
    case "$MODE" in
        --symlink)
            abs_music="$(cd "$MUSIC_SRC" && pwd)"
            find "$abs_music" -maxdepth 1 -type f | while read -r f; do
                ln -sf "$f" "$OUTPUT_DIR/music/$(basename "$f")"
            done
            ;;
        --copy)
            cp -a "$MUSIC_SRC"/* "$OUTPUT_DIR/music/" 2>/dev/null || true
            ;;
        --move)
            mv "$MUSIC_SRC"/* "$OUTPUT_DIR/music/" 2>/dev/null || true
            ;;
    esac
    music_count=$(find "$MUSIC_SRC" -maxdepth 1 -type f | wc -l)
    echo "    $music_count arquivos de música copiados"
fi

SCREENSHOTS_SRC="$SHARE_DIR/screenshots"
if [[ -d "$SCREENSHOTS_SRC" ]] && [[ $(find "$SCREENSHOTS_SRC" -maxdepth 1 -type f 2>/dev/null | wc -l) -gt 0 ]]; then
    echo "==> Copiando screenshots..."
    mkdir -p "$OUTPUT_DIR/screenshots"
    case "$MODE" in
        --symlink)
            abs_ss="$(cd "$SCREENSHOTS_SRC" && pwd)"
            find "$abs_ss" -maxdepth 1 -type f | while read -r f; do
                ln -sf "$f" "$OUTPUT_DIR/screenshots/$(basename "$f")"
            done
            ;;
        --copy)
            cp -a "$SCREENSHOTS_SRC"/* "$OUTPUT_DIR/screenshots/" 2>/dev/null || true
            ;;
        --move)
            mv "$SCREENSHOTS_SRC"/* "$OUTPUT_DIR/screenshots/" 2>/dev/null || true
            ;;
    esac
    ss_count=$(find "$SCREENSHOTS_SRC" -maxdepth 1 -type f | wc -l)
    echo "    $ss_count screenshots copiadas"
fi

echo ""

# -----------------------------------------------------------
# Deploy (se solicitado)
# -----------------------------------------------------------
if [[ -n "$DEPLOY_PATH" ]]; then
    echo "━━━ DEPLOY ━━━"
    echo ""
    echo "==> Copiando dados para $DEPLOY_PATH..."
    echo "    Isso pode demorar alguns minutos dependendo do tamanho das ROMs."
    echo ""

    # Batocera espera os dados direto em /userdata/ na partição SHARE
    # Se o path já é a raiz da partição, os dados vão em $DEPLOY_PATH/
    # Se é um subdiretório, ajustar conforme necessário

    cp -aL "$OUTPUT_DIR/system" "$DEPLOY_PATH/"
    echo "    [OK] system/ (batocera.conf, es_input.cfg, es_settings.cfg)"

    cp -aL "$OUTPUT_DIR/bios" "$DEPLOY_PATH/" 2>/dev/null || true
    echo "    [OK] bios/"

    cp -aL "$OUTPUT_DIR/saves" "$DEPLOY_PATH/" 2>/dev/null || true
    echo "    [OK] saves/"

    echo "    [..] roms/ (copiando ~9500 arquivos...)"
    cp -aL "$OUTPUT_DIR/roms" "$DEPLOY_PATH/"
    echo "    [OK] roms/"

    if [[ -d "$OUTPUT_DIR/music" ]]; then
        cp -aL "$OUTPUT_DIR/music" "$DEPLOY_PATH/" 2>/dev/null || true
        echo "    [OK] music/"
    fi

    if [[ -d "$OUTPUT_DIR/screenshots" ]]; then
        cp -aL "$OUTPUT_DIR/screenshots" "$DEPLOY_PATH/" 2>/dev/null || true
        echo "    [OK] screenshots/"
    fi

    echo ""
    echo "==> Deploy concluído em $DEPLOY_PATH"
fi

# -----------------------------------------------------------
# Resumo final
# -----------------------------------------------------------
echo ""
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
cat <<'DONE'

  ✔ Migração concluída com sucesso!

  PRÓXIMOS PASSOS:
  1. Baixe a imagem Batocera para seu board:
     - Orange Pi 5:     batocera-rk3588-orangepi-5-42-20251015.img.gz
     - Orange Pi 5B:    batocera-rk3588-orangepi-5b-41-20241231.img.gz
     - Orange Pi 4 LTS: batocera-rk3399-orangepi4-lts-40-20240801.img.gz
     - Odroid C4:       batocera-s905gen3-odroidc4-39-20240303.img.gz
     - Odroid C2:       batocera-s905-odroidc2-39-20240303.img.gz

  2. Grave a imagem no SD card (balenaEtcher ou dd)

  3. Faça o primeiro boot (Batocera criará a partição SHARE)

  4. Monte a partição SHARE e copie os dados:
     sudo mount /dev/sdX3 /mnt/batocera
     cp -aL BATOCERA/userdata/* /mnt/batocera/

     Ou re-execute este script com --deploy:
     ./migrate.sh --deploy /mnt/batocera

  5. Configure WiFi manualmente no primeiro boot
     (a senha encriptada do Recalbox não é compatível)

DONE
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"

exit 0
