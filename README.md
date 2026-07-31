# Fintendo

Console de retrogaming portável entre SBCs. Um único repositório que baixa a imagem base (finoPi/Recalbox), converte automaticamente para **Batocera Linux**, e gera imagens prontas para gravar em qualquer um dos 20+ boards suportados.

## Conceito

```
┌──────────────────────┐       ┌───────────────┐       ┌──────────────────────┐
│  finoPi v1.06 (img)  │──────▶│   Migração    │──────▶│  fintendo-BOARD.img  │
│  Recalbox / RPi 3B   │       │  automatizada │       │  Batocera / Qualquer │
│  9500+ ROMs          │       │               │       │  SBC suportado       │
└──────────────────────┘       └───────────────┘       └──────────────────────┘
     Google Drive                  make build              SD card pronto
```

O repositório git contém **apenas scripts e configuração** (~50KB). Todos os dados pesados (imagens, ROMs, BIOS) são baixados sob demanda.

## Requisitos

- Linux (testado no Ubuntu 24.04)
- ~90GB de espaço livre (30GB base + 30GB imagem Batocera + 30GB output)
- `gdown` (recomendado) ou `curl` para download do Google Drive
- `fuse2fs` para build sem sudo (vem com `e2fsprogs`)
- `sudo` para montar a imagem base e para flash direto no SD

```bash
# Instalar dependências
sudo apt install e2fsprogs fuse3 gzip wget
pip install gdown  # Para download do Google Drive
```

## Fluxo completo (do zero)

```bash
# 1. Clonar o repositório
git clone https://github.com/user/fintendo.git
cd fintendo

# 2. Setup: baixa imagem base + monta + converte dados
make setup

# 3. Baixar imagem Batocera para o board desejado
make download BOARD=rpi3bplus

# 4. Gerar imagem final pronta para gravar
make build BOARD=rpi3bplus

# 5. Gravar no SD card
gunzip -c output/fintendo-rpi3bplus.img.gz | sudo dd of=/dev/sdX bs=4M status=progress
```

Ou passo a passo:

```bash
make download-base     # Baixa finoPi v1.06 do Google Drive (~30GB)
make mount             # Monta as 3 partições (BOOT, RECALBOX, SHARE)
make migrate           # Converte configs, ROMs, gamelists para formato Batocera
make download BOARD=X  # Baixa imagem Batocera do board escolhido
make build BOARD=X     # Gera output/fintendo-X.img.gz
```

## Gerar imagem para cada SBC

```bash
# ── Raspberry Pi ──
make build BOARD=rpi3          # Raspberry Pi 3B / 3B+
make build BOARD=rpi4          # Raspberry Pi 4B (1-8GB)
make build BOARD=rpi5          # Raspberry Pi 5 (1-8GB)

# ── Orange Pi ──
make build BOARD=orangepi3lts  # Orange Pi 3 LTS (H6, 2GB)
make build BOARD=orangepi4pro  # Orange Pi 4 Pro / 4 LTS (RK3399, 4GB)
make build BOARD=orangepi5     # Orange Pi 5 (RK3588S, 4-32GB)
make build BOARD=orangepi5b    # Orange Pi 5B (RK3588S + eMMC)
make build BOARD=orangepi5plus # Orange Pi 5 Plus (RK3588, dual HDMI)
make build BOARD=orangepi5pro  # Orange Pi 5 Pro (RK3588S, WiFi 6)

# ── Odroid ──
make build BOARD=odroidc2      # Odroid C2 (S905, 2GB)
make build BOARD=odroidc4      # Odroid C4 (S905X3, 4GB)
make build BOARD=odroidn2      # Odroid N2 (S922X, 4GB)
make build BOARD=odroidn2plus  # Odroid N2+ (S922X, 4GB)
make build BOARD=odroidxu4     # Odroid XU4 (Exynos 5422, 2GB)

# ── Rock / Radxa / Pine64 ──
make build BOARD=rock5b        # Rock 5B (RK3588, até 16GB)
make build BOARD=rock5a        # Rock 5A (RK3588S)
make build BOARD=rock5c        # Rock 5C (RK3588S, formato RPi)
make build BOARD=rockpro64     # RockPro64 (RK3399, 4GB)
```

Resultado: `output/fintendo-BOARD.img.gz`

Para gravar:
```bash
# Com dd:
gunzip -c output/fintendo-rpi3bplus.img.gz | sudo dd of=/dev/sdX bs=4M status=progress

# Ou use balenaEtcher (aceita .img.gz direto)
```

## Boards suportados

| ID | Board | SoC | Emula até... |
|----|-------|-----|--------------|
| `rpi3` | Raspberry Pi 3B / 3B+ | BCM2837 (A53) | PSX, N64, GBA |
| `rpi4` | Raspberry Pi 4B | BCM2711 (A72) | PSP, Dreamcast |
| `rpi5` | Raspberry Pi 5 | BCM2712 (A76) | Saturn, GameCube parcial |
| `orangepi3lts` | Orange Pi 3 LTS | H6 (A53 1.8GHz) | PSX, N64 |
| `orangepi4pro` | Orange Pi 4 Pro/LTS | RK3399 (A72+A53) | PSP, Dreamcast |
| `orangepi5` | Orange Pi 5 | RK3588S (8-core) | GameCube, Wii parcial |
| `orangepi5b` | Orange Pi 5B | RK3588S + eMMC | GameCube, Wii parcial |
| `orangepi5plus` | Orange Pi 5 Plus | RK3588 (NVMe) | GameCube, Wii |
| `orangepi5pro` | Orange Pi 5 Pro | RK3588S (WiFi 6) | GameCube, Wii parcial |
| `odroidc2` | Odroid C2 | S905 (A53) | PSX, N64 |
| `odroidc4` | Odroid C4 | S905X3 (A55) | PSX, N64, Dreamcast leve |
| `odroidn2` | Odroid N2 | S922X (A73+A53) | PSP, Dreamcast, Saturn |
| `odroidn2plus` | Odroid N2+ | S922X | PSP, Dreamcast, Saturn |
| `odroidxu4` | Odroid XU4 | Exynos 5422 | PSX, N64 |
| `rock5b` | Rock 5B | RK3588 (NVMe) | GameCube, Wii |
| `rock5a` | Rock 5A | RK3588S | GameCube, Wii parcial |
| `rock5c` | Rock 5C | RK3588S | GameCube, Wii parcial |
| `rockpro64` | RockPro64 | RK3399 | PSP, Dreamcast |

## Conteúdo migrado

A imagem base finoPi v1.06 contém:

| Dados | Quantidade |
|-------|-----------|
| ROMs | 9.500+ arquivos em 64 sistemas |
| BIOS | 38 arquivos |
| Saves | 10 sistemas com save states |
| Controles | 130+ controllers configurados |
| Gamelists | 34 sistemas com metadados/imagens |
| Música | 26 faixas de fundo |

## Todos os comandos

| Comando | Descrição |
|---------|-----------|
| `make help` | Mostrar guia completo |
| `make setup` | Fluxo completo do zero (download + mount + migrate) |
| `make download-base` | Baixar imagem base finoPi do Google Drive |
| `make mount` | Montar partições da imagem base (sudo) |
| `make umount` | Desmontar partições |
| `make migrate` | Converter dados Recalbox → Batocera |
| `make status` | Ver estado da migração e imagens |
| `make clean` | Limpar dados migrados |
| `make build BOARD=X` | Gerar .img.gz completo (sem sudo) |
| `make download BOARD=X` | Baixar imagem Batocera de um board |
| `make download-all` | Baixar todas as imagens Batocera (~30GB) |
| `make flash BOARD=X DEVICE=/dev/sdX` | Gravar imagem direto no SD (sudo) |
| `make deploy DEVICE=/dev/sdX` | Copiar dados para SD já com Batocera (sudo) |

## Estrutura do repositório

```
fintendo/
├── Makefile                        # Ponto de entrada (make help)
├── README.md                       # Este arquivo
├── .gitignore                      # Exclui dados pesados do git
│
├── BATOCERA/
│   ├── README.md                   # Documentação técnica da migração
│   └── scripts/
│       ├── download-base.sh        # Baixa finoPi do Google Drive
│       ├── migrate.sh              # Orquestrador da conversão
│       ├── build-image.sh          # Gera .img.gz final (usa fuse2fs)
│       ├── flash-and-deploy.sh     # Flash + deploy no SD card
│       ├── convert-config.sh       # recalbox.conf → batocera.conf
│       ├── migrate-roms.sh         # ROMs + BIOS + saves
│       └── convert-gamelists.sh    # Gamelists + controles + ES settings
│
└── images/
    └── download.sh                 # Baixa imagens Batocera por board/categoria
```

Dados gerados (não versionados):
```
├── BOOT/                           # Partição boot montada (gerado)
├── RECALBOX/                       # Rootfs Recalbox montado (gerado)
├── SHARE/                          # Dados do usuário montados (gerado)
├── BATOCERA/userdata/              # Dados convertidos (gerado)
├── images/{raspberrypi,orangepi,odroid,rockchip,x86}/  # Imagens baixadas
├── images/recalbox-original/       # Imagem base finoPi (baixada)
└── output/                         # Imagens finais geradas
```

## Como funciona a migração

1. **Download**: `download-base.sh` baixa a imagem original finoPi (~30GB) do Google Drive
2. **Montagem**: As 3 partições (BOOT/RECALBOX/SHARE) são montadas via loop device
3. **Conversão de config**: `recalbox.conf` → `batocera.conf` (cores, shaders, videomodes adaptados)
4. **Migração de ROMs**: Rename de sistemas (`fba`→`fbneo`, merge de hacks em subpastas)
5. **Gamelists**: XMLs com paths ajustados, merge de sistemas renomeados
6. **Build**: Descompacta imagem Batocera do board, expande SHARE, copia dados, comprime

### Conversões automáticas

| Recalbox (antigo) | Batocera (novo) |
|-------------------|-----------------|
| `snes9x_next` | `snes9x` |
| `fceunext` | `fceumm` |
| `fba` / `fba_libretro` | `fbneo` (mergeado) |
| `glupen64` | `mupen64plus-next` |
| `nesh/` | `nes/hacks/` |
| `megadriveh/` | `megadrive/hacks/` |
| `tectoy/` | `mastersystem/tectoy/` |
| `CEA 4 HDMI` | `1280x720` |
| `/recalbox/share_init/shaders/` | `/usr/share/batocera/shaders/` |

## Imagem base

| | |
|---|---|
| **Nome** | finoPi 32GB V1.0.6 |
| **Data** | 2024-05-19 |
| **Sistema** | Recalbox 18.07 |
| **Board original** | Raspberry Pi 3B |
| **Tamanho** | ~30GB |
| **Download** | [Google Drive](https://drive.google.com/file/d/1D04KJziZYZo2hujKi04hkmr_r98wfNrl/view?usp=drive_link) |

## Pós-instalação

Após gravar o SD e ligar o board:

1. **WiFi**: configure manualmente (Menu → Network Settings). A senha encriptada do Recalbox não é portável.
2. **Controles**: devem funcionar automaticamente (130+ já configurados).
3. **Tema**: Batocera usa `carbon` por padrão. Temas extras pelo menu.
4. **Overclock**: gerenciado pelo Batocera por board (Menu → System Settings).

## Licença

Este projeto é distribuído sob a Licença de Código-Fonte para Uso Não Comercial (CNSL v1.0).

Você é livre para:
- Utilizar o software para fins pessoais, educacionais, acadêmicos e de pesquisa.
- Estudar o código-fonte.
- Modificar o software para suas próprias necessidades.
- Compartilhar cópias do projeto, original ou modificado, desde que esta licença seja mantida e os créditos aos autores sejam preservados.

As seguintes ações não são permitidas sem autorização prévia e por escrito do autor:
- Vender ou revender este software.
- Utilizar este software em produtos ou serviços comerciais.
- Oferecer este software como serviço (SaaS), hospedagem ou assinatura.
- Incorporar este software em soluções comerciais.
- Remover ou alterar os créditos, avisos de copyright ou referências aos autores originais.

### Atribuição

Ao redistribuir este projeto, integral ou parcialmente, é obrigatório:
- Manter os créditos dos autores originais.
- Preservar este arquivo de licença (LICENSE).
- Indicar claramente quaisquer modificações realizadas no código.

### Licenciamento Comercial

Caso deseje utilizar este software em atividades comerciais, entre em contato para obter uma licença comercial. (rafael.gottardi@gmail.com)