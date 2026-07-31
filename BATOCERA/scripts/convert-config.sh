#!/bin/bash
#
# convert-config.sh
# Converte recalbox.conf (Recalbox 18.07) para batocera.conf (Batocera 39+)
#
# Uso: ./convert-config.sh [input_recalbox.conf] [output_batocera.conf]
#

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(dirname "$SCRIPT_DIR")"

INPUT="${1:-$PROJECT_ROOT/../SHARE/system/recalbox.conf}"
OUTPUT="${2:-$PROJECT_ROOT/userdata/system/batocera.conf}"

if [[ ! -f "$INPUT" ]]; then
    echo "ERRO: Arquivo de entrada nao encontrado: $INPUT"
    exit 1
fi

echo "==> Convertendo recalbox.conf -> batocera.conf"
echo "    Input:  $INPUT"
echo "    Output: $OUTPUT"

mkdir -p "$(dirname "$OUTPUT")"

# -----------------------------------------------------------
# Mapeamento de chaves Recalbox -> Batocera
# -----------------------------------------------------------
# Batocera usa formato similar ao Recalbox mas com algumas mudancas:
# - Cores renomeados (snes9x_next -> snes9x, fceunext -> fceumm, fba -> fbneo)
# - Paths de shaders diferentes (/userdata/shaders/ em vez de /recalbox/share_init/shaders/)
# - Videomode nao usa tvservice (sem CEA/DMT), usa resolucoes diretas ou "max"
# - system.hostname -> system.hostname (mantido)
# - wifi.ssid/wifi.key -> wifi.ssid/wifi.key (mantido)
# - Novos: global.netplay.lobby mudou de URL

# Funcao para mapear nomes de cores antigos para novos
map_core() {
    local core="$1"
    case "$core" in
        snes9x_next)    echo "snes9x" ;;
        fceunext)       echo "fceumm" ;;
        fba)            echo "fbneo" ;;
        mame0139)       echo "mame0139" ;;  # mantido, mas mame078 tambem e opcao
        glupen64)       echo "mupen64plus-next" ;;
        mgba)           echo "mgba" ;;
        *)              echo "$core" ;;
    esac
}

# Funcao para converter videomode RPi (CEA/DMT) para formato Batocera
map_videomode() {
    local mode="$1"
    case "$mode" in
        "CEA 4 HDMI")   echo "1280x720" ;;
        "CEA 5 HDMI")   echo "1920x1080i" ;;
        "CEA 1 HDMI")   echo "640x480" ;;
        "DMT 4 HDMI")   echo "640x480" ;;
        "DMT 9 HDMI")   echo "800x600" ;;
        "default")      echo "max-1920x1080" ;;
        *)              echo "max-1920x1080" ;;
    esac
}

# Funcao para converter path de shaders
map_shader() {
    local shader="$1"
    case "$shader" in
        */4xbr.glslp)       echo "/usr/share/batocera/shaders/4xbr-v3.8c.glslp" ;;
        */scanlines.glslp)  echo "/usr/share/batocera/shaders/scanlines.glslp" ;;
        */retro.glslp)      echo "/usr/share/batocera/shaders/retro.glslp" ;;
        *)                  echo "" ;;
    esac
}

# -----------------------------------------------------------
# Processar o arquivo
# -----------------------------------------------------------

{
    cat <<'HEADER'
## -----------------------------------------------------------------------
## batocera.conf
## Convertido automaticamente de recalbox.conf (Recalbox 18.07 rpi3)
## Compativel com Batocera 39+ (multi-board)
## -----------------------------------------------------------------------

HEADER

    echo "# ------------ A - System Options ----------- #"
    echo ""

    # Ler e converter linha por linha
    while IFS= read -r line; do
        # Ignorar linhas comentadas com ; (recalbox style) e # (comments)
        if [[ "$line" =~ ^[[:space:]]*\; ]] || [[ "$line" =~ ^[[:space:]]*# ]] || [[ -z "$line" ]]; then
            continue
        fi

        # Extrair chave=valor
        if [[ "$line" =~ ^([^=]+)=(.*)$ ]]; then
            key="${BASH_REMATCH[1]}"
            value="${BASH_REMATCH[2]}"

            # Remover espacos em branco
            key="$(echo "$key" | xargs)"
            value="$(echo "$value" | sed 's/[[:space:]]*$//')"

            # --- Conversoes especificas ---

            # Ignorar configs que nao existem no Batocera
            case "$key" in
                system.fbcp.enabled|system.manager.enabled|system.manager.version)
                    continue ;;
                system.api.enabled|system.security.enabled)
                    continue ;;
                system.splash.length)
                    continue ;;
                controllers.gpio.enabled|controllers.gpio.args)
                    continue ;;
                controllers.db9.*|controllers.gamecon.*)
                    continue ;;
                controllers.steam.enabled)
                    continue ;;
                system.virtual-gamepads.enabled)
                    continue ;;
                *.flatfolder|*.sort)
                    continue ;;
            esac

            # Converter cores
            if [[ "$key" == *.core ]]; then
                value="$(map_core "$value")"
            fi

            # Converter videomodes
            if [[ "$key" == *.videomode ]]; then
                value="$(map_videomode "$value")"
            fi

            # Converter shaders
            if [[ "$key" == *.shaders ]]; then
                new_shader="$(map_shader "$value")"
                if [[ -n "$new_shader" ]]; then
                    value="$new_shader"
                else
                    continue  # Shader desconhecido, ignorar
                fi
            fi

            # Converter emulador neogeo
            if [[ "$key" == "neogeo.core" && "$value" == "fba" ]]; then
                value="fbneo"
            fi

            # Converter netplay systems (renomear fba_libretro)
            if [[ "$key" == "global.netplay.systems" ]]; then
                value="$(echo "$value" | sed 's/fba_libretro/fbneo/g')"
            fi

            # Converter wifi.key (enc: formato nao e compativel, avisar)
            if [[ "$key" == "wifi.key" && "$value" == enc:* ]]; then
                echo "## ATENCAO: A chave wifi estava encriptada no Recalbox."
                echo "## Voce precisara reconfigurar a senha WiFi manualmente no Batocera."
                echo "## wifi.key="
                continue
            fi

            # Converter kodi configs
            if [[ "$key" == "kodi.videomode" && "$value" == "default" ]]; then
                value="max-1920x1080"
            fi

            # Escrever a linha convertida
            echo "${key}=${value}"
        fi

    done < "$INPUT"

    # Adicionar configs extras do Batocera que nao existem no Recalbox
    cat <<'EXTRA'

# ------------ BATOCERA EXTRAS ----------- #
## Estas configs sao especificas do Batocera e foram adicionadas na migracao

## Decoracoes (bezels) - desabilitado por padrao
global.decoration=none

## Auto-save/load de estados
global.autosave=1

## Overclock - deixar para o Batocera gerenciar por board
;system.overclock=none

## Updates - habilitar checagem
updates.enabled=1
updates.type=stable

EXTRA

} > "$OUTPUT"

echo "==> Conversao concluida: $OUTPUT"
echo ""
echo "NOTAS:"
echo "  - Senha WiFi precisa ser reconfigurada manualmente"
echo "  - Videomodes foram convertidos de CEA/DMT para resolucoes diretas"
echo "  - Cores de emuladores atualizados (snes9x_next->snes9x, fba->fbneo, etc)"
echo "  - Shaders mapeados para paths do Batocera"
echo "  - Configs RPi-especificas (GPIO, fbcp) foram removidas"
