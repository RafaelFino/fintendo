# ============================================================================
# Fintendo — Makefile
# Migração Recalbox → Batocera multi-board
#
# Uso:
#   make help          Mostrar comandos disponíveis
#   make migrate       Converter dados (configs, ROMs, gamelists)
#   make download-all  Baixar todas as imagens Batocera
#   make download-rpi  Baixar imagens Raspberry Pi
#   make flash BOARD=rpi5 DEVICE=/dev/sdX
#   make deploy DEVICE=/dev/sdX
# ============================================================================

SHELL := /bin/bash
.DEFAULT_GOAL := help

# Diretórios
PROJECT_ROOT := $(shell pwd)
BATOCERA_DIR := $(PROJECT_ROOT)/BATOCERA
SCRIPTS_DIR  := $(BATOCERA_DIR)/scripts
IMAGES_DIR   := $(PROJECT_ROOT)/images
SHARE_DIR    := $(PROJECT_ROOT)/SHARE
USERDATA_DIR := $(BATOCERA_DIR)/userdata

# URL base do Batocera
BATOCERA_BASE_URL := https://updates.batocera.org

# ============================================================================
# Imagens por board (paths relativos a IMAGES_DIR)
# ============================================================================
# Raspberry Pi
IMG_rpi3        := raspberrypi/batocera-bcm2837-43.1-20260530.img.gz
IMG_rpi3bplus   := $(IMG_rpi3)
IMG_rpi4        := raspberrypi/batocera-bcm2711-43.1-20260530.img.gz
IMG_rpi5        := raspberrypi/batocera-bcm2712-43.1-20260529.img.gz

# Orange Pi
IMG_orangepi3lts  := orangepi/batocera-h6-orangepi-3-lts-40-20240813.img.gz
IMG_orangepi4pro  := orangepi/batocera-rk3399-orangepi4-lts-40-20240801.img.gz
IMG_orangepi4lts  := $(IMG_orangepi4pro)
IMG_orangepi5     := orangepi/batocera-rk3588-orangepi-5-42-20251015.img.gz
IMG_orangepi5b    := orangepi/batocera-rk3588-orangepi-5b-41-20241231.img.gz
IMG_orangepi5plus := orangepi/batocera-rk3588-orangepi-5-plus-41-20241231.img.gz
IMG_orangepi5pro  := orangepi/batocera-rk3588-orangepi-5-pro-41-20241231.img.gz

# Odroid
IMG_odroidc2     := odroid/batocera-s905-odroidc2-39-20240303.img.gz
IMG_odroidc4     := odroid/batocera-s905gen3-odroidc4-39-20240303.img.gz
IMG_odroidn2     := odroid/batocera-s922x-odroidn2-43-20260507.img.gz
IMG_odroidn2plus := odroid/batocera-s922x-odroidn2plus-43.1-20260601.img.gz
IMG_odroidxu4    := odroid/batocera-xu4-odroidxu4-43.1-20260530.img.gz

# Rock / Radxa
IMG_rock5b    := rockchip/batocera-rk3588-rock-5b-42-20251015.img.gz
IMG_rock5a    := rockchip/batocera-rk3588-rock-5a-41-20241231.img.gz
IMG_rock5c    := rockchip/batocera-rk3588-rock-5c-41-20241231.img.gz
IMG_rockpro64 := rockchip/batocera-rk3399-rockpro64-40-20240801.img.gz

# URLs de download
URL_rpi3        := $(BATOCERA_BASE_URL)/bcm2837/stable/last/$(IMG_rpi3)
URL_rpi3bplus   := $(URL_rpi3)
URL_rpi4        := $(BATOCERA_BASE_URL)/bcm2711/stable/last/$(IMG_rpi4)
URL_rpi5        := $(BATOCERA_BASE_URL)/bcm2712/stable/last/$(IMG_rpi5)

URL_orangepi3lts  := $(BATOCERA_BASE_URL)/orangepi-3-lts/stable/last/$(IMG_orangepi3lts)
URL_orangepi4pro  := $(BATOCERA_BASE_URL)/orangepi4-lts/stable/last/$(IMG_orangepi4pro)
URL_orangepi4lts  := $(URL_orangepi4pro)
URL_orangepi5     := $(BATOCERA_BASE_URL)/orangepi-5/stable/last/$(IMG_orangepi5)
URL_orangepi5b    := $(BATOCERA_BASE_URL)/orangepi-5b/stable/last/$(IMG_orangepi5b)
URL_orangepi5plus := $(BATOCERA_BASE_URL)/orangepi-5-plus/stable/last/$(IMG_orangepi5plus)
URL_orangepi5pro  := $(BATOCERA_BASE_URL)/orangepi-5-pro/stable/last/$(IMG_orangepi5pro)

URL_odroidc2     := $(BATOCERA_BASE_URL)/odroidc2/stable/last/$(IMG_odroidc2)
URL_odroidc4     := $(BATOCERA_BASE_URL)/odroidc4/stable/last/$(IMG_odroidc4)
URL_odroidn2     := $(BATOCERA_BASE_URL)/odroidn2/stable/last/$(IMG_odroidn2)
URL_odroidn2plus := $(BATOCERA_BASE_URL)/odroidn2plus/stable/last/$(IMG_odroidn2plus)
URL_odroidxu4    := $(BATOCERA_BASE_URL)/odroidxu4/stable/last/$(IMG_odroidxu4)

URL_rock5b    := $(BATOCERA_BASE_URL)/rock-5b/stable/last/$(IMG_rock5b)
URL_rock5a    := $(BATOCERA_BASE_URL)/rock-5a/stable/last/$(IMG_rock5a)
URL_rock5c    := $(BATOCERA_BASE_URL)/rock-5c/stable/last/$(IMG_rock5c)
URL_rockpro64 := $(BATOCERA_BASE_URL)/rockpro64/stable/last/$(IMG_rockpro64)

# Listas agrupadas
BOARDS_RPI    := rpi3 rpi4 rpi5
BOARDS_OPI    := orangepi3lts orangepi4pro orangepi5 orangepi5b orangepi5plus orangepi5pro
BOARDS_ODROID := odroidc2 odroidc4 odroidn2 odroidn2plus odroidxu4
BOARDS_ROCK   := rock5b rock5a rock5c rockpro64
BOARDS_ALL    := $(BOARDS_RPI) $(BOARDS_OPI) $(BOARDS_ODROID) $(BOARDS_ROCK)

# Imagens únicas (sem duplicados como rpi3bplus=rpi3, orangepi4lts=orangepi4pro)
UNIQUE_IMAGES := $(sort $(foreach b,$(BOARDS_ALL),$(IMG_$(b))))

# ============================================================================
# TARGETS
# ============================================================================

.PHONY: help setup migrate clean download-all download-rpi download-orangepi download-odroid download-rock flash deploy status build mount umount

## ─── Ajuda ───────────────────────────────────────────────────────────────────

help: ## Mostrar esta ajuda
	@echo ""
	@echo "  ╔═══════════════════════════════════════════════════╗"
	@echo "  ║         FINTENDO -- Makefile de Migracao          ║"
	@echo "  ╚═══════════════════════════════════════════════════╝"
	@echo ""
	@echo "  SETUP (começar do zero):"
	@echo "    make setup            Baixar imagem base + montar + migrar (fluxo completo)"
	@echo "    make download-base    Baixar imagem base finoPi do Google Drive"
	@echo "    make mount            Montar partições da imagem base"
	@echo "    make umount           Desmontar partições"
	@echo ""
	@echo "  MIGRAÇÃO:"
	@echo "    make migrate          Converter dados Recalbox → Batocera"
	@echo "    make clean            Limpar dados migrados"
	@echo "    make status           Ver estado atual da migração"
	@echo ""
	@echo "  DOWNLOAD DE IMAGENS:"
	@echo "    make download-all     Baixar TODAS as imagens Batocera (~30GB)"
	@echo "    make download-rpi     Baixar imagens Raspberry Pi"
	@echo "    make download-orangepi  Baixar imagens Orange Pi"
	@echo "    make download-odroid  Baixar imagens Odroid"
	@echo "    make download-rock    Baixar imagens Rock/Radxa"
	@echo "    make download BOARD=orangepi5  Baixar imagem de um board"
	@echo ""
	@echo "  FLASH & DEPLOY:"
	@echo "    make build BOARD=rpi3bplus  Gerar .img.gz completo (sem sudo)"
	@echo "    make flash BOARD=rpi5 DEVICE=/dev/sdX"
	@echo "    make deploy DEVICE=/dev/sdX"
	@echo ""
	@echo "  GUIA RÁPIDO — Gerar imagem para cada SBC:"
	@echo "    make build BOARD=rpi3          # Raspberry Pi 3B / 3B+"
	@echo "    make build BOARD=rpi4          # Raspberry Pi 4B"
	@echo "    make build BOARD=rpi5          # Raspberry Pi 5"
	@echo "    make build BOARD=orangepi3lts  # Orange Pi 3 LTS"
	@echo "    make build BOARD=orangepi4pro  # Orange Pi 4 Pro / 4 LTS"
	@echo "    make build BOARD=orangepi5     # Orange Pi 5"
	@echo "    make build BOARD=orangepi5b    # Orange Pi 5B"
	@echo "    make build BOARD=orangepi5plus # Orange Pi 5 Plus"
	@echo "    make build BOARD=orangepi5pro  # Orange Pi 5 Pro"
	@echo "    make build BOARD=odroidc2      # Odroid C2"
	@echo "    make build BOARD=odroidc4      # Odroid C4"
	@echo "    make build BOARD=odroidn2      # Odroid N2"
	@echo "    make build BOARD=odroidn2plus  # Odroid N2+"
	@echo "    make build BOARD=odroidxu4     # Odroid XU4"
	@echo "    make build BOARD=rock5b        # Rock 5B"
	@echo "    make build BOARD=rock5a        # Rock 5A"
	@echo "    make build BOARD=rock5c        # Rock 5C"
	@echo "    make build BOARD=rockpro64     # RockPro64"
	@echo ""
	@echo "  Resultado em: output/fintendo-BOARD.img"
	@echo "  Gravar com:   sudo dd if=output/fintendo-BOARD.img of=/dev/sdX bs=4M status=progress"
	@echo ""
	@echo "  FLUXO COMPLETO (do zero):"
	@echo "    make setup                     # Baixa base + monta + migra"
	@echo "    make download BOARD=rpi3bplus   # Baixa imagem Batocera"
	@echo "    make build BOARD=rpi3bplus      # Gera .img.gz final"
	@echo ""
	@echo "  BOARDS DISPONÍVEIS:"
	@echo "    RPi:    $(BOARDS_RPI)"
	@echo "    OPi:    $(BOARDS_OPI)"
	@echo "    Odroid: $(BOARDS_ODROID)"
	@echo "    Rock:   $(BOARDS_ROCK)"
	@echo ""

## ─── Setup (do zero) ─────────────────────────────────────────────────────────

setup: download-base mount migrate ## Fluxo completo: baixar base + montar + migrar
	@echo ""
	@echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
	@echo "  Setup completo! Agora gere a imagem para seu board:"
	@echo ""
	@echo "    make download BOARD=rpi3bplus"
	@echo "    make build BOARD=rpi3bplus"
	@echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"

download-base: ## Baixar imagem base finoPi do Google Drive (~30GB)
	@bash $(SCRIPTS_DIR)/download-base.sh

mount: ## Montar partições da imagem base (requer sudo)
	@bash $(SCRIPTS_DIR)/download-base.sh --mount-only

umount: ## Desmontar partições da imagem base
	@bash $(SCRIPTS_DIR)/download-base.sh --umount

## ─── Migração ────────────────────────────────────────────────────────────────

migrate: $(USERDATA_DIR)/system/batocera.conf ## Executar migração completa
	@echo ""
	@echo "Migração concluída. Dados em: $(USERDATA_DIR)/"

$(USERDATA_DIR)/system/batocera.conf: $(SHARE_DIR)/system/recalbox.conf
	@bash $(SCRIPTS_DIR)/migrate.sh --symlink

clean: ## Limpar dados migrados (manter scripts e imagens)
	rm -rf $(USERDATA_DIR)/roms $(USERDATA_DIR)/bios $(USERDATA_DIR)/saves
	rm -rf $(USERDATA_DIR)/music $(USERDATA_DIR)/screenshots
	rm -f $(USERDATA_DIR)/system/batocera.conf
	rm -rf $(USERDATA_DIR)/system/.emulationstation
	@echo "Dados migrados removidos."

status: ## Ver estado atual da migração e imagens
	@echo ""
	@echo "═══ Estado da Migração ═══"
	@echo ""
	@if [ -f "$(USERDATA_DIR)/system/batocera.conf" ]; then \
		echo "  [OK] batocera.conf convertido"; \
	else \
		echo "  [--] batocera.conf NÃO convertido (rode: make migrate)"; \
	fi
	@if [ -d "$(USERDATA_DIR)/roms" ]; then \
		roms=$$(find $(USERDATA_DIR)/roms -type l -o -type f 2>/dev/null | wc -l); \
		echo "  [OK] ROMs migradas ($$roms links/arquivos)"; \
	else \
		echo "  [--] ROMs NÃO migradas"; \
	fi
	@if [ -d "$(USERDATA_DIR)/bios" ]; then \
		echo "  [OK] BIOS migradas"; \
	else \
		echo "  [--] BIOS NÃO migradas"; \
	fi
	@echo ""
	@echo "═══ Imagens Disponíveis ═══"
	@echo ""
	@for img in $(UNIQUE_IMAGES); do \
		if [ -f "$(IMAGES_DIR)/$$img" ]; then \
			size=$$(du -h "$(IMAGES_DIR)/$$img" | cut -f1); \
			echo "  [OK] $$img ($$size)"; \
		else \
			echo "  [--] $$img"; \
		fi; \
	done
	@echo ""

## ─── Download de Imagens ─────────────────────────────────────────────────────

download: ## Baixar imagem de um board específico (BOARD=nome)
ifndef BOARD
	$(error Uso: make download BOARD=rpi5)
endif
	@bash $(IMAGES_DIR)/download.sh $(BOARD)

download-all: ## Baixar todas as imagens (~30GB total)
	@bash $(IMAGES_DIR)/download.sh all

download-rpi: ## Baixar imagens Raspberry Pi (~6GB)
	@bash $(IMAGES_DIR)/download.sh rpi

download-orangepi: ## Baixar imagens Orange Pi (~12GB)
	@bash $(IMAGES_DIR)/download.sh orangepi

download-odroid: ## Baixar imagens Odroid (~8GB)
	@bash $(IMAGES_DIR)/download.sh odroid

download-rock: ## Baixar imagens Rock/Radxa (~6GB)
	@bash $(IMAGES_DIR)/download.sh rockchip

## ─── Flash & Deploy ──────────────────────────────────────────────────────────

flash: ## Gravar imagem no SD card (BOARD=nome DEVICE=/dev/sdX)
ifndef BOARD
	$(error Uso: make flash BOARD=rpi5 DEVICE=/dev/sdX)
endif
ifndef DEVICE
	$(error Uso: make flash BOARD=rpi5 DEVICE=/dev/sdX)
endif
	sudo bash $(SCRIPTS_DIR)/flash-and-deploy.sh --board $(BOARD) --device $(DEVICE)

build: ## Gerar .img.gz completo pronto para gravar (BOARD=nome)
ifndef BOARD
	$(error Uso: make build BOARD=rpi3bplus)
endif
	@bash $(SCRIPTS_DIR)/build-image.sh $(BOARD)

build-multi: ## Gerar imagens para múltiplos boards (otimizado, copia dados 1x)
	@bash $(SCRIPTS_DIR)/build-multi.sh rpi3 rpi3bplus orangepi4pro rpi5

deploy-sd: ## Gravar Fintendo 2.0 direto no SD (BOARD=nome DEVICE=/dev/sdX)
ifndef BOARD
	$(error Uso: make deploy-sd BOARD=rpi3bplus DEVICE=/dev/sdX)
endif
ifndef DEVICE
	$(error Uso: make deploy-sd BOARD=rpi3bplus DEVICE=/dev/sdX)
endif
	@bash $(PROJECT_ROOT)/RECALBOX/scripts/deploy-to-sd.sh $(BOARD) $(DEVICE)

deploy: ## Copiar dados para SD com Batocera (DEVICE=/dev/sdX)
ifndef DEVICE
	$(error Uso: make deploy DEVICE=/dev/sdX)
endif
	sudo bash $(SCRIPTS_DIR)/flash-and-deploy.sh --deploy-only --device $(DEVICE)

flash-deploy: ## Flash + primeiro boot + deploy (BOARD=nome DEVICE=/dev/sdX)
ifndef BOARD
	$(error Uso: make flash-deploy BOARD=rpi5 DEVICE=/dev/sdX)
endif
ifndef DEVICE
	$(error Uso: make flash-deploy BOARD=rpi5 DEVICE=/dev/sdX)
endif
	@echo "═══ Passo 1: Gravando imagem ═══"
	sudo bash $(SCRIPTS_DIR)/flash-and-deploy.sh --board $(BOARD) --device $(DEVICE)
	@echo ""
	@echo "═══════════════════════════════════════════════════════"
	@echo "  AÇÃO NECESSÁRIA:"
	@echo "  1. Insira o SD no board e ligue (~2 min)"
	@echo "  2. Desligue o board"
	@echo "  3. Insira o SD de volta no PC"
	@echo "  4. Execute: make deploy DEVICE=$(DEVICE)"
	@echo "═══════════════════════════════════════════════════════"
