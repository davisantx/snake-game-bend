.PHONY: all check proof c build run clean

BEND_LOCAL := $(CURDIR)/../.bend/bin/bend
BEND       := $(if $(wildcard $(BEND_LOCAL)),$(BEND_LOCAL),bend)
BEND_HOME  := $(if $(wildcard $(BEND_LOCAL)),$(CURDIR)/../.bend,$(HOME)/.bend)
BEND_ENV   := BEND_HOME="$(BEND_HOME)" BEND_NO_TELEMETRY=1

TARGET     := snake
SRC        := main.bend
LAWS       := LAWS.bend
PROOF      := PROOF.bend
OUT_C      := snake.c

all: proof build

check:
	@$(BEND_ENV) $(BEND) $(SRC) --check-only

proof:
	@$(BEND_ENV) $(BEND) $(PROOF)

c: $(OUT_C)

$(OUT_C): $(SRC)
	@$(BEND_ENV) $(BEND) $(SRC) -o $(OUT_C)
	@echo "C nativo gerado em $(OUT_C)"

# Requer: sudo apt install clang libx11-dev
build: $(SRC)
	@command -v clang >/dev/null 2>&1 || { echo "Erro: clang nao encontrado. Instale com: sudo apt install clang libx11-dev"; exit 1; }
	@test -f /usr/include/X11/Xlib.h || { echo "Erro: libx11-dev nao encontrado. Instale com: sudo apt install clang libx11-dev"; exit 1; }
	@$(BEND_ENV) $(BEND) $(SRC) -o $(TARGET)
	@echo "Binario nativo gerado em ./$(TARGET)"

run: build
	./$(TARGET)

clean:
	rm -f $(TARGET) $(OUT_C)
