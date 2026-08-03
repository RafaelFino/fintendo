# Fintendo 2.0 — Contexto do Projeto

## O que é

Fintendo 2.0 é uma distribuição retrogaming baseada em **Recalbox** (para boards suportados) e **Batocera** (para boards sem suporte Recalbox, como Orange Pi). É a evolução da "finoPi 1.0.6", uma imagem Recalbox customizada para Raspberry Pi 3B com 9500+ ROMs em 64 sistemas.

## Arquitetura de Deploy

### Recalbox (preferido — preserva todas as customizações)
- **Boards**: rpi3, rpi3bplus, rpi4, rpi5, x86
- **Script**: `RECALBOX/scripts/deploy-to-sd.sh BOARD /dev/sdX`
- **Fluxo**: Grava Recalbox 10 stock → cria p2 SHARE (exFAT) + p3 OVERLAY (ext4) → copia dados em `SHARE/recalbox/`
- **IMPORTANTE**: O Recalbox 10 usa **ExFAT** na SHARE (não ext4!). Dados ficam em `recalbox/` dentro da partição.
- **Layout final no SD**: p1=BOOT(FAT32, 6GB, squashfs+kernel) | p2=SHARE(exFAT, ~22GB) | p3=OVERLAY(ext4, 1GB)
- **URLs oficiais**: `https://upgrade.recalbox.com/latest/download/{board}/recalbox-{board}.img.xz`
  - rpi3 → `rpi3/recalbox-rpi3.img.xz`
  - rpi4 → `rpi4_64/recalbox-rpi4_64.img.xz`
  - rpi5 → `rpi5_64/recalbox-rpi5_64.img.xz`
  - x86 → `x86_64/recalbox-x86_64.img.xz`

### Batocera (para boards sem suporte Recalbox)
- **Boards**: orangepi3lts, orangepi4pro, orangepi5, orangepi5b, odroidc2, odroidc4
- **Script**: `BATOCERA/scripts/deploy-to-sd.sh BOARD /dev/sdX` ou `build-multi.sh`
- **Requer conversão**: recalbox.conf → batocera.conf, tema, paths, cores de emuladores

## Imagem Original (fonte de dados)

- **Arquivo**: `images/recalbox-original/finoPi 32GB V1.0.6 - 20240519 - Recalbox.img`
- **Partições**: p1=BOOT(FAT32, setor 1263), p2=RECALBOX(ext4, setor 132335), p3=SHARE(ext4, setor 4070891)
- **Montar SHARE**: `fuse2fs -o fakeroot,offset=2084296192,ro "images/recalbox-original/finoPi 32GB V1.0.6 - 20240519 - Recalbox.img" SHARE/`
- **Montar RECALBOX (sistema)**: offset=67755520

## Conteúdo da SHARE (o que portamos)

| Item | Quantidade | Transferir? | Notas |
|------|-----------|-------------|-------|
| ROMs | 9500+ em 64 sistemas | ✅ | Incluem downloaded_images/ e gamelist.xml |
| Gamelists | 34 | ✅ | Com nomes, descrições, ratings, imagens |
| Imagens de scrape | 10257 | ✅ | Em `roms/SISTEMA/downloaded_images/` |
| BIOS | 357 | ✅ | Em `bios/` |
| Músicas BGM | 26 faixas | ✅ | Em `music/` (finoPi - *.ogg) |
| Configs | retroarch, mupen64, ppsspp, reicast, shadersets, fba | ✅ | Em `system/configs/` |
| Emuladores clássicos | .hatari, .linapple, scummvm | ✅ | Configs próprias |
| Controles | es_input.cfg (1300 linhas) | ✅ | Perfis de joystick |
| Saves | 25+ | ❌ | Não transferir — usuário cria os seus |
| Cheats | — | ❌ | Não transferir |
| Screenshots | — | ❌ | Não transferir |
| Tema | recalbox-next | ✅ (nativo) | Nativo do Recalbox, com view detalhada |
| Shaders | SuperEagle/4xbr | ✅ (via conf) | Configurados por sistema no recalbox.conf |
| Splash | recalboxintro.mp4 + .srt | ✅ | Na partição SYSTEM (p1 ou p2) |

## Splash Screen

- **Mecanismo no Recalbox 10**: O sistema (squashfs dentro da FAT32) escolhe um vídeo aleatório de `/recalbox/system/resources/splash/` OU usa vídeos custom de `/overlay/bootvideos/` (= SHARE/bootvideos/)
- **Configuração**: `system.splash.select=custom` no `recalbox.conf` → usa apenas os vídeos em `bootvideos/`
- **Nossa solução**: copiamos o vídeo original do finoPi para `SHARE/bootvideos/fintendo-intro.mp4` e setamos `system.splash.select=custom`
- **Arquivo fonte**: `RECALBOX/splash/recalboxintro.mp4` (mesmo vídeo da imagem finoPi original, confirmado via MD5)
- **Legenda**: `RECALBOX/splash/recalboxintro.srt` — "Fintendo 2.0 - 2026/08/01 - assembled by Fino"
- Não precisamos mexer na partição de sistema (squashfs read-only). O overlay da SHARE é suficiente.

## Mapeamento de Sistemas (Recalbox → Batocera)

Só relevante para deploy Batocera:
- `fba` / `fba_libretro` → `fbneo`
- `snesh` → `snes/hacks`
- `nesh` → `nes/hacks`
- `megadriveh` → `megadrive/hacks`
- `tectoy` → `mastersystem/tectoy`

## Problemas Conhecidos / Decisões

1. **SD 32GB**: Imagem total deve caber em ~29.7 GiB (MAX_IMAGE_MB=29800)
2. **Recalbox RPi boot = 6GB**: A imagem Recalbox 10 para RPi tem p1 FAT32 de 6GB (usa ~1.4GB). Isso deixa ~23.7GB para a SHARE.
3. **Falta de espaço**: Se os dados não couberem na SHARE (SD 32GB), excluir nesta ordem de prioridade:
   - Primeiro: `dreamcast` (~2.3GB)
   - Segundo: `psx` (~4.2GB)
   - Nunca excluir sistemas menores automaticamente
4. **Dados que NÃO transferimos**: `saves/`, `cheats/`, `screenshots/` — o usuário cria os seus do zero.
5. **autoresize**: Batocera tem `autoresize=true` no `batocera-boot.conf` que reformata a SHARE no primeiro boot. Deve ser desabilitado.
6. **FBA ROMs**: A imagem original usa romset FBA 0.2.97.42. No Batocera, usar core `fbalpha2012` para compatibilidade. No Recalbox, funciona nativamente.
7. **Tema**: Recalbox usa `recalbox-next` nativamente. Batocera precisa de `batocera-es-next` + `ThemeGamelistView=detailed`.
8. **Paths nas configs**: Recalbox usa `/recalbox/share/`. Batocera usa `/userdata/`. Gamelists usam paths relativos (`./`).
9. **FUSE + sudo**: A SHARE é montada via fuse2fs com uid=1000. O `sudo` não consegue ler dela (FUSE bloqueia). Copiar dados SEM sudo e corrigir ownership depois.

## Compatibilidade Recalbox 10 (fixes aplicados no deploy)

| Problema | Causa | Fix no deploy |
|----------|-------|---------------|
| **NENHUM jogo abre** | Cores antigos (2018) não existem no Recalbox 10 | Remove TODAS as linhas `*.core=` e `*.emulator=` — Recalbox 10 usa defaults |
| PSX "Missing BIOS" | Recalbox 10 espera `scph5501.bin` (minúsculo), temos `SCPH1001.BIN` | Cria cópias: scph5500/5501/5502.bin |
| Shaders quebrados | Paths `/recalbox/share_init/shaders/` não existem | Removido shader hardcoded, `retroarchcustom.cfg` limpo |
| Splash Recalbox genérico | Sistema toca vídeo aleatório dos built-in | `system.splash.select=custom` + vídeo em bootvideos/ |
| Músicas não tocam | ES do Recalbox 10 pode não suportar .ogg corretamente | Convertido .ogg→.mp3 via ffmpeg durante o deploy |
| Joystick não configurado | es_input.cfg antigo (2018) com formato incompatível | Usa es_input.cfg atualizado de `RECALBOX/es_input.cfg` |
| Partition resize loop | Recalbox detecta SHARE nova e faz setup | Normal no primeiro boot, não recorre |

## Kodi

- **Desabilitado** no deploy (`kodi.enabled=0`, `kodi.atstartup=0`)
- Pasta `kodi/` da SHARE NÃO é mais copiada

## SSH

- Chaves públicas: `https://github.com/rafaelfino.keys`
- Deployadas em: `system/ssh/authorized_keys`

## Temas

- **Padrão**: `recalbox-next` (vem no sistema, não precisa copiar)
- **Extras**: baixados via `RECALBOX/scripts/download-themes.sh` para `RECALBOX/themes/`
  - `es-theme-next-pixel` — visual moderno com fotos de consoles (~33MB sem screenshots)
  - `pixel` — minimalista 8-bit (~1.7MB)
- **Instalação**: copiados para `SHARE/system/.emulationstation/themes/` durante o deploy
- **Seleção**: usuário escolhe em UI Settings > Theme > Theme Set
- `RECALBOX/themes/` está no .gitignore (baixar com `download-themes.sh` antes do deploy)

## Estrutura do Repositório

```
fintendo/
├── BATOCERA/
│   ├── scripts/
│   │   ├── build-image.sh      # Gera .img para 1 board (Batocera)
│   │   ├── build-multi.sh      # Gera para múltiplos boards (Batocera)
│   │   ├── deploy-to-sd.sh     # Deploy direto no SD (Batocera)
│   │   ├── convert-config.sh   # recalbox.conf → batocera.conf
│   │   └── convert-gamelists.sh
│   └── userdata/
│       ├── system/batocera.conf
│       └── splash/
├── RECALBOX/
│   └── scripts/
│       └── deploy-to-sd.sh     # Deploy direto no SD (Recalbox) ← PREFERIDO
├── SHARE/                      # Mount point da imagem original (fuse2fs, read-only)
├── images/
│   ├── recalbox-original/      # Imagem finoPi 1.0.6 (~30GB)
│   ├── recalbox/               # Imagens Recalbox 10 (baixadas auto)
│   └── (batocera boards)/      # Imagens Batocera por board
├── output/
│   └── .shared-userdata/       # Cache de dados preparados (Batocera)
├── Makefile
└── .kiro/steering/
```

## Comandos Principais

```bash
# Deploy Recalbox (preferido para rpi3/4/5/x86)
make deploy-sd BOARD=rpi3bplus DEVICE=/dev/sdd

# O script baixa a imagem automaticamente na primeira execução
# Precisa da SHARE montada (fuse2fs)
```
