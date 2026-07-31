#!/bin/bash
#
# migrate-roms.sh
# Migra ROMs do formato Recalbox para o formato Batocera
# Cria symlinks (ou copia) reorganizando os diretórios de sistemas
#
# Uso: ./migrate-roms.sh [--copy|--symlink|--move] [roms_source] [roms_dest]
#
# Por padrão usa symlinks para não duplicar os ~9500 arquivos
# Use --copy para criar cópias físicas (necessário para deploy no SD card)
#

set -eo pipefail
# Nota: nao usar 'set -u' pois arrays associativos com chaves inexistentes
# causam "unbound variable" mesmo com ${var:-} em versoes antigas do bash

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(dirname "$SCRIPT_DIR")"

MODE="${1:---symlink}"
ROMS_SRC="${2:-$PROJECT_ROOT/../SHARE/roms}"
ROMS_DST="${3:-$PROJECT_ROOT/userdata/roms}"

# Validar modo
case "$MODE" in
    --copy|--symlink|--move)
        ;;
    *)
        echo "Uso: $0 [--copy|--symlink|--move] [roms_source] [roms_dest]"
        echo ""
        echo "Modos:"
        echo "  --symlink  Cria links simbólicos (padrão, economiza espaço)"
        echo "  --copy     Copia os arquivos (necessário para deploy em SD card)"
        echo "  --move     Move os arquivos (libera espaço na origem)"
        exit 1
        ;;
esac

if [[ ! -d "$ROMS_SRC" ]]; then
    echo "ERRO: Diretório de ROMs não encontrado: $ROMS_SRC"
    exit 1
fi

echo "==> Migrando ROMs: Recalbox -> Batocera"
echo "    Modo:    $MODE"
echo "    Origem:  $ROMS_SRC"
echo "    Destino: $ROMS_DST"
echo ""

# -----------------------------------------------------------
# Mapeamento de nomes de sistemas Recalbox -> Batocera
# -----------------------------------------------------------
# A maioria dos nomes é idêntica. Aqui listamos apenas os que mudaram
# ou que precisam de merge.
#
# Formato: "recalbox_name:batocera_name"
# Se batocera_name for igual, o sistema é copiado direto.

declare -A SYSTEM_MAP=(
    # Sistemas que mudaram de nome
    ["fba"]="fbneo"
    ["fba_libretro"]="fbneo"
    ["moonlight"]="moonlight"
    ["prboom"]="prboom"
    ["cavestory"]="cavestory"
    ["imageviewer"]="imageviewer"

    # Sistemas "hack" que devem ser mergeados no sistema pai
    # Eles serão copiados para o sistema principal como subpasta
    ["snesh"]="snes"
    ["nesh"]="nes"
    ["megadriveh"]="megadrive"
    ["tectoy"]="mastersystem"

    # Sistemas com nome idêntico (listados para referência, mas tratados pelo default)
    # n64, snes, nes, gba, gb, gbc, megadrive, mastersystem, neogeo, psx,
    # dreamcast, saturn, gamegear, atari2600, atari7800, mame, etc.
)

# Sistemas que são "hacks" e devem ir numa subpasta do destino
declare -A HACK_SYSTEMS=(
    ["snesh"]="hacks"
    ["nesh"]="hacks"
    ["megadriveh"]="hacks"
    ["tectoy"]="tectoy"
)

# -----------------------------------------------------------
# Função para transferir arquivos
# -----------------------------------------------------------
transfer() {
    local src="$1"
    local dst="$2"

    case "$MODE" in
        --symlink)
            # Converter para path absoluto para o symlink funcionar
            local abs_src
            abs_src="$(cd "$src" && pwd)"
            ln -sfn "$abs_src" "$dst"
            ;;
        --copy)
            cp -a "$src" "$dst"
            ;;
        --move)
            mv "$src" "$dst"
            ;;
    esac
}

transfer_contents() {
    local src="$1"
    local dst="$2"

    mkdir -p "$dst"

    case "$MODE" in
        --symlink)
            # Para symlinks de conteúdo, linkar cada arquivo individualmente
            local abs_src
            abs_src="$(cd "$src" && pwd)"
            find "$abs_src" -maxdepth 1 -type f | while read -r file; do
                ln -sf "$file" "$dst/$(basename "$file")"
            done
            # Também linkar subdiretórios
            find "$abs_src" -maxdepth 1 -type d ! -path "$abs_src" | while read -r dir; do
                ln -sfn "$dir" "$dst/$(basename "$dir")"
            done
            ;;
        --copy)
            cp -a "$src"/* "$dst/" 2>/dev/null || true
            cp -a "$src"/.[!.]* "$dst/" 2>/dev/null || true
            ;;
        --move)
            mv "$src"/* "$dst/" 2>/dev/null || true
            mv "$src"/.[!.]* "$dst/" 2>/dev/null || true
            ;;
    esac
}

# -----------------------------------------------------------
# Processar cada sistema
# -----------------------------------------------------------
mkdir -p "$ROMS_DST"

TOTAL_SYSTEMS=0
TOTAL_MERGED=0
TOTAL_RENAMED=0
TOTAL_DIRECT=0

for sys_dir in "$ROMS_SRC"/*/; do
    # Nome do sistema (basename do diretório)
    sys_name="$(basename "$sys_dir")"

    # Verificar se o diretório tem conteúdo
    file_count=$(find "$sys_dir" -maxdepth 1 -type f 2>/dev/null | wc -l)
    if [[ $file_count -eq 0 ]]; then
        # Verificar se tem subdiretórios com conteúdo
        subdir_count=$(find "$sys_dir" -maxdepth 1 -type d ! -path "$sys_dir" 2>/dev/null | wc -l)
        if [[ $subdir_count -eq 0 ]]; then
            continue  # Diretório vazio, pular
        fi
    fi

    TOTAL_SYSTEMS=$((TOTAL_SYSTEMS + 1))

    # Determinar o nome de destino
    if [[ -n "${SYSTEM_MAP[$sys_name]:-}" ]]; then
        dest_name="${SYSTEM_MAP[$sys_name]}"
    else
        dest_name="$sys_name"
    fi

    # Verificar se é um sistema hack (precisa de subpasta)
    if [[ -n "${HACK_SYSTEMS[$sys_name]:-}" ]]; then
        subfolder="${HACK_SYSTEMS[$sys_name]}"
        dest_path="$ROMS_DST/$dest_name/$subfolder"
        echo "  [MERGE] $sys_name -> $dest_name/$subfolder/ ($file_count arquivos)"
        transfer_contents "$sys_dir" "$dest_path"
        TOTAL_MERGED=$((TOTAL_MERGED + 1))
    elif [[ "$dest_name" != "$sys_name" ]]; then
        # Sistema renomeado
        dest_path="$ROMS_DST/$dest_name"

        # Se já existe (ex: fba e fba_libretro ambos vão para fbneo)
        if [[ -d "$dest_path" || -L "$dest_path" ]]; then
            echo "  [MERGE] $sys_name -> $dest_name/ (adicionando ao existente)"
            # Precisa adicionar conteúdo, não substituir
            if [[ -L "$dest_path" ]]; then
                # Se era um symlink, converter para diretório real com conteúdo
                local_target="$(readlink -f "$dest_path")"
                rm "$dest_path"
                mkdir -p "$dest_path"
                transfer_contents "$local_target" "$dest_path"
            fi
            transfer_contents "$sys_dir" "$dest_path"
            TOTAL_MERGED=$((TOTAL_MERGED + 1))
        else
            echo "  [RENAME] $sys_name -> $dest_name/ ($file_count arquivos)"
            transfer "$sys_dir" "$dest_path"
            TOTAL_RENAMED=$((TOTAL_RENAMED + 1))
        fi
    else
        # Nome idêntico, transferir direto
        dest_path="$ROMS_DST/$dest_name"
        echo "  [OK] $sys_name/ ($file_count arquivos)"
        transfer "$sys_dir" "$dest_path"
        TOTAL_DIRECT=$((TOTAL_DIRECT + 1))
    fi
done

echo ""
echo "==> Migração de ROMs concluída!"
echo "    Total de sistemas processados: $TOTAL_SYSTEMS"
echo "    - Transferidos direto: $TOTAL_DIRECT"
echo "    - Renomeados: $TOTAL_RENAMED"
echo "    - Mergeados: $TOTAL_MERGED"
echo ""
echo "==> Mapeamentos aplicados:"
echo "    fba, fba_libretro -> fbneo"
echo "    snesh -> snes/hacks/"
echo "    nesh -> nes/hacks/"
echo "    megadriveh -> megadrive/hacks/"
echo "    tectoy -> mastersystem/tectoy/"
echo ""

# -----------------------------------------------------------
# Migrar BIOS
# -----------------------------------------------------------
BIOS_SRC="${ROMS_SRC}/../bios"
BIOS_DST="$PROJECT_ROOT/userdata/bios"

if [[ -d "$BIOS_SRC" ]]; then
    echo "==> Migrando BIOS..."
    mkdir -p "$BIOS_DST"
    transfer_contents "$BIOS_SRC" "$BIOS_DST"
    bios_count=$(find "$BIOS_SRC" -maxdepth 1 -type f | wc -l)
    echo "    $bios_count arquivos de BIOS migrados"
    echo ""
fi

# -----------------------------------------------------------
# Migrar Saves
# -----------------------------------------------------------
SAVES_SRC="${ROMS_SRC}/../saves"
SAVES_DST="$PROJECT_ROOT/userdata/saves"

if [[ -d "$SAVES_SRC" ]]; then
    echo "==> Migrando saves..."
    mkdir -p "$SAVES_DST"

    for save_dir in "$SAVES_SRC"/*/; do
        save_sys="$(basename "$save_dir")"
        save_count=$(find "$save_dir" -maxdepth 1 -type f 2>/dev/null | wc -l)
        [[ $save_count -eq 0 ]] && continue

        # Aplicar mesmo mapeamento de nomes
        if [[ -n "${SYSTEM_MAP[$save_sys]:-}" ]]; then
            save_dest="${SYSTEM_MAP[$save_sys]}"
        else
            save_dest="$save_sys"
        fi

        dest_save_path="$SAVES_DST/$save_dest"
        mkdir -p "$dest_save_path"
        transfer_contents "$save_dir" "$dest_save_path"
        echo "  [OK] saves/$save_sys -> saves/$save_dest ($save_count arquivos)"
    done
    echo ""
fi

echo "==> Tudo pronto!"
echo ""
echo "NOTA: Se usou --symlink, para deploy no SD card use:"
echo "      cp -aL $ROMS_DST /caminho/do/sd/userdata/roms/"
echo "      (o -L resolve os symlinks na cópia)"
