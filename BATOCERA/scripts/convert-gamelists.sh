#!/bin/bash
#
# convert-gamelists.sh
# Converte e migra gamelists do formato Recalbox para Batocera
#
# No Batocera, gamelists ficam em:
#   /userdata/roms/<sistema>/gamelist.xml  (mesmo local que no Recalbox)
#
# O que este script faz:
# 1. Copia gamelists para os sistemas renomeados/mergeados
# 2. Para sistemas hack mergeados (nesh, snesh, megadriveh, tectoy),
#    ajusta os paths internos para apontar para a subpasta correta
# 3. Converte paths de imagens de ./downloaded_images/ para ./images/
#    (Batocera moderno prefere ./images/ mas aceita downloaded_images também)
#
# Uso: ./convert-gamelists.sh [roms_source] [roms_dest]
#

set -eo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(dirname "$SCRIPT_DIR")"

ROMS_SRC="${1:-$PROJECT_ROOT/../SHARE/roms}"
ROMS_DST="${2:-$PROJECT_ROOT/userdata/roms}"

if [[ ! -d "$ROMS_SRC" ]]; then
    echo "ERRO: Diretório de ROMs fonte não encontrado: $ROMS_SRC"
    exit 1
fi

echo "==> Convertendo gamelists: Recalbox -> Batocera"
echo "    Origem:  $ROMS_SRC"
echo "    Destino: $ROMS_DST"
echo ""

# -----------------------------------------------------------
# Mapeamento de sistemas (mesmo do migrate-roms.sh)
# -----------------------------------------------------------
declare -A SYSTEM_MAP=(
    ["fba"]="fbneo"
    ["fba_libretro"]="fbneo"
    ["snesh"]="snes"
    ["nesh"]="nes"
    ["megadriveh"]="megadrive"
    ["tectoy"]="mastersystem"
)

# Sistemas hack que foram para subpastas
declare -A HACK_SUBFOLDER=(
    ["snesh"]="hacks"
    ["nesh"]="hacks"
    ["megadriveh"]="hacks"
    ["tectoy"]="tectoy"
)

# -----------------------------------------------------------
# Função para converter um gamelist.xml
# -----------------------------------------------------------
convert_gamelist() {
    local src_xml="$1"
    local dst_xml="$2"
    local path_prefix="${3:-}"  # Prefixo de subpasta para sistemas hack

    # Se o diretório destino é um symlink (criado pelo migrate-roms.sh --symlink),
    # o gamelist já está lá via symlink. Nesse caso, pular a cópia direta.
    local dst_dir
    dst_dir="$(dirname "$dst_xml")"
    if [[ -L "$dst_dir" ]]; then
        # O diretório é um symlink — o gamelist já está acessível
        # Só precisamos processar se houver prefixo (hack) ou merge
        if [[ -z "$path_prefix" ]]; then
            # Nada a fazer, já existe via symlink
            return 0
        fi
    fi

    mkdir -p "$dst_dir"

    if [[ -n "$path_prefix" ]]; then
        # Para sistemas hack: ajustar paths de ./ para ./<subfolder>/
        # Ex: <path>./rom.zip</path> -> <path>./hacks/rom.zip</path>
        # Ex: <image>./downloaded_images/rom-image.png</image> -> <image>./hacks/downloaded_images/rom-image.png</image>
        sed \
            -e "s|<path>\./|<path>./${path_prefix}/|g" \
            -e "s|<image>\./|<image>./${path_prefix}/|g" \
            -e "s|<thumbnail>\./|<thumbnail>./${path_prefix}/|g" \
            -e "s|<video>\./|<video>./${path_prefix}/|g" \
            -e "s|<marquee>\./|<marquee>./${path_prefix}/|g" \
            "$src_xml" > "$dst_xml"
    else
        # Cópia direta — formato é compatível
        cp "$src_xml" "$dst_xml"
    fi
}

# -----------------------------------------------------------
# Função para mesclar dois gamelists (append games do segundo no primeiro)
# -----------------------------------------------------------
merge_gamelist() {
    local existing_xml="$1"
    local new_xml="$2"

    # Se o destino é um symlink, precisamos resolver para arquivo real
    if [[ -L "$existing_xml" ]]; then
        local real_file
        real_file="$(readlink -f "$existing_xml")"
        existing_xml="$real_file"
    fi

    if [[ ! -f "$existing_xml" ]]; then
        # Não existe ainda, só copiar
        cp "$new_xml" "$existing_xml"
        return
    fi

    # Extrair os <game>...</game> e <folder>...</folder> do novo XML
    # e inserir antes do </gameList> do existente
    local new_games
    new_games=$(sed -n '/<game/,/<\/game>/p' "$new_xml")
    local new_folders
    new_folders=$(sed -n '/<folder/,/<\/folder>/p' "$new_xml")

    # Inserir antes do fechamento </gameList>
    local temp_file="${existing_xml}.tmp"
    {
        # Tudo menos a última linha (</gameList>)
        sed '/<\/gameList>/d' "$existing_xml"
        # Adicionar novos games
        if [[ -n "$new_games" ]]; then
            echo "$new_games"
        fi
        if [[ -n "$new_folders" ]]; then
            echo "$new_folders"
        fi
        # Fechar
        echo "</gameList>"
    } > "$temp_file"

    mv "$temp_file" "$existing_xml"
}

# -----------------------------------------------------------
# Processar cada gamelist
# -----------------------------------------------------------
TOTAL=0
MERGED=0
DIRECT=0

for gamelist in "$ROMS_SRC"/*/gamelist.xml; do
    [[ -f "$gamelist" ]] || continue

    sys_name="$(basename "$(dirname "$gamelist")")"
    TOTAL=$((TOTAL + 1))

    # Determinar destino
    if [[ -n "${SYSTEM_MAP[$sys_name]:-}" ]]; then
        dest_sys="${SYSTEM_MAP[$sys_name]}"
    else
        dest_sys="$sys_name"
    fi

    dest_xml="$ROMS_DST/$dest_sys/gamelist.xml"

    # Verificar se é sistema hack
    if [[ -n "${HACK_SUBFOLDER[$sys_name]:-}" ]]; then
        subfolder="${HACK_SUBFOLDER[$sys_name]}"
        echo "  [MERGE+FIX] $sys_name/gamelist.xml -> $dest_sys/gamelist.xml (prefix: $subfolder/)"

        # Converter com prefixo de path
        local_tmp="/tmp/gamelist_${sys_name}_converted.xml"
        convert_gamelist "$gamelist" "$local_tmp" "$subfolder"

        # Mesclar no gamelist do sistema pai
        merge_gamelist "$dest_xml" "$local_tmp"
        rm -f "$local_tmp"
        MERGED=$((MERGED + 1))

    elif [[ "$dest_sys" != "$sys_name" ]]; then
        # Sistema renomeado (ex: fba_libretro -> fbneo)
        if [[ -f "$dest_xml" ]]; then
            echo "  [MERGE] $sys_name/gamelist.xml -> $dest_sys/gamelist.xml"
            merge_gamelist "$dest_xml" "$gamelist"
            MERGED=$((MERGED + 1))
        else
            echo "  [RENAME] $sys_name/gamelist.xml -> $dest_sys/gamelist.xml"
            convert_gamelist "$gamelist" "$dest_xml"
            DIRECT=$((DIRECT + 1))
        fi
    else
        # Sistema com mesmo nome — cópia direta
        # Se o destino é symlink (via migrate-roms.sh --symlink), o gamelist já está lá
        if [[ -L "$ROMS_DST/$dest_sys" ]]; then
            echo "  [SKIP] $sys_name/gamelist.xml (já acessível via symlink)"
        else
            echo "  [OK] $sys_name/gamelist.xml"
            convert_gamelist "$gamelist" "$dest_xml"
        fi
        DIRECT=$((DIRECT + 1))
    fi
done

echo ""
echo "==> Conversão de gamelists concluída!"
echo "    Total processados: $TOTAL"
echo "    - Copiados direto: $DIRECT"
echo "    - Mergeados: $MERGED"
echo ""

# -----------------------------------------------------------
# Copiar es_input.cfg (controles) — formato idêntico no Batocera
# -----------------------------------------------------------
ES_INPUT_SRC="$PROJECT_ROOT/../SHARE/system/.emulationstation/es_input.cfg"
ES_INPUT_DST="$PROJECT_ROOT/userdata/system/.emulationstation/es_input.cfg"

if [[ -f "$ES_INPUT_SRC" ]]; then
    echo "==> Copiando configuração de controles (es_input.cfg)..."
    mkdir -p "$(dirname "$ES_INPUT_DST")"
    cp "$ES_INPUT_SRC" "$ES_INPUT_DST"
    echo "    OK - $(grep -c 'inputConfig' "$ES_INPUT_SRC") controles configurados"
    echo ""
fi

# -----------------------------------------------------------
# Copiar es_settings.cfg (adaptado)
# -----------------------------------------------------------
ES_SETTINGS_SRC="$PROJECT_ROOT/../SHARE/system/.emulationstation/es_settings.cfg"
ES_SETTINGS_DST="$PROJECT_ROOT/userdata/system/.emulationstation/es_settings.cfg"

if [[ -f "$ES_SETTINGS_SRC" ]]; then
    echo "==> Convertendo configurações do EmulationStation (es_settings.cfg)..."
    mkdir -p "$(dirname "$ES_SETTINGS_DST")"

    # Copiar e ajustar paths RPi-específicos
    sed \
        -e 's|/recalbox/share/|/userdata/|g' \
        -e 's|/recalbox/scripts/|/usr/bin/|g' \
        -e 's|/recalbox/recalbox\.|/userdata/system/batocera.|g' \
        -e 's|value="rpi3"|value="auto"|g' \
        -e 's|archive.recalbox.com|updates.batocera.org|g' \
        "$ES_SETTINGS_SRC" > "$ES_SETTINGS_DST"

    echo "    OK"
    echo ""
fi

echo "==> Tudo pronto!"
echo ""
echo "RESUMO dos dados do EmulationStation migrados:"
echo "  - gamelist.xml: $TOTAL sistemas com metadados de jogos"
echo "  - es_input.cfg: mapeamento de controles"
echo "  - es_settings.cfg: configurações de UI"
echo ""
echo "NOTA: As imagens de scrape (downloaded_images/) estão referenciadas"
echo "      com paths relativos nas gamelists. Certifique-se de copiar"
echo "      as pastas downloaded_images/ junto com as ROMs no deploy."
