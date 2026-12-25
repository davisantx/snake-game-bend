# Snake 2D (Bend 2) -- Leis formais (especificacao verificavel)
#
# Este arquivo declara as invariantes matematicas que o jogo NUNCA pode violar.
# As provas correspondentes vivem em PROOF.bend e sao verificadas por:
#   bend PROOF.bend --verdict

import Base
import ./main.bend as Game

# LEI 1: Pressionar Esc sempre encerra o aplicativo, em qualquer estado.
law esc_quits:
  for rest: List<Event>
  for g: Game.Snake
  {Game.Snake.events(Key{27, True{}} <> rest, g) == None{} : Maybe<&2, Game.Snake>}

# LEI 2: Fechar a janela sempre encerra o aplicativo, em qualquer estado.
law close_quits:
  for rest: List<Event>
  for g: Game.Snake
  {Game.Snake.events(Close{} <> rest, g) == None{} : Maybe<&2, Game.Snake>}

# LEI 3: Direcao oposta eh involutiva (oposto do oposto = original).
law opposite_involutive:
  for +d: Game.Dir
  {Game.Dir.opposite(Game.Dir.opposite(d)) == d : Game.Dir}

# LEI 4: Nenhuma direcao eh igual a sua oposta.
law opposite_never_equal:
  for +d: Game.Dir
  {Game.Dir.is_eq(d, Game.Dir.opposite(d)) == False{} : Bool}

# LEI 5: Alternar modo de parede duas vezes volta ao modo original.
law mode_toggle_involutive:
  for +m: Game.Mode
  {Game.Mode.toggle(Game.Mode.toggle(m)) == m : Game.Mode}

# LEI 6: A fila de direcao bloqueia reversao imediata de 180 graus.
law queue_blocks_reverse:
  for +cur: Game.Dir
  {Game.Queue.push(cur, Game.Dir.opposite(cur), Game.Q0{}) == Game.Q0{} : Game.DirQueue}

# LEI 7: A fila de direcao bloqueia duplicata da direcao atual.
law queue_blocks_same:
  for +cur: Game.Dir
  {Game.Queue.push(cur, cur, Game.Q0{}) == Game.Q0{} : Game.DirQueue}

# LEI 8: Na fila com 1 comando pendente, o 2o comando nunca pode reverter 180 graus.
law queue_blocks_second_reverse:
  for +cur: Game.Dir
  for +d1: Game.Dir
  {Game.Queue.push(cur, Game.Dir.opposite(d1), Game.Q1{d1}) == Game.Q1{d1} : Game.DirQueue}

# LEI 9: No modo Classico (Solid), sair pela borda esquerda (x=0) causa colisao.
law solid_left_wall_kills:
  for +y: U32
  {Game.Step.next(Game.Solid{}, Game.Cell{0, y}, Game.Left{}) == None{} : Maybe<&2, Game.Cell>}

# LEI 10: No modo Classico (Solid), sair pela borda direita (x=15) causa colisao.
law solid_right_wall_kills:
  for +y: U32
  {Game.Step.next(Game.Solid{}, Game.Cell{15, y}, Game.Right{}) == None{} : Maybe<&2, Game.Cell>}

# LEI 11: No modo Classico (Solid), sair pela borda superior (y=0) causa colisao.
law solid_top_wall_kills:
  for +x: U32
  {Game.Step.next(Game.Solid{}, Game.Cell{x, 0}, Game.Up{}) == None{} : Maybe<&2, Game.Cell>}

# LEI 12: No modo Classico (Solid), sair pela borda inferior (y=13) causa colisao.
law solid_bottom_wall_kills:
  for +x: U32
  {Game.Step.next(Game.Solid{}, Game.Cell{x, 13}, Game.Down{}) == None{} : Maybe<&2, Game.Cell>}

# Verificador finito exaustivo sobre todas as 16x14 celulas x 4 direcoes no modo Portal.
def Portal.check_cell(+x: U32, +y: U32) -> Bool:
  +c = {Game.Cell{x, y} : Game.Cell}
  Game.Cell.in_bounds(Game.Step.portal(c, Game.Up{}))
    && Game.Cell.in_bounds(Game.Step.portal(c, Game.Down{}))
    && Game.Cell.in_bounds(Game.Step.portal(c, Game.Left{}))
    && Game.Cell.in_bounds(Game.Step.portal(c, Game.Right{}))

def Portal.check_row(+rem_x: Nat, +y: U32) -> Bool:
  match rem_x:
    case 0n:
      True{}
    case 1n+px:
      Portal.check_cell(U32.from_nat(px), y) && Portal.check_row(px, y)

def Portal.check_all(+rem_y: Nat) -> Bool:
  match rem_y:
    case 0n:
      True{}
    case 1n+py:
      Portal.check_row(16n, U32.from_nat(py)) && Portal.check_all(py)

# LEI 13: No modo Portal, TODO passo a partir de qualquer uma das 224 celulas
# validas em qualquer uma das 4 direcoes (896 transicoes) permanece dentro de [0..15]x[0..13].
law portal_always_in_bounds:
  {Portal.check_all(14n) == True{} : Bool}

# LEI 14: Pausar (P) durante Playing entra em Paused, e P novamente volta a Playing
# preservando exatamente todo o estado do jogo.
law pause_resume_identity:
  for mo: Game.Mode
  for body: List<&2, Game.Cell>
  for dir: Game.Dir
  for q: Game.DirQueue
  for food: Game.Cell
  for bonus: Game.Bonus
  for sc: U32
  for bs: U32
  for bp: U32
  for ap: U32
  for ta: U32
  for fr: U32
  for sd: U32
  g0 = {Game.Snake{Game.Playing{}, mo, body, dir, q, food, bonus, sc, bs, bp, ap, ta, fr, sd} : Game.Snake}
  {Game.Snake.on_key_down(112, Game.Snake.on_key_down(112, g0)) == g0 : Game.Snake}

# LEI 15: Pontuacao exata ao comer maca normal (+10) e maca dourada bonus (+30).
law eat_regular_adds_10:
  for +s: U32
  {Game.Snake.eat_score(s, False{}) == (s + 10 : U32) : U32}

law eat_bonus_adds_30:
  for +s: U32
  {Game.Snake.eat_score(s, True{}) == (s + 30 : U32) : U32}
