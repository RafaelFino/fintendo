# Fintendo 2.0

Distribuição retrogaming multi-board baseada em **Recalbox 10** (RPi, x86) e **Batocera** (Orange Pi, Odroid).

Evolução da finoPi 1.0.6 — 9500+ ROMs em 64 sistemas, com gamelists scrapeadas, tema customizado, shaders, splash screen e 26 músicas originais.

## Boards Suportados

| Board | Sistema | Status |
|-------|---------|--------|
| Raspberry Pi 3B / 3B+ | Recalbox 10 | ✅ |
| Raspberry Pi 4 / 400 | Recalbox 10 | ✅ |
| Raspberry Pi 5 | Recalbox 10 | ✅ |
| PC x86_64 | Recalbox 10 | ✅ |
| Orange Pi 4 Pro | Batocera | 🔧 |
| Orange Pi 5 / 5B | Batocera | 🔧 |
| Odroid C2 / C4 | Batocera | 🔧 |

## Quick Start

### Requisitos

- SD card de 32GB
- Imagem original: `images/recalbox-original/finoPi 32GB V1.0.6 - 20240519 - Recalbox.img`
- Linux com: `fuse2fs`, `sfdisk`, `mke2fs`, `curl`

### 1. Montar a imagem original

```bash
fuse2fs -o fakeroot,offset=2084296192,ro \
  "images/recalbox-original/finoPi 32GB V1.0.6 - 20240519 - Recalbox.img" SHARE/
```

### 2. Gravar no SD

```bash
make deploy-sd BOARD=rpi3bplus DEVICE=/dev/sdd
```

O script automaticamente:
1. Baixa o Recalbox 10 do repositório oficial (primeira vez)
2. Grava no SD
3. Expande a partição SHARE
4. Copia todos os dados (ROMs, configs, músicas, BIOS, saves)
5. Configura SSH

### 3. Jogar

Insira o SD na SBC e ligue.

## Conteúdo

- **9500+ ROMs** em 64 sistemas (Atari, NES, SNES, Mega Drive, PS1, N64, Arcade...)
- **Gamelists** com nomes em português, descrições, capas, ratings
- **Tema recalbox-next** com visualização detalhada
- **Shaders** (SuperEagle / 4xBR) por sistema
- **26 músicas** originais de fundo
- **Splash screen** com vídeo customizado
- **Saves** preservados
- **357 BIOS**
- **Perfis de joystick** (PS3, Xbox, genéricos)

## Estrutura

```
RECALBOX/scripts/deploy-to-sd.sh  — Deploy Recalbox (preferido)
BATOCERA/scripts/deploy-to-sd.sh  — Deploy Batocera (Orange Pi, Odroid)
BATOCERA/scripts/build-multi.sh   — Gerar imagens .img (Batocera)
images/recalbox/                  — Cache de imagens Recalbox (baixadas auto)
images/recalbox-original/         — Imagem finoPi 1.0.6 (fonte)
SHARE/                            — Mount point da imagem original
```

## Autor

Rafael Gottardi (rafael.gottardi@gmail.com)
