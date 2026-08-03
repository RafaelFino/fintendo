#!/bin/bash
#
# download-base.sh — Baixa a imagem base do finoPi (Recalbox) do Google Drive
#
# A imagem base contém todas as ROMs, BIOS, saves e configurações originais
# do projeto Fintendo. É o ponto de partida para a migração para Batocera.
#
# Uso:
#   ./download-base.sh              Baixar e verificar
#   ./download-base.sh --mount      Baixar, verificar e montar as partições
#   ./download-base.sh --mount-only Apenas montar (imagem já baixada)
#

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(dirname "$SCRIPT_DIR")"
FINTENDO_ROOT="$(dirname "$PROJECT_ROOT")"

# -----------------------------------------------------------
# Configuração
# -----------------------------------------------------------
GDRIVE_FILE_ID="1D04KJziZYZo2hujKi04hkmr_r98wfNrl"
IMAGE_NAME="finoPi 32GB V1.0.6 - 20240519 - Recalbox.img"
IMAGE_DIR="$FINTENDO_ROOT/images/recalbox-original"
IMAGE_PATH="$IMAGE_DIR/$IMAGE_NAME"

# Pontos de montagem
BOOT_MNT="$FINTENDO_ROOT/BOOT"
RECALBOX_MNT="$FINTENDO_ROOT/RECALBOX"
SHARE_MNT="$FINTENDO_ROOT/SHARE"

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
# Função: Baixar do Google Drive (arquivos grandes)
# -----------------------------------------------------------
download_from_gdrive() {
    local file_id="$1"
    local output="$2"

    info "Baixando do Google Drive..."
    info "File ID: $file_id"
    info "Destino: $output"
    echo ""

    # Google Drive requer confirmação para arquivos grandes
    # Usar gdown se disponível (melhor), senão curl com workaround
    if command -v gdown &>/dev/null; then
        info "Usando gdown..."
        gdown "https://drive.google.com/uc?id=$file_id" -O "$output" --fuzzy
        return $?
    fi

    # Fallback: curl com extração do token de confirmação
    info "Usando curl (gdown não encontrado)..."
    info "Para melhor experiência, instale gdown: pip install gdown"
    echo ""

    local confirm_url="https://drive.google.com/uc?export=download&id=$file_id"
    local cookies="/tmp/gdrive_cookies_$$"

    # Primeira requisição para pegar o token de confirmação
    local confirm_page
    confirm_page=$(curl -sS -c "$cookies" -L "$confirm_url")

    # Extrair token de confirmação (para arquivos > 100MB)
    local confirm_token
    confirm_token=$(echo "$confirm_page" | grep -oP 'confirm=\K[^&"]+' | head -1)

    if [[ -z "$confirm_token" ]]; then
        # Tentar outro padrão
        confirm_token=$(echo "$confirm_page" | grep -oP 'uuid=\K[^&"]+' | head -1)
    fi

    if [[ -n "$confirm_token" ]]; then
        # Download com token
        curl -L -b "$cookies" \
            "https://drive.google.com/uc?export=download&confirm=$confirm_token&id=$file_id" \
            -o "$output" --progress-bar
    else
        # Tentar download direto (pode funcionar para links compartilhados recentes)
        curl -L -b "$cookies" \
            "https://drive.google.com/uc?export=download&id=$file_id" \
            -o "$output" --progress-bar
    fi

    rm -f "$cookies"

    # Verificar se baixou algo razoável (>1GB para uma imagem de 32GB)
    if [[ -f "$output" ]]; then
        local size
        size=$(stat --format="%s" "$output" 2>/dev/null || echo 0)
        if [[ $size -lt 1073741824 ]]; then
            # Pode ter baixado a página HTML de erro
            if file "$output" | grep -qi "html\|text"; then
                error "Download falhou — recebeu página HTML em vez da imagem"
                error "O Google Drive pode estar bloqueando o download."
                echo ""
                echo "  Alternativas:"
                echo "  1. Instale gdown: pip install gdown"
                echo "     Depois rode novamente: $0"
                echo ""
                echo "  2. Baixe manualmente:"
                echo "     https://drive.google.com/file/d/$file_id/view?usp=drive_link"
                echo "     Salve em: $output"
                echo ""
                rm -f "$output"
                return 1
            fi
        fi
    fi
}

# -----------------------------------------------------------
# Função: Montar imagem
# -----------------------------------------------------------
mount_image() {
    local img="$1"

    info "Montando partições da imagem..."

    # Verificar se já está montada
    if mount | grep -q "$SHARE_MNT"; then
        warn "Partições já montadas. Use --umount para desmontar primeiro."
        return 0
    fi

    # Criar pontos de montagem
    mkdir -p "$BOOT_MNT" "$RECALBOX_MNT" "$SHARE_MNT"

    # Configurar loop device com partições
    info "Configurando loop device..."
    local loop_dev
    loop_dev=$(sudo losetup --find --show --partscan "$img")

    if [[ -z "$loop_dev" ]]; then
        error "Falha ao criar loop device"
        return 1
    fi

    ok "Loop device: $loop_dev"

    # Esperar as partições aparecerem
    sleep 1
    sudo partprobe "$loop_dev" 2>/dev/null || true
    sleep 1

    # Detectar partições (p1=BOOT/FAT32, p2=RECALBOX/ext4, p3=SHARE/ext4)
    local part_prefix="${loop_dev}p"
    if [[ ! -b "${part_prefix}1" ]]; then
        # Tentar sem o 'p' (ex: /dev/loop0 -> /dev/loop01)
        part_prefix="${loop_dev}"
    fi

    # Montar BOOT (FAT32) com permissões do usuário
    info "Montando BOOT (FAT32)..."
    sudo mount "${part_prefix}1" "$BOOT_MNT" -o rw,uid=$(id -u),gid=$(id -g),fmask=0000,dmask=0000
    ok "BOOT montado em $BOOT_MNT"

    # Montar RECALBOX (ext4)
    info "Montando RECALBOX (ext4)..."
    sudo mount "${part_prefix}2" "$RECALBOX_MNT" -o rw
    ok "RECALBOX montado em $RECALBOX_MNT"

    # Montar SHARE (ext4)
    info "Montando SHARE (ext4)..."
    sudo mount "${part_prefix}3" "$SHARE_MNT" -o rw
    ok "SHARE montado em $SHARE_MNT"

    # Salvar info do loop device para desmontagem futura
    echo "$loop_dev" > "$FINTENDO_ROOT/.loop_device"

    echo ""
    ok "Todas as partições montadas!"
    echo ""
    echo "  BOOT:     $BOOT_MNT"
    echo "  RECALBOX: $RECALBOX_MNT"
    echo "  SHARE:    $SHARE_MNT (ROMs, BIOS, saves)"
    echo ""
}

# -----------------------------------------------------------
# Função: Desmontar imagem
# -----------------------------------------------------------
umount_image() {
    info "Desmontando partições..."

    sudo umount "$BOOT_MNT" 2>/dev/null && ok "BOOT desmontado" || true
    sudo umount "$RECALBOX_MNT" 2>/dev/null && ok "RECALBOX desmontado" || true
    sudo umount "$SHARE_MNT" 2>/dev/null && ok "SHARE desmontado" || true

    # Remover loop device
    if [[ -f "$FINTENDO_ROOT/.loop_device" ]]; then
        local loop_dev
        loop_dev=$(cat "$FINTENDO_ROOT/.loop_device")
        sudo losetup -d "$loop_dev" 2>/dev/null && ok "Loop device removido: $loop_dev"
        rm -f "$FINTENDO_ROOT/.loop_device"
    fi

    echo ""
}

# -----------------------------------------------------------
# Main
# -----------------------------------------------------------
ACTION="${1:-download}"

case "$ACTION" in
    --help|-h)
        cat <<EOF
Uso: $0 [OPÇÃO]

OPÇÕES:
  (sem args)     Baixar imagem base do Google Drive
  --mount        Baixar e montar as partições
  --mount-only   Apenas montar (imagem já baixada)
  --umount       Desmontar as partições
  --status       Verificar estado atual

SOBRE:
  A imagem base "finoPi 32GB V1.0.6" é o SD card original do projeto Fintendo
  rodando Recalbox no Raspberry Pi 3B. Contém:
  - 9.500+ ROMs em 64 sistemas
  - 38 BIOS
  - Saves de 10 sistemas
  - 130+ configurações de controles
  - Gamelists com metadados e imagens de scrape

  Após montar a imagem, rode 'make migrate' para converter os dados para Batocera.

REQUISITOS:
  - ~32GB de espaço livre (para a imagem)
  - gdown (pip install gdown) ou curl
  - sudo (para montar as partições)

LINK ORIGINAL:
  https://drive.google.com/file/d/$GDRIVE_FILE_ID/view?usp=drive_link
EOF
        exit 0
        ;;

    --status)
        echo ""
        echo "═══ Estado da Imagem Base ═══"
        echo ""
        if [[ -f "$IMAGE_PATH" ]]; then
            local_size=$(du -h "$IMAGE_PATH" | cut -f1)
            ok "Imagem baixada: $IMAGE_NAME ($local_size)"
        else
            warn "Imagem não encontrada: $IMAGE_PATH"
        fi
        echo ""
        if mount | grep -q "$SHARE_MNT"; then
            ok "Partições montadas"
            echo "  BOOT:     $BOOT_MNT"
            echo "  RECALBOX: $RECALBOX_MNT"
            echo "  SHARE:    $SHARE_MNT"
        else
            warn "Partições não montadas"
        fi
        echo ""
        exit 0
        ;;

    --umount|--unmount)
        umount_image
        exit 0
        ;;

    --mount-only)
        if [[ ! -f "$IMAGE_PATH" ]]; then
            error "Imagem não encontrada: $IMAGE_PATH"
            echo "  Rode: $0 (sem argumentos) para baixar"
            exit 1
        fi
        mount_image "$IMAGE_PATH"
        exit 0
        ;;

    --mount)
        # Baixar e montar
        ;;

    download|"")
        # Apenas baixar
        ;;

    *)
        error "Opção desconhecida: $ACTION"
        echo "Use: $0 --help"
        exit 1
        ;;
esac

# -----------------------------------------------------------
# Download
# -----------------------------------------------------------
echo ""
echo "╔═══════════════════════════════════════════════════════╗"
echo "║    FINTENDO -- Download da Imagem Base (finoPi)       ║"
echo "╚═══════════════════════════════════════════════════════╝"
echo ""

mkdir -p "$IMAGE_DIR"

if [[ -f "$IMAGE_PATH" ]]; then
    local_size=$(du -h "$IMAGE_PATH" | cut -f1)
    ok "Imagem já existe: $IMAGE_NAME ($local_size)"
    echo ""
else
    info "Imagem: $IMAGE_NAME"
    info "Fonte: Google Drive (ID: $GDRIVE_FILE_ID)"
    info "Tamanho esperado: ~30GB"
    echo ""

    download_from_gdrive "$GDRIVE_FILE_ID" "$IMAGE_PATH"

    if [[ ! -f "$IMAGE_PATH" ]]; then
        error "Download falhou."
        exit 1
    fi

    local_size=$(du -h "$IMAGE_PATH" | cut -f1)
    ok "Download concluído: $local_size"
    echo ""
fi

# Verificar tipo do arquivo
file_type=$(file "$IMAGE_PATH" | cut -d: -f2)
info "Tipo: $file_type"

# -----------------------------------------------------------
# Montar (se solicitado)
# -----------------------------------------------------------
if [[ "$ACTION" == "--mount" ]]; then
    echo ""
    mount_image "$IMAGE_PATH"
fi

echo ""
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo ""
echo "  Próximos passos:"
echo "    1. Montar a imagem:  $0 --mount-only"
echo "    2. Migrar dados:     make migrate"
echo "    3. Gerar imagem:     make build BOARD=rpi3bplus"
echo ""
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
