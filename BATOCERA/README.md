# Fintendo — Migração Recalbox → Batocera

Migração do projeto Fintendo de **Recalbox 18.07 (Raspberry Pi 3B)** para **Batocera Linux** com suporte a múltiplos SBCs.

## Por que migrar?

O Recalbox 18.07 está preso ao Raspberry Pi 3B por dependências de:
- Bootloader proprietário Broadcom (bootcode.bin, start.elf)
- Kernel compilado para BCM2837
- Device Tree e overlays específicos do RPi

O **Batocera** usa U-Boot + kernel mainline, suportando dezenas de boards com a mesma base de userdata.

## Boards do projeto (comprados)

| Board | SoC | RAM | Imagem Batocera | Roda até... |
|-------|-----|-----|-----------------|-------------|
| **Raspberry Pi 3B+** | BCM2837B0 (Cortex-A53) | 1GB | `batocera-bcm2837-43.1-20260530.img.gz` | PSX, N64, GBA |
| **Raspberry Pi 5** | BCM2712 (Cortex-A76) | 1GB | `batocera-bcm2712-43.1-20260529.img.gz` | PSP, Dreamcast, Saturn, GameCube (parcial) |
| **Orange Pi 4 Pro** | RK3399 (A72+A53) | 4GB | `batocera-rk3399-orangepi4-lts-40-20240801.img.gz` | PSP, Dreamcast, N64 (full), Saturn (parcial) |

### Notas por board

- **RPi 3B+**: Upgrade direto do RPi 3B original. Mesma arquitetura, WiFi 5GHz melhor, ethernet gigabit (via USB). Performance quase idêntica ao que você já tinha.
- **RPi 5 (1GB)**: O 1GB de RAM é limitante para Dolphin (GameCube/Wii) mas a CPU A76 é brutal. PSP e Dreamcast rodam perfeitos.
- **Orange Pi 4 Pro**: Usa a imagem do Orange Pi 4 LTS (mesmo SoC RK3399). 4GB de RAM dá folga. Excelente para Dreamcast e N64 com high-res.

### Imagens extras disponíveis (para futuro)

| Board | Imagem | Link |
|-------|--------|------|
| Orange Pi 5 | v42 (2025-10-15) | [Download](https://updates.batocera.org/orangepi-5/stable/last/batocera-rk3588-orangepi-5-42-20251015.img.gz) |
| Orange Pi 5B | v41 (2024-12-31) | [Download](https://updates.batocera.org/orangepi-5b/stable/last/batocera-rk3588-orangepi-5b-41-20241231.img.gz) |
| Orange Pi 3 LTS | v40 (2024-08-13) | [Download](https://updates.batocera.org/orangepi-3-lts/stable/last/batocera-h6-orangepi-3-lts-40-20240813.img.gz) |
| Odroid C4 | v39 (2024-03-03) | [Download](https://updates.batocera.org/odroidc4/stable/last/batocera-s905gen3-odroidc4-39-20240303.img.gz) |
| Odroid C2 | v39 (2024-03-03) | [Download](https://updates.batocera.org/odroidc2/stable/last/batocera-s905-odroidc2-39-20240303.img.gz) |

## Estrutura do projeto

```
fintendo/
├── BOOT/              # Partição boot original RPi3 (não será usada)
├── RECALBOX/          # Rootfs original do Recalbox (não será usada)
├── SHARE/             # Dados do usuário (ROMs, saves, configs) — FONTE
│
└── BATOCERA/          # ← SAÍDA DA MIGRAÇÃO
    ├── scripts/
    │   ├── migrate.sh             # Script principal (orquestrador)
    │   ├── flash-and-deploy.sh    # Grava imagem + copia dados no SD card
    │   ├── convert-config.sh      # Converte recalbox.conf → batocera.conf
    │   ├── migrate-roms.sh        # Migra ROMs + BIOS + saves
    │   └── convert-gamelists.sh   # Converte gamelists + es_input + es_settings
    │
    └── userdata/                  # Dados prontos para o Batocera
        ├── system/
        │   ├── batocera.conf      # Config principal convertida
        │   └── .emulationstation/ # Controles, settings
        ├── roms/                  # ROMs reorganizadas (64 sistemas)
        ├── bios/                  # BIOS (38 arquivos)
        ├── saves/                 # Save states (10 sistemas)
        ├── music/                 # Música de fundo
        └── screenshots/
```

## Como usar

### Pré-requisitos

- SD card de **64GB** (mínimo 32GB, mas 64GB recomendado — as ROMs ocupam 25GB)
- Leitor de SD card no PC
- Um dos boards: RPi 3B+, RPi 5, ou Orange Pi 4 Pro

### Método rápido (script automatizado)

O script `flash-and-deploy.sh` suporta 21 boards. Roda interativo ou com flags:

```bash
# Modo interativo (mostra menu com todos os boards)
cd /home/fino/git/fintendo
sudo bash BATOCERA/scripts/flash-and-deploy.sh

# Ou direto na linha de comando:
sudo bash BATOCERA/scripts/flash-and-deploy.sh --board rpi3bplus --device /dev/sdX
sudo bash BATOCERA/scripts/flash-and-deploy.sh --board rpi4 --device /dev/sdX
sudo bash BATOCERA/scripts/flash-and-deploy.sh --board rpi5 --device /dev/sdX
sudo bash BATOCERA/scripts/flash-and-deploy.sh --board orangepi4pro --device /dev/sdX
sudo bash BATOCERA/scripts/flash-and-deploy.sh --board orangepi5 --device /dev/sdX
sudo bash BATOCERA/scripts/flash-and-deploy.sh --board odroidn2plus --device /dev/sdX
sudo bash BATOCERA/scripts/flash-and-deploy.sh --board rock5b --device /dev/sdX
```

Se a imagem não existir localmente, o script oferece baixar automaticamente do servidor oficial.

Após gravar:
1. Insira o SD no board
2. Ligue e aguarde ~2 minutos (Batocera cria a partição SHARE)
3. Desligue o board
4. Insira o SD no PC novamente

```bash
# Copiar dados (ROMs, BIOS, saves, configs)
sudo bash BATOCERA/scripts/flash-and-deploy.sh --deploy-only --device /dev/sdX
```

Pronto! Insira o SD no board e ligue.

#### Boards suportados pelo script

| ID | Board | SoC | Nível |
|----|-------|-----|-------|
| `rpi3` | Raspberry Pi 3B | BCM2837 | PSX/N64 |
| `rpi3bplus` | Raspberry Pi 3B+ | BCM2837B0 | PSX/N64 |
| `rpi4` | Raspberry Pi 4B | BCM2711 | PSP/Dreamcast |
| `rpi5` | Raspberry Pi 5 | BCM2712 | Saturn/GameCube parcial |
| `orangepi3lts` | Orange Pi 3 LTS | Allwinner H6 | PSX/N64 |
| `orangepi4pro` | Orange Pi 4 Pro/LTS | RK3399 | PSP/Dreamcast |
| `orangepi5` | Orange Pi 5 | RK3588S | GameCube/Wii parcial |
| `orangepi5b` | Orange Pi 5B | RK3588S | GameCube/Wii parcial |
| `orangepi5plus` | Orange Pi 5 Plus | RK3588 | GameCube/Wii |
| `orangepi5pro` | Orange Pi 5 Pro | RK3588S | GameCube/Wii parcial |
| `odroidc2` | Odroid C2 | S905 | PSX/N64 |
| `odroidc4` | Odroid C4 | S905X3 | PSX/N64/Dreamcast leve |
| `odroidn2` | Odroid N2 | S922X | PSP/Dreamcast/Saturn |
| `odroidn2plus` | Odroid N2+ | S922X | PSP/Dreamcast/Saturn |
| `odroidxu4` | Odroid XU4 | Exynos 5422 | PSX/N64/Dreamcast leve |
| `rock5b` | Rock 5B | RK3588 | GameCube/Wii |
| `rock5a` | Rock 5A | RK3588S | GameCube/Wii parcial |
| `rock5c` | Rock 5C | RK3588S | GameCube/Wii parcial |
| `rockpro64` | RockPro64 | RK3399 | PSP/Dreamcast |
| `bananapi` | Banana Pi (RK3588) | RK3588 | GameCube/Wii |
| `x86` | PC x86/x64 | Qualquer | Tudo |

### Método manual (passo a passo)

#### 1. Executar a migração (já feita)

```bash
cd /home/fino/git/fintendo
bash BATOCERA/scripts/migrate.sh --symlink    # Para desenvolvimento
bash BATOCERA/scripts/migrate.sh --copy       # Para preparar deploy
```

### 2. Gravar a imagem Batocera no SD card

```bash
# Exemplo para Orange Pi 5:
wget https://updates.batocera.org/orangepi-5/stable/last/batocera-rk3588-orangepi-5-42-20251015.img.gz
gunzip batocera-rk3588-orangepi-5-42-20251015.img.gz
sudo dd if=batocera-rk3588-orangepi-5-42-20251015.img of=/dev/sdX bs=4M status=progress
sync
```

Ou use o **balenaEtcher** (aceita .img.gz direto, sem precisar descompactar).

### 3. Primeiro boot

Insira o SD no board e ligue. O Batocera vai:
1. Redimensionar a partição SHARE automaticamente
2. Criar a estrutura de diretórios padrão
3. Iniciar o EmulationStation

Desligue após confirmar que bootou.

### 4. Copiar os dados migrados

Monte a partição SHARE do SD card no seu PC:

```bash
# Identificar as partições do SD (geralmente a 3ª é SHARE)
lsblk /dev/sdX

# Montar
sudo mkdir -p /mnt/batocera
sudo mount /dev/sdX3 /mnt/batocera

# Copiar tudo (o -L resolve symlinks)
sudo cp -aL BATOCERA/userdata/* /mnt/batocera/

# Desmontar
sudo umount /mnt/batocera
```

Ou use o script com `--deploy`:

```bash
bash BATOCERA/scripts/migrate.sh --deploy /mnt/batocera
```

### 5. Segundo boot

Agora ao ligar o board, o Batocera vai carregar com:
- Todas as suas ROMs (9500+)
- Metadados dos jogos (nomes, descrições, imagens)
- Configurações de controles
- Saves anteriores
- Música de fundo

## O que foi convertido

| Item | Recalbox | Batocera | Status |
|------|----------|----------|--------|
| Config principal | recalbox.conf | batocera.conf | Convertido automaticamente |
| Cores de emulador | snes9x_next, fceunext, fba | snes9x, fceumm, fbneo | Mapeados |
| Videomodes | CEA 4 HDMI, DMT 4 HDMI | 1280x720, 640x480 | Convertidos |
| Shaders | /recalbox/share_init/shaders/ | /usr/share/batocera/shaders/ | Paths atualizados |
| Diretório FBA | fba/, fba_libretro/ | fbneo/ | Mergeado |
| Hacks NES | nesh/ | nes/hacks/ | Subpasta |
| Hacks Mega Drive | megadriveh/ | megadrive/hacks/ | Subpasta |
| Tectoy (Master System BR) | tectoy/ | mastersystem/tectoy/ | Subpasta |
| Controles | es_input.cfg | es_input.cfg | Formato idêntico |
| Gamelists (scrape) | gamelist.xml por sistema | gamelist.xml por sistema | Paths ajustados |
| WiFi | Senha encriptada | — | Reconfigurar manualmente |

## Configurações pós-deploy

### WiFi
A senha WiFi do Recalbox usava encriptação proprietária (`enc:...`).
No Batocera, configure via:
- Menu do EmulationStation → Network Settings
- Ou edite `/userdata/system/batocera.conf`:
  ```
  wifi.enabled=1
  wifi.ssid=Fogo na Pamonha
  wifi.key=SUA_SENHA_AQUI
  ```

### Overclock
O Batocera gerencia overclock por board automaticamente. Não use as configs do RPi3.
Acesse o menu → System Settings → Overclock.

### Controladores GPIO
Se você usava controles GPIO no RPi3 (`mk_arcade_joystick_rpi`), no Batocera com boards
que tenham GPIO compatível, configure via:
```
controllers.gpio.enabled=1
controllers.gpio.args=map=1,2
```
Mas o pinout varia entre boards. Consulte a wiki do Batocera para seu board específico.

### Temas
O tema `recalbox-next` não existe no Batocera. O equivalente é o tema padrão (`es-theme-carbon`)
que já vem instalado. Temas adicionais podem ser baixados pelo menu do ES.

## Notas técnicas

- Os saves do RetroArch (.srm, .state) são binariamente compatíveis entre Recalbox e Batocera
- ROMs não precisam de nenhuma alteração — mesmo formato, mesmas extensões
- BIOS são idênticas — o RetroArch/libretro usa os mesmos arquivos
- O `es_input.cfg` usa o mesmo formato XML do EmulationStation em ambos os sistemas
- Gamelists com imagens em `downloaded_images/` funcionam direto (Batocera aceita qualquer subpasta referenciada)

## Troubleshooting

### Boot não inicia
- Verifique se gravou a imagem correta para o board
- **RPi 3B+**: usa `batocera-bcm2837` (NÃO bcm2836)
- **RPi 5**: usa `batocera-bcm2712` (NÃO bcm2711 que é do RPi 4)
- **Orange Pi 4 Pro**: usa `batocera-rk3399-orangepi4-lts` (mesmo SoC)
- Alguns boards precisam de eMMC flash em vez de SD card

### ROMs não aparecem
- Verifique se copiou para a partição SHARE (3ª partição), não a BOOT
- O Batocera monta SHARE como `/userdata/` internamente
- Confira que os arquivos estão em `/userdata/roms/<sistema>/` e não em subpastas extras

### Controles não funcionam
- O Batocera detecta a maioria dos controles automaticamente
- Se um controle específico não funciona, reconfigure pelo menu:
  START → Controller Settings → Configure a Controller

### Saves antigos não carregam
- Verifique se o save está em `/userdata/saves/<sistema>/` com o mesmo nome da ROM
- Alguns cores mudaram de nome, o que pode afetar o nome do arquivo de save
