.PHONY: all clean check test server client toolkit test-m0

SAPPHIRE_ROOT ?= $(HOME)/projects/sapphire
SAPPHIRE      ?= $(SAPPHIRE_ROOT)/sapphire
HYDRO         ?= $(SAPPHIRE_ROOT)/hydro
STD_DIR       ?= $(SAPPHIRE_ROOT)/std

UNAME_S := $(shell uname -s)
UNAME_M := $(shell uname -m)
ifeq ($(UNAME_S),Darwin)
  ifeq ($(UNAME_M),arm64)
    HOST_ABI ?= darwin_a64
  else
    HOST_ABI ?= darwin_x64
  endif
  SIGN_FLAGS := --sign-macho
else ifeq ($(UNAME_M),x86_64)
  HOST_ABI ?= sysv_x64
  SIGN_FLAGS :=
else
  HOST_ABI ?= aapcs64
  SIGN_FLAGS :=
endif

CHECK_TARGETS ?= sysv_x64,aapcs64,darwin_a64
BUILD_DIR     := build/$(HOST_ABI)
GEN_DIR       := build/gen

HYDRO_CHECK_FLAGS := -S $(STD_DIR) -I . -I $(GEN_DIR) -I vendor/kahlua
HYDRO_FLAGS       := -t portable $(HYDRO_CHECK_FLAGS)
SAPPHIRE_FLAGS    := -S $(STD_DIR) -I . -I $(GEN_DIR) -I vendor/kahlua

all: server client toolkit

$(BUILD_DIR) $(GEN_DIR):
	@mkdir -p $@

# Pattern rule: compile any .hydro -> build/gen/<path>.hydro.asm
$(GEN_DIR)/%.hydro.asm: %.hydro | $(GEN_DIR)
	@mkdir -p $(dir $@)
	$(HYDRO) check $(HYDRO_CHECK_FLAGS) $<
	$(HYDRO) compile $(HYDRO_FLAGS) $< -o $@

# ---- Executables ----
SERVER_HYDRO  := common/types.hydro engine/sim/xp.hydro server/main.hydro
TOOLKIT_HYDRO := common/types.hydro toolkit/main.hydro
CLIENT_HYDRO  := common/types.hydro render/sw_fb.hydro client/main.hydro

SERVER_GEN  := $(patsubst %.hydro,$(GEN_DIR)/%.hydro.asm,$(SERVER_HYDRO))
TOOLKIT_GEN := $(patsubst %.hydro,$(GEN_DIR)/%.hydro.asm,$(TOOLKIT_HYDRO))
CLIENT_GEN  := $(patsubst %.hydro,$(GEN_DIR)/%.hydro.asm,$(CLIENT_HYDRO))

server: $(BUILD_DIR)/voidscape-server
$(BUILD_DIR)/voidscape-server: server/spine.asm script/host.asm $(SERVER_GEN) | $(BUILD_DIR)
	$(SAPPHIRE) build --target $(HOST_ABI) $(SIGN_FLAGS) $(SAPPHIRE_FLAGS) server/spine.asm -o $@ -m $@.map
	@chmod +x $@

toolkit: $(BUILD_DIR)/voidscape-toolkit
$(BUILD_DIR)/voidscape-toolkit: toolkit/spine.asm $(TOOLKIT_GEN) | $(BUILD_DIR)
	$(SAPPHIRE) build --target $(HOST_ABI) $(SIGN_FLAGS) $(SAPPHIRE_FLAGS) toolkit/spine.asm -o $@ -m $@.map
	@chmod +x $@

client: $(BUILD_DIR)/voidscape-client
$(BUILD_DIR)/voidscape-client: client/spine.asm script/host.asm $(CLIENT_GEN) | $(BUILD_DIR)
	$(SAPPHIRE) build --target $(HOST_ABI) $(SIGN_FLAGS) $(SAPPHIRE_FLAGS) client/spine.asm -o $@ -m $@.map
	@chmod +x $@

# ---- Static Contract, Lint & Format Checks ----
check: $(SERVER_GEN) $(TOOLKIT_GEN) $(CLIENT_GEN)
	$(SAPPHIRE) check --target $(CHECK_TARGETS) --contracts --lint --fmt --pin-safe $(SAPPHIRE_FLAGS) script/host.asm
	$(SAPPHIRE) check --target $(CHECK_TARGETS) --contracts --lint --fmt $(SAPPHIRE_FLAGS) tests/test_common_m0.asm
	$(SAPPHIRE) check --target $(CHECK_TARGETS) --contracts $(SAPPHIRE_FLAGS) tests/test_kahlua_m0.asm
	$(SAPPHIRE) check --target $(CHECK_TARGETS) --contracts $(SAPPHIRE_FLAGS) server/spine.asm
	$(SAPPHIRE) check --target $(CHECK_TARGETS) --contracts $(SAPPHIRE_FLAGS) toolkit/spine.asm
	$(SAPPHIRE) check --target $(CHECK_TARGETS) --contracts $(SAPPHIRE_FLAGS) client/spine.asm

# ---- Milestone M0 Tests ----
$(BUILD_DIR)/test_common_m0: tests/test_common_m0.asm $(GEN_DIR)/common/types.hydro.asm $(GEN_DIR)/engine/sim/xp.hydro.asm | $(BUILD_DIR)
	$(SAPPHIRE) build --target $(HOST_ABI) $(SIGN_FLAGS) $(SAPPHIRE_FLAGS) tests/test_common_m0.asm -o $@
	@chmod +x $@

$(BUILD_DIR)/test_kahlua_m0: tests/test_kahlua_m0.asm script/host.asm $(GEN_DIR)/common/types.hydro.asm $(GEN_DIR)/engine/sim/xp.hydro.asm | $(BUILD_DIR)
	$(SAPPHIRE) build --target $(HOST_ABI) $(SIGN_FLAGS) $(SAPPHIRE_FLAGS) tests/test_kahlua_m0.asm -o $@
	@chmod +x $@

test-m0: all $(BUILD_DIR)/test_common_m0 $(BUILD_DIR)/test_kahlua_m0
	$(BUILD_DIR)/test_common_m0
	$(BUILD_DIR)/test_kahlua_m0
	$(BUILD_DIR)/voidscape-server --smoke
	$(BUILD_DIR)/voidscape-toolkit --version
	$(BUILD_DIR)/voidscape-toolkit validate content/manifest.toml
	$(BUILD_DIR)/voidscape-client --headless-smoke

test: test-m0

clean:
	rm -rf build
