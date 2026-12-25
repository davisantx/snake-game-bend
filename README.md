# Snake 2D — Bend 2 Nativo (Linux)

Implementação nativa para Linux do jogo Snake em **Bend 2 (v2.0.41)**, usando o runtime gráfico `Window` (X11), renderização paralela por quadtree (`Image`) e **16 leis matemáticas formais** verificadas em tempo de compilação.

---

## Funcionalidades

- **Tabuleiro 16×14** (224 células de `64×64 px`) abaixo de um **HUD superior de `64 px`**, em janela `1024×960` com suporte a **tela cheia** (`F` / `F11`).
- **Dois modos de parede** (alternáveis com `Tab`), com recordes separados na sessão:
  - **Clássico (`Solid`)**: colidir com as bordas encerra a partida.
  - **Portal (`Portal`)**: a cobra atravessa as bordas para o lado oposto.
- **Fila de comandos (`DirQueue`)** com 2 posições para curvas rápidas no mesmo tick, bloqueando reversões de 180°.
- **Regra clássica da cauda**: entrar na célula atual da cauda é válido quando a cobra não está crescendo no mesmo tick.
- **Progressão e bônus**: a velocidade acelera a cada 4 maçãs; a cada 5 maçãs (+10 pts) surge uma **maçã dourada temporária (+30 pts)** com barra regressiva no HUD.
- **HUD e telas em pixel art** (fonte bitmap 3×5 embutida): placar, recorde, indicador de modo, barras de velocidade, status da partida e overlays de `SNAKE`, `PAUSA`, `OVER!` e `WIN!!`.

---

## Controles

| Tecla | Ação |
| --- | --- |
| `↑` `↓` `←` `→` ou `W` `A` `S` `D` | Mover a cobra |
| `Enter` / `Espaço` | Iniciar (menu), pausar/continuar ou reiniciar (fim de jogo) |
| `P` | Pausar / continuar |
| `R` | Reiniciar partida |
| `Tab` | Alternar modo **Clássico** / **Portal** (no menu, pausa ou fim de jogo) |
| `F` ou `F11` | Alternar tela cheia (*fullscreen* via `XRender`) |
| `Esc` ou fechar janela | Sair |

---

## Arquitetura e Renderização

- **Estado puramente funcional e afim**: toda a simulação (entrada, fila de direção, colisões, spawn determinístico em células livres via LCG e renderização) é pura e sem `@unsafe`. O loop de janela (`Snake.loop`) isola os efeitos de `IO` (`Window.open`, `Window.frame`, `Window.fullscreen`, `Window.close`).
- **Quadtree `Image` paralelo**: o frame é construído sobre uma raiz `1024×1024` (`2¹⁰`). `Draw.tiles` divide a tela em 4 níveis paralelos (`4⁴ = 256` células de `64×64 px`):
  - Linha `0`: HUD (`64 px`).
  - Linhas `1..14`: tabuleiro `16×14`.
  - Linha `15`: fora da janela `1024×960` (retorna `Pix{0}` imediatamente).
  - Células vazias do tabuleiro encerram em um único `Pix` sem subdividir; apenas cobra, maçãs, bordas, HUD e overlay descem até blocos de `8×8 px`.
- **Execução no Linux**: o runtime X11 do Bend 2 mantém a janela com tamanho lógico fixo (a tela cheia faz escala proporcional via `XRender`). Em máquinas sem GPU NVIDIA/CUDA, os forks paralelos rodam automaticamente no pool multi-core da **CPU** (usando todas as threads disponíveis por padrão).

---

## Verificação Formal (`LAWS.bend` e `PROOF.bend`)

O projeto segue a separação recomendada pelo Bend 2: `LAWS.bend` declara os contratos que o jogo não pode quebrar e `PROOF.bend` fornece as provas verificadas pelo compilador (sem axiomas e sem `@unsafe`).

As **16 leis provadas** cobrem:
- **Encerramento seguro** (`esc_quits`, `close_quits`): `Esc` ou `Close` encerram o app em qualquer estado e fila de eventos.
- **Direções e fila** (`opposite_involutive`, `opposite_never_equal`, `queue_blocks_reverse`, `queue_blocks_same`, `queue_blocks_second_reverse`): é matematicamente impossível enfileirar uma reversão de 180° tanto no 1º quanto no 2º comando.
- **Limites no modo Clássico** (`solid_left/right/top/bottom_wall_kills`): sair por qualquer uma das 4 bordas sempre resulta em colisão (`None`).
- **Invariante do modo Portal** (`portal_always_in_bounds`): certificado finito exaustivo verificando todas as **224 células × 4 direções (896 transições)** — nenhuma transição sai de `[0..15] × [0..13]`.
- **Estados e pontuação** (`mode_toggle_involutive`, `pause_resume_identity`, `eat_regular_adds_10`, `eat_bonus_adds_30`): alternar modo duas vezes ou pausar/retomar com `P` preserva o estado exato; maçã normal soma `+10` e bônus soma `+30`.

---

## Estrutura dos Arquivos

- `main.bend` — Lógica completa do jogo, renderizador quadtree e loop de janela nativo.
- `LAWS.bend` — Declaração das 16 leis formais e do verificador finito do modo Portal.
- `PROOF.bend` — Provas formais de todas as leis declaradas em `LAWS.bend`.
- `Makefile` — Automação de checagem, provas, geração de C e build nativo.

---

## Como Compilar e Rodar

### Pré-requisitos (Ubuntu / Debian)
- **Bend 2** (já instalado localmente em `../.bend`, ou globalmente via `curl -fsSL https://bend-lang.com/install.sh | sh`).
- Compilador C e cabeçalhos X11:
  ```bash
  sudo apt install clang libx11-dev
  ```

### Comandos (`Makefile`)
Dentro de `snake-game-bend/`:

```bash
make proof   # verifica todas as 16 provas formais (ALL PROOFS CHECK)
make check   # valida apenas os tipos de main.bend
make build   # compila o executavel nativo ./snake
make run     # compila e executa ./snake
make c       # gera apenas o codigo C intermediario (snake.c)
make clean   # remove ./snake e snake.c
```

Para limitar o número de threads de CPU usadas pelo runtime do Bend 2:

```bash
./snake +RTS --threads 4
```

*(Opcional: com Lean `v4.34.0` instalado no `PATH`, também é possível revalidar as provas no kernel provado em Lean via `bend PROOF.bend --verdict`.)*
# snake-game-bend
