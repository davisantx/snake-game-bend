# Snake 2D em Bend 2 (nativo Linux via Window + Image quadtree)
#
# Tabuleiro 16 x 14 celulas (cada celula 64x64 px) abaixo de um HUD de 64 px,
# formando uma janela 1024 x 960 alinhada a potencias de 2 (raiz quadtree 1024).
#
# Controles:
#   Setas / WASD : mover
#   Enter / Space: iniciar, pausar ou reiniciar
#   P            : pausar / continuar
#   R            : reiniciar
#   Tab          : alternar modo Classico (paredes solidas) / Portal (wrap)
#   F / F11      : alternar tela cheia (fullscreen)
#   Esc / Close  : sair
#
# Build nativo Linux (requer clang 14+ e libx11-dev):
#   bend main.bend -o snake && ./snake

import Base

# ----------------------------------------------------------------------------
# Tipos basicos
# ----------------------------------------------------------------------------

type Cell is Data:
  Cell{x: U32, y: U32}

type Dir is Data:
  Up{}
  Down{}
  Left{}
  Right{}

type Mode is Data:
  Solid{}
  Portal{}

type Phase is Data:
  Title{}
  Playing{}
  Paused{}
  Over{}
  Win{}

type DirQueue is Data:
  Q0{}
  Q1{d1: Dir}
  Q2{d1: Dir, d2: Dir}

type Bonus is Data:
  NoBonus{}
  HasBonus{pos: Cell, timer: U32}

type Snake is Data:
  Snake{
    phase: Phase,
    mode: Mode,
    body: List<&2, Cell>,
    dir: Dir,
    queue: DirQueue,
    food: Cell,
    bonus: Bonus,
    score: U32,
    best_solid: U32,
    best_portal: U32,
    apples: U32,
    tick_acc: U32,
    frame: U32,
    seed: U32
  }

# ----------------------------------------------------------------------------
# Utilitarios puros
# ----------------------------------------------------------------------------

def pick_u32(c: Bool, a: U32, b: U32) -> U32:
  match c:
    case True{}:
      a
    case False{}:
      b

def pick_bool(c: Bool, a: Bool, b: Bool) -> Bool:
  match c:
    case True{}:
      a
    case False{}:
      b

def pick_mdir(c: Bool, a: Maybe<&2, Dir>, b: Maybe<&2, Dir>) -> Maybe<&2, Dir>:
  match c:
    case True{}:
      a
    case False{}:
      b

def pick_mu32(c: Bool, a: Maybe<&2, U32>, b: Maybe<&2, U32>) -> Maybe<&2, U32>:
  match c:
    case True{}:
      a
    case False{}:
      b

def pick_mcell(
  c: Bool, a: Maybe<&2, Cell>, b: Maybe<&2, Cell>
) -> Maybe<&2, Cell>:
  match c:
    case True{}:
      a
    case False{}:
      b

def Cell.is_eq(+a: Cell, +b: Cell) -> Bool:
  Cell{ax, ay} = a
  Cell{bx, by} = b
  U32.is_eq(ax, bx) && U32.is_eq(ay, by)

def Cell.in_bounds(+c: Cell) -> Bool:
  Cell{x, y} = c
  ((x < 16) && (y < 14) : U32)

def Dir.is_eq(a: Dir, b: Dir) -> Bool:
  match a b:
    case Up{} Up{}:
      True{}
    case Down{} Down{}:
      True{}
    case Left{} Left{}:
      True{}
    case Right{} Right{}:
      True{}
    case _ _:
      False{}

def Dir.opposite(d: Dir) -> Dir:
  match d:
    case Up{}:
      Down{}
    case Down{}:
      Up{}
    case Left{}:
      Right{}
    case Right{}:
      Left{}

def Mode.toggle(m: Mode) -> Mode:
  match m:
    case Solid{}:
      Portal{}
    case Portal{}:
      Solid{}

def Queue.push_if(bad: Bool, next: Dir, q: DirQueue) -> DirQueue:
  match bad q:
    case True{} q:
      q
    case False{} Q0{}:
      Q1{next}
    case False{} Q1{d1}:
      Q2{d1, next}
    case False{} Q2{d1, d2}:
      Q2{d1, d2}

def Queue.push(+cur: Dir, +next: Dir, +q: DirQueue) -> DirQueue:
  match q:
    case Q0{}:
      +bad = Dir.is_eq(next, cur) || Dir.is_eq(next, Dir.opposite(cur))
      Queue.push_if(bad, next, Q0{})
    case Q1{+d1}:
      +bad = Dir.is_eq(next, d1) || Dir.is_eq(next, Dir.opposite(d1))
      Queue.push_if(bad, next, Q1{d1})
    case Q2{d1, d2}:
      Q2{d1, d2}

def Queue.pop(cur: Dir, q: DirQueue) -> Dir & DirQueue:
  match q:
    case Q0{}:
      (cur, Q0{})
    case Q1{d1}:
      (d1, Q0{})
    case Q2{d1, d2}:
      (d1, Q1{d2})

# ----------------------------------------------------------------------------
# Movimento e limites do tabuleiro (16 x 14)
# ----------------------------------------------------------------------------

def Step.solid_left(+x: U32, y: U32, at_edge: Bool) -> Maybe<&2, Cell>:
  match at_edge:
    case True{}:
      None{}
    case False{}:
      Some{Cell{(x - 1 : U32), y}}

def Step.solid_right(+x: U32, y: U32, at_edge: Bool) -> Maybe<&2, Cell>:
  match at_edge:
    case True{}:
      None{}
    case False{}:
      Some{Cell{(x + 1 : U32), y}}

def Step.solid_up(x: U32, +y: U32, at_edge: Bool) -> Maybe<&2, Cell>:
  match at_edge:
    case True{}:
      None{}
    case False{}:
      Some{Cell{x, (y - 1 : U32)}}

def Step.solid_down(x: U32, +y: U32, at_edge: Bool) -> Maybe<&2, Cell>:
  match at_edge:
    case True{}:
      None{}
    case False{}:
      Some{Cell{x, (y + 1 : U32)}}

def Step.solid(+c: Cell, d: Dir) -> Maybe<&2, Cell>:
  match c d:
    case Cell{+x, +y} Left{}:
      Step.solid_left(x, y, U32.is_eq(x, 0))
    case Cell{+x, +y} Right{}:
      Step.solid_right(x, y, (x >= 15 : U32))
    case Cell{+x, +y} Up{}:
      Step.solid_up(x, y, U32.is_eq(y, 0))
    case Cell{+x, +y} Down{}:
      Step.solid_down(x, y, (y >= 13 : U32))

def Step.portal(+c: Cell, d: Dir) -> Cell:
  match c d:
    case Cell{+x, +y} Left{}:
      Cell{pick_u32(U32.is_eq(x, 0), 15, (x - 1 : U32)), y}
    case Cell{+x, +y} Right{}:
      Cell{pick_u32((x >= 15 : U32), 0, (x + 1 : U32)), y}
    case Cell{+x, +y} Up{}:
      Cell{x, pick_u32(U32.is_eq(y, 0), 13, (y - 1 : U32))}
    case Cell{+x, +y} Down{}:
      Cell{x, pick_u32((y >= 13 : U32), 0, (y + 1 : U32))}

def Step.next(m: Mode, +c: Cell, d: Dir) -> Maybe<&2, Cell>:
  match m:
    case Solid{}:
      Step.solid(c, d)
    case Portal{}:
      Some{Step.portal(c, d)}

# ----------------------------------------------------------------------------
# Operacoes sobre o corpo da cobra
# ----------------------------------------------------------------------------

def Body.contains(xs: List<&2, Cell>, +target: Cell) -> Bool:
  match xs:
    case Nil{}:
      False{}
    case h <> t:
      pick_bool(Cell.is_eq(h, target), True{}, Body.contains(t, target))

def Body.contains_except_tail(xs: List<&2, Cell>, +target: Cell) -> Bool:
  match xs:
    case Nil{}:
      False{}
    case h <> Nil{}:
      False{}
    case h <> (h2 <> t2):
      pick_bool(Cell.is_eq(h, target), True{},
        Body.contains_except_tail(h2 <> t2, target))

def Body.drop_last(xs: List<&2, Cell>) -> List<&2, Cell>:
  match xs:
    case Nil{}:
      Nil{}
    case h <> Nil{}:
      Nil{}
    case h <> (h2 <> t2):
      h <> Body.drop_last(h2 <> t2)

def Body.index_of(xs: List<&2, Cell>, +target: Cell, +idx: U32) -> Maybe<&2, U32>:
  match xs:
    case Nil{}:
      None{}
    case h <> t:
      pick_mu32(Cell.is_eq(h, target), Some{idx},
        Body.index_of(t, target, (idx + 1 : U32)))

def Body.len(xs: List<&2, Cell>, acc: U32) -> U32:
  match xs:
    case Nil{}:
      acc
    case _ <> t:
      Body.len(t, (acc + 1 : U32))

# ----------------------------------------------------------------------------
# PRNG e spawn deterministico de comida em celulas livres
# ----------------------------------------------------------------------------

def Rng.next(+seed: U32) -> U32:
  ((seed * 1664525) + 1013904223 : U32)

def Cell.is_free(
  +c: Cell, +body: List<&2, Cell>, +avoid1: Cell, use_avoid1: Bool,
  +avoid2: Cell, use_avoid2: Bool
) -> Bool:
  +in_body = Body.contains(body, c)
  +hit1 = use_avoid1 && Cell.is_eq(c, avoid1)
  +hit2 = use_avoid2 && Cell.is_eq(c, avoid2)
  Bool.not(in_body || hit1 || hit2)

def Free.push(ok: Bool, c: Cell, acc: List<&2, Cell>) -> List<&2, Cell>:
  match ok:
    case True{}:
      c <> acc
    case False{}:
      acc

def Free.collect_row(
  +rem_x: Nat, +y: U32, +body: List<&2, Cell>, +avoid1: Cell, +use1: Bool,
  +avoid2: Cell, +use2: Bool, acc: List<&2, Cell>
) -> List<&2, Cell>:
  match rem_x:
    case 0n:
      acc
    case 1n+px:
      +x = U32.from_nat(px)
      +c = {Cell{x, y} : Cell}
      +ok = Cell.is_free(c, body, avoid1, use1, avoid2, use2)
      Free.collect_row(px, y, body, avoid1, use1, avoid2, use2,
        Free.push(ok, c, acc))

def Free.collect_all(
  +rem_y: Nat, +body: List<&2, Cell>, +avoid1: Cell, +use1: Bool,
  +avoid2: Cell, +use2: Bool, acc: List<&2, Cell>
) -> List<&2, Cell>:
  match rem_y:
    case 0n:
      acc
    case 1n+py:
      +y = U32.from_nat(py)
      acc2 = Free.collect_row(16n, y, body, avoid1, use1, avoid2, use2, acc)
      Free.collect_all(py, body, avoid1, use1, avoid2, use2, acc2)

def Free.nth(xs: List<&2, Cell>, +idx: U32) -> Maybe<&2, Cell>:
  match xs:
    case Nil{}:
      None{}
    case h <> t:
      pick_mcell(U32.is_eq(idx, 0), Some{h}, Free.nth(t, (idx - 1 : U32)))

def Free.spawn_from(
  +free: List<&2, Cell>, +seed: U32, empty: Bool
) -> Maybe<&2, Cell> & U32:
  match empty:
    case True{}:
      (None{}, seed)
    case False{}:
      +n = Body.len(free, 0)
      +s2 = Rng.next(seed)
      +idx = ((s2 >> 8n) % n : U32)
      (Free.nth(free, idx), s2)

def Free.spawn(
  +body: List<&2, Cell>, +avoid1: Cell, +use1: Bool, +avoid2: Cell, +use2: Bool,
  +seed: U32
) -> Maybe<&2, Cell> & U32:
  +free = Free.collect_all(14n, body, avoid1, use1, avoid2, use2, Nil{})
  Free.spawn_from(free, seed, List.is_empty(&2, Cell, free))

# ----------------------------------------------------------------------------
# Estado inicial, reinicio e pontuacao
# ----------------------------------------------------------------------------

def Snake.speed_frames(+apples: U32) -> U32:
  +drop = (apples / 4 : U32)
  pick_u32((drop >= 5 : U32), 4, (9 - drop : U32))

def Snake.eat_score(score: U32, is_bonus: Bool) -> U32:
  match is_bonus:
    case False{}:
      (score + 10 : U32)
    case True{}:
      (score + 30 : U32)

def Snake.best_for(m: Mode, bs: U32, bp: U32) -> U32:
  match m:
    case Solid{}:
      bs
    case Portal{}:
      bp

def Snake.update_best(
  m: Mode, +score: U32, +bs: U32, +bp: U32
) -> U32 & U32:
  match m:
    case Solid{}:
      (pick_u32((score > bs : U32), score, bs), bp)
    case Portal{}:
      (bs, pick_u32((score > bp : U32), score, bp))

def Snake.start_body() -> List<&2, Cell>:
  [Cell{8, 7}, Cell{7, 7}, Cell{6, 7}]

def Snake.reset_with(
  res: Maybe<&2, Cell> & U32, phase: Phase, mode: Mode, body: List<&2, Cell>,
  bs: U32, bp: U32
) -> Snake:
  (mfood, s2) = res
  food = Maybe.default(&2, Cell, mfood, Cell{12, 7})
  Snake{phase, mode, body, Right{}, Q0{}, food, NoBonus{}, 0, bs, bp, 0, 0, 0, s2}

def Snake.reset(phase: Phase, mode: Mode, bs: U32, bp: U32, +seed: U32) -> Snake:
  +body = Snake.start_body()
  Snake.reset_with(
    Free.spawn(body, Cell{0, 0}, False{}, Cell{0, 0}, False{}, seed),
    phase, mode, body, bs, bp)

def Snake.init(+seed: U32) -> Snake:
  Snake.reset(Title{}, Solid{}, 0, 0, seed)

# ----------------------------------------------------------------------------
# Entrada de eventos (teclado + janela)
# ----------------------------------------------------------------------------

def Snake.key_dir(+code: U32) -> Maybe<&2, Dir>:
  pick_mdir(U32.is_eq(code, 63232) || U32.is_eq(code, 119), Some{Up{}},
  pick_mdir(U32.is_eq(code, 63233) || U32.is_eq(code, 115), Some{Down{}},
  pick_mdir(U32.is_eq(code, 63234) || U32.is_eq(code, 97),  Some{Left{}},
  pick_mdir(U32.is_eq(code, 63235) || U32.is_eq(code, 100), Some{Right{}},
  None{}))))

def Snake.apply_dir(mdir: Maybe<&2, Dir>, g: Snake) -> Snake:
  match mdir:
    case None{}:
      g
    case Some{nd}:
      Snake{ph, mo, body, +dir, +q, food, bonus, sc, bs, bp, ap, ta, fr, sd} = g
      Snake{ph, mo, body, dir, Queue.push(dir, nd, q), food, bonus, sc, bs, bp,
        ap, ta, fr, sd}

def Snake.on_key_title_if(is_tab: Bool, is_start: Bool, g: Snake) -> Snake:
  match is_tab is_start g:
    case True{} _ Snake{_, mo, body, dir, q, food, bonus, sc, bs, bp, ap, ta, fr, sd}:
      Snake{Title{}, Mode.toggle(mo), body, dir, q, food, bonus, sc, bs, bp,
        ap, ta, fr, sd}
    case False{} True{} Snake{_, mo, _, _, _, _, _, _, bs, bp, _, _, _, +sd}:
      Snake.reset(Playing{}, mo, bs, bp, Rng.next(sd))
    case False{} False{} g:
      g

def Snake.on_key_title(+code: U32, g: Snake) -> Snake:
  Snake.on_key_title_if(U32.is_eq(code, 9),
    U32.is_eq(code, 13) || U32.is_eq(code, 32), g)

def Snake.on_key_playing_if(
  is_pause: Bool, is_restart: Bool, +code: U32, g: Snake
) -> Snake:
  match is_pause is_restart g:
    case True{} _ Snake{_, mo, body, dir, q, food, bonus, sc, bs, bp, ap, ta, fr, sd}:
      Snake{Paused{}, mo, body, dir, q, food, bonus, sc, bs, bp, ap, ta, fr, sd}
    case False{} True{} Snake{_, mo, _, _, _, _, _, _, bs, bp, _, _, _, +sd}:
      Snake.reset(Playing{}, mo, bs, bp, Rng.next(sd))
    case False{} False{} g:
      Snake.apply_dir(Snake.key_dir(code), g)

def Snake.on_key_playing(+code: U32, g: Snake) -> Snake:
  Snake.on_key_playing_if(U32.is_eq(code, 112) || U32.is_eq(code, 32),
    U32.is_eq(code, 114), code, g)

def Snake.on_key_paused_if(
  is_resume: Bool, is_restart: Bool, is_tab: Bool, g: Snake
) -> Snake:
  match is_resume is_restart is_tab g:
    case True{} _ _ Snake{_, mo, body, dir, q, food, bonus, sc, bs, bp, ap, ta, fr, sd}:
      Snake{Playing{}, mo, body, dir, q, food, bonus, sc, bs, bp, ap, ta, fr, sd}
    case False{} True{} _ Snake{_, mo, _, _, _, _, _, _, bs, bp, _, _, _, +sd}:
      Snake.reset(Playing{}, mo, bs, bp, Rng.next(sd))
    case False{} False{} True{} Snake{_, mo, _, _, _, _, _, _, bs, bp, _, _, _, +sd}:
      Snake.reset(Title{}, Mode.toggle(mo), bs, bp, Rng.next(sd))
    case False{} False{} False{} g:
      g

def Snake.on_key_paused(+code: U32, g: Snake) -> Snake:
  Snake.on_key_paused_if(U32.is_eq(code, 112) || U32.is_eq(code, 32),
    U32.is_eq(code, 114), U32.is_eq(code, 9), g)

def Snake.on_key_ended_if(is_tab: Bool, is_retry: Bool, g: Snake) -> Snake:
  match is_tab is_retry g:
    case True{} _ Snake{_, mo, _, _, _, _, _, _, bs, bp, _, _, _, +sd}:
      Snake.reset(Title{}, Mode.toggle(mo), bs, bp, Rng.next(sd))
    case False{} True{} Snake{_, mo, _, _, _, _, _, _, bs, bp, _, _, _, +sd}:
      Snake.reset(Playing{}, mo, bs, bp, Rng.next(sd))
    case False{} False{} g:
      g

def Snake.on_key_ended(+code: U32, g: Snake) -> Snake:
  Snake.on_key_ended_if(U32.is_eq(code, 9),
    U32.is_eq(code, 13) || U32.is_eq(code, 32) || U32.is_eq(code, 114), g)

def Snake.on_key_down(+code: U32, g: Snake) -> Snake:
  match g:
    case Snake{Title{}, mo, body, dir, q, food, bonus, sc, bs, bp, ap, ta, fr, sd}:
      Snake.on_key_title(code,
        Snake{Title{}, mo, body, dir, q, food, bonus, sc, bs, bp, ap, ta, fr, sd})
    case Snake{Playing{}, mo, body, dir, q, food, bonus, sc, bs, bp, ap, ta, fr, sd}:
      Snake.on_key_playing(code,
        Snake{Playing{}, mo, body, dir, q, food, bonus, sc, bs, bp, ap, ta, fr, sd})
    case Snake{Paused{}, mo, body, dir, q, food, bonus, sc, bs, bp, ap, ta, fr, sd}:
      Snake.on_key_paused(code,
        Snake{Paused{}, mo, body, dir, q, food, bonus, sc, bs, bp, ap, ta, fr, sd})
    case Snake{Over{}, mo, body, dir, q, food, bonus, sc, bs, bp, ap, ta, fr, sd}:
      Snake.on_key_ended(code,
        Snake{Over{}, mo, body, dir, q, food, bonus, sc, bs, bp, ap, ta, fr, sd})
    case Snake{Win{}, mo, body, dir, q, food, bonus, sc, bs, bp, ap, ta, fr, sd}:
      Snake.on_key_ended(code,
        Snake{Win{}, mo, body, dir, q, food, bonus, sc, bs, bp, ap, ta, fr, sd})

def Snake.event(e: Event, g: Snake) -> Maybe<&2, Snake>:
  match e:
    case Key{27, True{}}:
      None{}
    case Key{code, True{}}:
      Some{Snake.on_key_down(code, g)}
    case Close{}:
      None{}
    case _:
      Some{g}

def Snake.events(es: List<Event>, g: Snake) -> Maybe<&2, Snake>:
  match es:
    case Nil{}:
      Some{g}
    case e <> rest:
      Maybe.bind(&2, Snake, Snake, Snake.event(e, g), g2 => Snake.events(rest, g2))

# ----------------------------------------------------------------------------
# Passo de simulacao do Snake
# ----------------------------------------------------------------------------

def Bonus.tick_if(expired: Bool, pos: Cell, t: U32) -> Bonus:
  match expired:
    case True{}:
      NoBonus{}
    case False{}:
      HasBonus{pos, (t - 1 : U32)}

def Bonus.tick(b: Bonus) -> Bonus:
  match b:
    case NoBonus{}:
      NoBonus{}
    case HasBonus{pos, +t}:
      Bonus.tick_if((t <= 1 : U32), pos, t)

def Bonus.matches(b: Bonus, +c: Cell) -> Bool:
  match b:
    case NoBonus{}:
      False{}
    case HasBonus{pos, _}:
      Cell.is_eq(pos, c)

def Bonus.avoid_info(b: Bonus) -> Bool & Cell:
  match b:
    case NoBonus{}:
      (False{}, Cell{0, 0})
    case HasBonus{p, _}:
      (True{}, p)

def Bonus.timer_width(b: Bonus) -> U32:
  match b:
    case NoBonus{}:
      0
    case HasBonus{_, t}:
      ((t * 128) / 360 : U32)

def Bonus.from_maybe(mb: Maybe<&2, Cell>, s: U32) -> Bonus & U32:
  match mb:
    case None{}:
      (NoBonus{}, s)
    case Some{bpos}:
      (HasBonus{bpos, 360}, s)

def Bonus.from_spawn(res: Maybe<&2, Cell> & U32) -> Bonus & U32:
  (mb, s) = res
  Bonus.from_maybe(mb, s)

def Bonus.maybe_spawn(
  should: Bool, cur: Bonus, +body: List<&2, Cell>, +food: Cell, +seed: U32
) -> Bonus & U32:
  match should cur:
    case False{} cur:
      (cur, seed)
    case True{} HasBonus{pos, t}:
      (HasBonus{pos, t}, seed)
    case True{} NoBonus{}:
      Bonus.from_spawn(Free.spawn(body, food, True{}, Cell{0, 0}, False{}, seed))

def Snake.finish_eat_food(
  bres: Bonus & U32, mo: Mode, body: List<&2, Cell>, dir: Dir, q: DirQueue,
  nfood: Cell, sc: U32, bs: U32, bp: U32, ap: U32, fr: U32
) -> Snake:
  (nbonus, s3) = bres
  Snake{Playing{}, mo, body, dir, q, nfood, nbonus, sc, bs, bp, ap, 0, fr, s3}

def Snake.after_eat_food(
  mfood: Maybe<&2, Cell>, +mo: Mode, +body: List<&2, Cell>, dir: Dir,
  q: DirQueue, bonus: Bonus, +sc: U32, bs: U32, bp: U32, +ap: U32, fr: U32,
  +sd: U32
) -> Snake:
  match mfood:
    case None{}:
      Snake{Win{}, mo, body, dir, q, Cell{0, 0}, NoBonus{}, sc, bs, bp, ap, 0,
        fr, sd}
    case Some{+nfood}:
      +spawn_bonus = U32.is_eq((ap % 5 : U32), 0)
      Snake.finish_eat_food(
        Bonus.maybe_spawn(spawn_bonus, bonus, body, nfood, sd),
        mo, body, dir, q, nfood, sc, bs, bp, ap, fr)

def Snake.after_bonus_win(
  win: Bool, mo: Mode, body: List<&2, Cell>, dir: Dir, q: DirQueue, food: Cell,
  sc: U32, bs: U32, bp: U32, ap: U32, fr: U32, sd: U32
) -> Snake:
  match win:
    case True{}:
      Snake{Win{}, mo, body, dir, q, food, NoBonus{}, sc, bs, bp, ap, 0, fr, sd}
    case False{}:
      Snake{Playing{}, mo, body, dir, q, food, NoBonus{}, sc, bs, bp, ap, 0,
        fr, sd}

def Snake.after_food_spawned(
  fres: Maybe<&2, Cell> & U32, +mo: Mode, +nbody: List<&2, Cell>, dir: Dir,
  q: DirQueue, bonus: Bonus, +nsc: U32, nbs: U32, nbp: U32, +nap: U32, fr: U32
) -> Snake:
  (mfood, s2) = fres
  Snake.after_eat_food(mfood, mo, nbody, dir, q, bonus, nsc, nbs, nbp, nap,
    fr, s2)

def Snake.after_food_avoid(
  av: Bool & Cell, bests: U32 & U32, +mo: Mode, +nbody: List<&2, Cell>,
  dir: Dir, q: DirQueue, bonus: Bonus, +nsc: U32, +nap: U32, fr: U32, +sd: U32
) -> Snake:
  (has_b, bpos) = av
  (nbs, nbp) = bests
  Snake.after_food_spawned(
    Free.spawn(nbody, bpos, has_b, Cell{0, 0}, False{}, sd),
    mo, nbody, dir, q, bonus, nsc, nbs, nbp, nap, fr)

def Snake.after_bonus_bests(
  bests: U32 & U32, mo: Mode, +nbody: List<&2, Cell>, dir: Dir, q: DirQueue,
  food: Cell, nsc: U32, ap: U32, fr: U32, sd: U32
) -> Snake:
  (nbs, nbp) = bests
  +win = (Body.len(nbody, 0) >= 224 : U32)
  Snake.after_bonus_win(win, mo, nbody, dir, q, food, nsc, nbs, nbp, ap,
    fr, sd)

def Snake.after_move(
  ate_food: Bool, ate_bonus: Bool, +mo: Mode, +nbody: List<&2, Cell>, dir: Dir,
  q: DirQueue, +food: Cell, +bonus: Bonus, +sc: U32, +bs: U32, +bp: U32,
  +ap: U32, fr: U32, +sd: U32
) -> Snake:
  match ate_food ate_bonus:
    case True{} _:
      +nsc = Snake.eat_score(sc, False{})
      +nap = (ap + 1 : U32)
      Snake.after_food_avoid(Bonus.avoid_info(bonus),
        Snake.update_best(mo, nsc, bs, bp),
        mo, nbody, dir, q, bonus, nsc, nap, fr, sd)
    case False{} True{}:
      +nsc = Snake.eat_score(sc, True{})
      Snake.after_bonus_bests(Snake.update_best(mo, nsc, bs, bp),
        mo, nbody, dir, q, food, nsc, ap, fr, sd)
    case False{} False{}:
      Snake{Playing{}, mo, nbody, dir, q, food, bonus, sc, bs, bp, ap, 0, fr, sd}

def Snake.grow_body(
  grow: Bool, nhead: Cell, body: List<&2, Cell>
) -> List<&2, Cell>:
  match grow:
    case True{}:
      nhead <> body
    case False{}:
      nhead <> Body.drop_last(body)

def Snake.apply_collision(
  hit_self: Bool, ate_food: Bool, ate_bonus: Bool, grow: Bool, nhead: Cell,
  +mo: Mode, +body: List<&2, Cell>, dir: Dir, q: DirQueue, +food: Cell,
  +bonus: Bonus, +sc: U32, +bs: U32, +bp: U32, +ap: U32, fr: U32, +sd: U32
) -> Snake:
  match hit_self:
    case True{}:
      Snake{Over{}, mo, body, dir, q, food, bonus, sc, bs, bp, ap, 0, fr, sd}
    case False{}:
      +nbody = Snake.grow_body(grow, nhead, body)
      Snake.after_move(ate_food, ate_bonus, mo, nbody, dir, q, food, bonus,
        sc, bs, bp, ap, fr, sd)

def Snake.apply_head(
  mnext: Maybe<&2, Cell>, +mo: Mode, +body: List<&2, Cell>, dir: Dir,
  q: DirQueue, +food: Cell, +bonus: Bonus, +sc: U32, +bs: U32, +bp: U32,
  +ap: U32, fr: U32, +sd: U32
) -> Snake:
  match mnext:
    case None{}:
      Snake{Over{}, mo, body, dir, q, food, bonus, sc, bs, bp, ap, 0, fr, sd}
    case Some{+nhead}:
      +ate_food = Cell.is_eq(nhead, food)
      +ate_bonus = Bonus.matches(bonus, nhead)
      +grow = ate_food || ate_bonus
      +hit_self = pick_bool(grow, Body.contains(body, nhead),
        Body.contains_except_tail(body, nhead))
      Snake.apply_collision(hit_self, ate_food, ate_bonus, grow, nhead, mo,
        body, dir, q, food, bonus, sc, bs, bp, ap, fr, sd)

def Snake.step_move_popped(
  dq: Dir & DirQueue, +mo: Mode, +body: List<&2, Cell>, +food: Cell,
  +bonus: Bonus, +sc: U32, +bs: U32, +bp: U32, +ap: U32, fr: U32, +sd: U32
) -> Snake:
  match dq body:
    case (+ndir, nq) Nil{}:
      Snake{Over{}, mo, Nil{}, ndir, nq, food, bonus, sc, bs, bp, ap, 0, fr, sd}
    case (+ndir, nq) Con{+head, rest}:
      mnext = Step.next(mo, head, ndir)
      Snake.apply_head(mnext, mo, head <> rest, ndir, nq, food, bonus, sc, bs,
        bp, ap, fr, sd)

def Snake.step_move(g: Snake) -> Snake:
  Snake{ph, +mo, +body, dir, q, +food, +bonus, +sc, +bs, +bp, +ap, ta, fr, +sd} = g
  Snake.step_move_popped(Queue.pop(dir, q), mo, body, food, bonus, sc, bs, bp,
    ap, fr, sd)

def Snake.step_playing_if(
  do_step: Bool, mo: Mode, body: List<&2, Cell>, dir: Dir, q: DirQueue,
  food: Cell, bonus: Bonus, sc: U32, bs: U32, bp: U32, ap: U32, ta2: U32,
  fr2: U32, sd: U32
) -> Snake:
  match do_step:
    case True{}:
      Snake.step_move(
        Snake{Playing{}, mo, body, dir, q, food, bonus, sc, bs, bp, ap, 0,
          fr2, sd})
    case False{}:
      Snake{Playing{}, mo, body, dir, q, food, bonus, sc, bs, bp, ap, ta2,
        fr2, sd}

def Snake.step_playing(g: Snake) -> Snake:
  Snake{ph, mo, body, dir, q, food, bonus, sc, bs, bp, +ap, +ta, +fr, sd} = g
  +fr2 = (fr + 1 : U32)
  +ta2 = (ta + 1 : U32)
  +need = Snake.speed_frames(ap)
  bonus2 = Bonus.tick(bonus)
  Snake.step_playing_if((ta2 >= need : U32), mo, body, dir, q, food, bonus2,
    sc, bs, bp, ap, ta2, fr2, sd)

def Snake.step_frame(g: Snake) -> Snake:
  match g:
    case Snake{Playing{}, mo, body, dir, q, food, bonus, sc, bs, bp, ap, ta, fr, sd}:
      Snake.step_playing(
        Snake{Playing{}, mo, body, dir, q, food, bonus, sc, bs, bp, ap, ta, fr, sd})
    case Snake{ph, mo, body, dir, q, food, bonus, sc, bs, bp, ap, ta, fr, sd}:
      Snake{ph, mo, body, dir, q, food, bonus, sc, bs, bp, ap, ta,
        (fr + 1 : U32), sd}

def Snake.tick_next(mg: Maybe<&2, Snake>) -> IO(Maybe<Snake>):
  match mg:
    case None{}:
      IO.pure(Maybe<Snake>, None{})
    case Some{g2}:
      IO.pure(Maybe<Snake>, Some{Snake.step_frame(g2)})

def Snake.tick(events: List<Event>, g: Snake) -> IO(Maybe<Snake>):
  Snake.tick_next(Snake.events(events, g))

# ----------------------------------------------------------------------------
# Renderizacao em quadtree Image (1024 x 960, celulas 64x64 px, blocos 8x8 px)
#
# A raiz do quadtree tem 1024x1024 (2^10):
#   ty = 0      (by: 0..7,   y:   0..63)  -> HUD (64 px)
#   ty = 1..14  (by: 8..119, y:  64..959) -> Tabuleiro 16x14 (896 px)
#   ty = 15     (y: 960..1023)            -> Fora da janela (Pix{0})
# ----------------------------------------------------------------------------

def Font.digit_bits(+d: U32) -> U32:
  pick_u32(U32.is_eq(d, 0), 31599,
  pick_u32(U32.is_eq(d, 1),  9362,
  pick_u32(U32.is_eq(d, 2), 29671,
  pick_u32(U32.is_eq(d, 3), 29391,
  pick_u32(U32.is_eq(d, 4), 23497,
  pick_u32(U32.is_eq(d, 5), 31183,
  pick_u32(U32.is_eq(d, 6), 31215,
  pick_u32(U32.is_eq(d, 7), 29257,
  pick_u32(U32.is_eq(d, 8), 31727, 31695)))))))))

def Font.digit_on_in(in_box: Bool, +d: U32, +cx: U32, +cy: U32) -> Bool:
  match in_box:
    case False{}:
      False{}
    case True{}:
      +shift = (14 - (cy * 3 + cx) : U32)
      +bit = ((Font.digit_bits(d) >> U32.to_nat(shift)) .&. 1 : U32)
      U32.is_eq(bit, 1)

def Font.digit_on(+d: U32, +cx: U32, +cy: U32) -> Bool:
  Font.digit_on_in(((cx < 3) && (cy < 5) : U32), d, cx, cy)

def Font.number4_in(
  inside: Bool, +val: U32, +ox: U32, +oy: U32, +bx: U32, +by: U32
) -> Bool:
  match inside:
    case False{}:
      False{}
    case True{}:
      +rx = (bx - ox : U32)
      +ry = (by - oy : U32)
      +slot = (rx / 4 : U32)
      +cx = (rx % 4 : U32)
      +dig = pick_u32(U32.is_eq(slot, 0), ((val / 1000) % 10 : U32),
             pick_u32(U32.is_eq(slot, 1), ((val / 100) % 10 : U32),
             pick_u32(U32.is_eq(slot, 2), ((val / 10) % 10 : U32),
             (val % 10 : U32))))
      Font.digit_on(dig, cx, ry)

def Font.number4_on(+val: U32, +ox: U32, +oy: U32, +bx: U32, +by: U32) -> Bool:
  Font.number4_in(
    ((bx >= ox) && (bx < ox + 15) && (by >= oy) && (by < oy + 5) : U32),
    val, ox, oy, bx, by)

def Draw.mode_color(m: Mode) -> U32:
  match m:
    case Solid{}:
      15680580
    case Portal{}:
      9133302

def Draw.edge_color(m: Mode) -> U32:
  match m:
    case Solid{}:
      4674921
    case Portal{}:
      9133302

def Draw.status_color(ph: Phase, +fr: U32) -> U32:
  match ph:
    case Title{}:
      pick_u32((((fr / 20) % 2) < 1 : U32), 2278750, 1409085)
    case Playing{}:
      2278750
    case Paused{}:
      3718648
    case Over{}:
      15680580
    case Win{}:
      16436245

def Draw.hud_pixel(+bx: U32, +by: U32, +g: Snake) -> U32:
  Snake{ph, +mo, body, dir, q, food, bonus, +sc, +bs, +bp, +ap, ta, +fr, sd} = g
  +best = Snake.best_for(mo, bs, bp)
  +bonus_w = Bonus.timer_width(bonus)
  +is_sep = U32.is_eq(by, 7)
  +is_bbar = U32.is_eq(by, 6) && (bx < bonus_w : U32)
  +is_score = Font.number4_on(sc, 4, 1, bx, by)
  +is_best = Font.number4_on(best, 26, 1, bx, by)
  +in_mode = ((bx >= 50) && (bx < 70) && (by >= 1) && (by < 6) : U32)
  +mode_border = in_mode &&
    (U32.is_eq(bx, 50) || U32.is_eq(bx, 69) || U32.is_eq(by, 1) || U32.is_eq(by, 5))
  +mode_col = Draw.mode_color(mo)
  +in_status = ((bx >= 104) && (bx < 124) && (by >= 1) && (by < 6) : U32)
  +status_col = Draw.status_color(ph, fr)
  +spd_bars = (10 - Snake.speed_frames(ap) : U32)
  +in_spd = ((bx >= 78) && (bx < 78 + spd_bars * 3) && (by >= 2) && (by < 5)
    && (((bx - 78) % 3) < 2) : U32)
  pick_u32(is_sep, 2963272,
  pick_u32(is_bbar, 16436245,
  pick_u32(is_score, 16317692,
  pick_u32(is_best, 16436245,
  pick_u32(mode_border, mode_col,
  pick_u32(in_spd, 3718648,
  pick_u32(in_status, status_col, 988190)))))))

def Draw.tile_bg(+gx: U32, +gy: U32) -> U32:
  pick_u32(U32.is_eq(((gx + gy) % 2 : U32), 0), 1317414, 1580845)

def Draw.is_corner(+lx: U32, +ly: U32) -> Bool:
  (U32.is_eq(lx, 0) || U32.is_eq(lx, 7)) && (U32.is_eq(ly, 0) || U32.is_eq(ly, 7))

def Draw.head_eye(+lx: U32, +ly: U32, d: Dir) -> Bool:
  match d:
    case Right{}:
      U32.is_eq(lx, 5) && (U32.is_eq(ly, 2) || U32.is_eq(ly, 5))
    case Left{}:
      U32.is_eq(lx, 2) && (U32.is_eq(ly, 2) || U32.is_eq(ly, 5))
    case Up{}:
      U32.is_eq(ly, 2) && (U32.is_eq(lx, 2) || U32.is_eq(lx, 5))
    case Down{}:
      U32.is_eq(ly, 5) && (U32.is_eq(lx, 2) || U32.is_eq(lx, 5))

def Draw.head_pixel(+lx: U32, +ly: U32, d: Dir, +dead: Bool, bg: U32) -> U32:
  +is_c = Draw.is_corner(lx, ly)
  +hcol = pick_u32(dead, 15680580, 3462041)
  +eye = Draw.head_eye(lx, ly, d)
  pick_u32(is_c, bg, pick_u32(eye, pick_u32(dead, 16777215, 988970), hcol))

def Draw.body_pixel(+lx: U32, +ly: U32, +idx: U32, dead: Bool, bg: U32) -> U32:
  +is_c = Draw.is_corner(lx, ly)
  +dark = (idx > 6 : U32)
  +col = pick_u32(dead, pick_u32(dark, 8330525, 14427686),
    pick_u32(dark, 1409085, 2278750))
  pick_u32(is_c, bg, col)

def Draw.apple_pixel(+lx: U32, +ly: U32, +is_gold: Bool, bg: U32) -> U32:
  +in_berry = ((lx >= 1) && (lx <= 6) && (ly >= 2) && (ly <= 6) : U32)
    && Bool.not((U32.is_eq(lx, 1) || U32.is_eq(lx, 6)) && (U32.is_eq(ly, 2) || U32.is_eq(ly, 6)))
  +is_leaf = U32.is_eq(ly, 1) && (U32.is_eq(lx, 4) || U32.is_eq(lx, 5))
  +is_shine = U32.is_eq(lx, 2) && U32.is_eq(ly, 3)
  +main_col = pick_u32(is_gold, 16096779, 15680580)
  +shine_col = pick_u32(is_gold, 16710083, 16700106)
  pick_u32(is_leaf, 4906624,
  pick_u32(is_shine, shine_col,
  pick_u32(in_berry, main_col, bg)))

def Draw.board_border(+bx: U32, +by: U32) -> Bool:
  U32.is_eq(bx, 0) || U32.is_eq(bx, 127) || U32.is_eq(by, 8) || U32.is_eq(by, 119)

def Draw.is_over_phase(ph: Phase) -> Bool:
  match ph:
    case Over{}:
      True{}
    case _:
      False{}

def Draw.has_overlay(ph: Phase) -> Bool:
  match ph:
    case Playing{}:
      False{}
    case _:
      True{}

def Draw.overlay_color(ph: Phase) -> U32:
  match ph:
    case Title{}:
      4906624
    case Paused{}:
      3718648
    case Over{}:
      15680580
    case Win{}:
      16436245
    case Playing{}:
      4906624

def Draw.in_overlay_card(+bx: U32, +by: U32) -> Bool:
  ((bx >= 32) && (bx < 96) && (by >= 44) && (by < 80) : U32)

def Font.glyph_on_in(in_box: Bool, +bits: U32, +cx: U32, +cy: U32) -> Bool:
  match in_box:
    case False{}:
      False{}
    case True{}:
      +shift = (14 - (cy * 3 + cx) : U32)
      +bit = ((bits >> U32.to_nat(shift)) .&. 1 : U32)
      U32.is_eq(bit, 1)

def Font.glyph_on(+bits: U32, +cx: U32, +cy: U32) -> Bool:
  Font.glyph_on_in(((cx < 3) && (cy < 5) : U32), bits, cx, cy)

def Font.word5_bits(ph: Phase, +slot: U32) -> U32:
  match ph:
    case Title{}:
      pick_u32(U32.is_eq(slot, 0), 31183,
      pick_u32(U32.is_eq(slot, 1), 31597,
      pick_u32(U32.is_eq(slot, 2), 11245,
      pick_u32(U32.is_eq(slot, 3), 23469, 31143))))
    case Paused{}:
      pick_u32(U32.is_eq(slot, 0), 31716,
      pick_u32(U32.is_eq(slot, 1), 11245,
      pick_u32(U32.is_eq(slot, 2), 23407,
      pick_u32(U32.is_eq(slot, 3), 31183, 11245))))
    case Over{}:
      pick_u32(U32.is_eq(slot, 0), 31599,
      pick_u32(U32.is_eq(slot, 1), 23402,
      pick_u32(U32.is_eq(slot, 2), 31143,
      pick_u32(U32.is_eq(slot, 3), 27565, 9346))))
    case Win{}:
      pick_u32(U32.is_eq(slot, 0), 23421,
      pick_u32(U32.is_eq(slot, 1), 29847,
      pick_u32(U32.is_eq(slot, 2), 31597,
      pick_u32(U32.is_eq(slot, 3), 9346, 9346))))
    case Playing{}:
      0

def Font.word5_in(
  inside: Bool, ph: Phase, +ox: U32, +oy: U32, +bx: U32, +by: U32
) -> Bool:
  match inside:
    case False{}:
      False{}
    case True{}:
      +rx = (bx - ox : U32)
      +ry = (by - oy : U32)
      +slot = (rx / 4 : U32)
      +cx = (rx % 4 : U32)
      Font.glyph_on(Font.word5_bits(ph, slot), cx, ry)

def Font.word5_on(ph: Phase, +ox: U32, +oy: U32, +bx: U32, +by: U32) -> Bool:
  Font.word5_in(
    ((bx >= ox) && (bx < ox + 19) && (by >= oy) && (by < oy + 5) : U32),
    ph, ox, oy, bx, by)

def Draw.overlay_pixel(+bx: U32, +by: U32, +g: Snake) -> U32:
  Snake{+ph, mo, body, dir, q, food, bonus, +sc, bs, bp, ap, ta, +fr, sd} = g
  +border = U32.is_eq(bx, 32) || U32.is_eq(bx, 95) || U32.is_eq(by, 44) || U32.is_eq(by, 79)
  +accent = Draw.overlay_color(ph)
  +title_on = Font.word5_on(ph, 54, 50, bx, by)
  +pulse = U32.is_eq(((fr / 24) % 2 : U32), 0)
  +cta = ((bx >= 48) && (bx < 80) && (by >= 71) && (by < 73) : U32) && pulse
  +sc_on = Font.number4_on(sc, 56, 61, bx, by)
  pick_u32(border, accent,
  pick_u32(title_on, accent,
  pick_u32(sc_on, 16777215,
  pick_u32(cta, accent, 1317672))))

def Draw.cell_snake_or_food(
  midx: Maybe<&2, U32>, +c: Cell, +lx: U32, +ly: U32, dir: Dir, +dead: Bool,
  +food: Cell, +bonus: Bonus, +bg: U32
) -> U32:
  match midx:
    case Some{+idx}:
      pick_u32(U32.is_eq(idx, 0),
        Draw.head_pixel(lx, ly, dir, dead, bg),
        Draw.body_pixel(lx, ly, idx, dead, bg))
    case None{}:
      pick_u32(Cell.is_eq(c, food),
        Draw.apple_pixel(lx, ly, False{}, bg),
        pick_u32(Bonus.matches(bonus, c),
          Draw.apple_pixel(lx, ly, True{}, bg),
          bg))

def Draw.board_cell_pixel(+bx: U32, +by: U32, +g: Snake) -> U32:
  Snake{+ph, +mo, +body, dir, q, +food, +bonus, sc, bs, bp, ap, ta, fr, sd} = g
  +gx = (bx / 8 : U32)
  +gy = ((by - 8) / 8 : U32)
  +lx = (bx % 8 : U32)
  +ly = ((by - 8) % 8 : U32)
  +bg = Draw.tile_bg(gx, gy)
  +c = {Cell{gx, gy} : Cell}
  +dead = Draw.is_over_phase(ph)
  +cell_col = Draw.cell_snake_or_food(Body.index_of(body, c, 0), c, lx, ly,
    dir, dead, food, bonus, bg)
  pick_u32(Draw.board_border(bx, by) && U32.is_eq(cell_col, bg),
    Draw.edge_color(mo), cell_col)

def Draw.board_pixel_if(ov: Bool, +bx: U32, +by: U32, +g: Snake) -> U32:
  match ov:
    case True{}:
      Draw.overlay_pixel(bx, by, g)
    case False{}:
      Draw.board_cell_pixel(bx, by, g)

def Draw.board_pixel(+bx: U32, +by: U32, +g: Snake) -> U32:
  Snake{+ph, _, _, _, _, _, _, _, _, _, _, _, _, _} = g
  Draw.board_pixel_if(Draw.has_overlay(ph) && Draw.in_overlay_card(bx, by),
    bx, by, g)

def Draw.pixel8_if(is_hud: Bool, +bx: U32, +by: U32, +g: Snake) -> U32:
  match is_hud:
    case True{}:
      Draw.hud_pixel(bx, by, g)
    case False{}:
      Draw.board_pixel(bx, by, g)

def Draw.pixel8(+bx: U32, +by: U32, +g: Snake) -> U32:
  Draw.pixel8_if((by < 8 : U32), bx, by, g)

def Draw.tile_is_flat_if(
  not_plain: Bool, +tx: U32, +ty: U32, +body: List<&2, Cell>, +food: Cell,
  +bonus: Bonus
) -> Bool:
  match not_plain:
    case True{}:
      False{}
    case False{}:
      +c = {Cell{tx, (ty - 1 : U32)} : Cell}
      Bool.not(Body.contains(body, c) || Cell.is_eq(c, food) || Bonus.matches(bonus, c))

def Draw.tile_is_flat(+tx: U32, +ty: U32, +g: Snake) -> Bool:
  Snake{+ph, _, +body, _, _, +food, +bonus, _, _, _, _, _, _, _} = g
  +is_hud = U32.is_eq(ty, 0)
  +is_edge = U32.is_eq(tx, 0) || U32.is_eq(tx, 15) || U32.is_eq(ty, 1) || U32.is_eq(ty, 14)
  +in_ov = Draw.has_overlay(ph) && ((tx >= 4) && (tx < 12) && (ty >= 5) && (ty < 10) : U32)
  Draw.tile_is_flat_if(is_hud || is_edge || in_ov, tx, ty, body, food, bonus)

def Draw.subtile(+d: Nat, +bx: U32, +by: U32, +g: Snake) -> Image:
  match d:
    case 0n:
      Pix{Draw.pixel8(bx, by, g)}
    case 1n+e:
      +h = U32.shln(1, e)
      +bx1 = (bx + h : U32)
      +by1 = (by + h : U32)
      tl = Draw.subtile(e, bx, by, g)
      tr = Draw.subtile(e, bx1, by, g)
      bl = Draw.subtile(e, bx, by1, g)
      br = Draw.subtile(e, bx1, by1, g)
      Qua{tl, tr, bl, br}

def Draw.tile_leaf_in(
  flat: Bool, +tx: U32, +ty: U32, +g: Snake
) -> Image:
  match flat:
    case True{}:
      Pix{Draw.tile_bg(tx, (ty - 1 : U32))}
    case False{}:
      Draw.subtile(3n, (tx * 8 : U32), (ty * 8 : U32), g)

def Draw.tile_leaf(
  out_of_win: Bool, +tx: U32, +ty: U32, +g: Snake
) -> Image:
  match out_of_win:
    case True{}:
      Pix{0}
    case False{}:
      Draw.tile_leaf_in(Draw.tile_is_flat(tx, ty, g), tx, ty, g)

def Draw.tiles(+d: Nat, +tx: U32, +ty: U32, +g: Snake) -> Image:
  match d:
    case 0n:
      Draw.tile_leaf(U32.is_eq(ty, 15), tx, ty, g)
    case 1n+e:
      +h = U32.shln(1, e)
      +tx1 = (tx + h : U32)
      +ty1 = (ty + h : U32)
      tl tr bl br = Draw.tiles(e, tx, ty, g)
        Draw.tiles(e, tx1, ty, g)
        Draw.tiles(e, tx, ty1, g)
        Draw.tiles(e, tx1, ty1, g)
      Qua{tl, tr, bl, br}

def Snake.view(g: Snake) -> Snake & Image:
  +g2 = g
  (g2, Draw.tiles(4n, 0, 0, g2))

# ----------------------------------------------------------------------------
# Loop de janela nativo (1024 x 960) com suporte a tela cheia (F / F11)
# ----------------------------------------------------------------------------

def Fullscreen.is_key(e: Event) -> Bool:
  match e:
    case Key{+code, True{}}:
      U32.is_eq(code, 102) || U32.is_eq(code, 63246)
    case _:
      False{}

def Snake.events_fs_one(e: Event, mg: Maybe<&2, Snake>) -> Maybe<&2, Snake>:
  match mg:
    case None{}:
      None{}
    case Some{g}:
      Snake.event(e, g)

def Snake.events_fs(
  es: List<Event>, toggle: Bool, mg: Maybe<&2, Snake>
) -> Bool & Maybe<&2, Snake>:
  match es:
    case Nil{}:
      (toggle, mg)
    case +e <> rest:
      Snake.events_fs(rest, Bool.xor(toggle, Fullscreen.is_key(e)),
        Snake.events_fs_one(e, mg))

def Fullscreen.unwrap_win(
  res: Window & Result<&1, &1, U32 & String, Unit>
) -> Window:
  (w, _) = res
  w

def Fullscreen.apply(want_toggle: Bool, win: Window, +full: Bool) -> IO(Window & Bool):
  match want_toggle:
    case False{}:
      IO.pure(Window & Bool, (win, full))
    case True{}:
      +next_full = Bool.not(full)
      do IO<Window & Bool>:
        res : Window & Result<&1, &1, U32 & String, Unit> <- Window.fullscreen(win, next_full)
        return (Fullscreen.unwrap_win(res), next_full)

def Snake.loop_continue(
  wb: Window & Bool, g2: Snake,
  rest: Window -> Bool -> Snake -> IO(Unit)
) -> IO(Unit):
  (win, full) = wb
  rest(win, full, Snake.step_frame(g2))

def Snake.loop_apply(
  evres: Bool & Maybe<&2, Snake>, win: Window, +full: Bool,
  rest: Window -> Bool -> Snake -> IO(Unit)
) -> IO(Unit):
  match evres:
    case (_, None{}):
      Window.close(win)
    case (want_toggle, Some{g2}):
      do IO<Unit>:
        wb : Window & Bool <- Fullscreen.apply(want_toggle, win, full)
        Snake.loop_continue(wb, g2, rest)

def Snake.loop_turn(
  shown: Window & Image & List<Event>, +full: Bool, state: Snake,
  rest: Window -> Bool -> Snake -> IO(Unit)
) -> IO(Unit):
  (win, img, events) = shown
  do IO<Unit>:
    Unit <- IO.pure(Unit, Image.drop!(img))
    Snake.loop_apply(Snake.events_fs(events, False{}, Some{state}),
      win, full, rest)

def Snake.loop_draw(
  drawn: Snake & Image, win: Window, full: Bool,
  rest: Window -> Bool -> Snake -> IO(Unit)
) -> IO(Unit):
  (state, img) = drawn
  do IO<Unit>:
    shown : Window & Image & List<Event> <- Window.frame(win, img)
    Snake.loop_turn(shown, full, state, rest)

def Snake.loop(fuel: Nat, win: Window, full: Bool, state: Snake) -> IO(Unit):
  match fuel:
    case 0n:
      Window.close(win)
    case 1n+f:
      Snake.loop_draw(Snake.view(state), win, full,
        w => fl => s => Snake.loop(f, w, fl, s))

def Seed.unwrap(r: Result<&1, &1, U32 & String, U32>) -> U32:
  match r:
    case Done{v}:
      v
    case Fail{_}:
      1337

def main() -> IO(Unit):
  do IO<Unit>:
    raw : Result<&1, &1, U32 & String, U32> <- IO.random_u32()
    seed : U32 = Seed.unwrap(raw)
    win : Window <- IO.try(Window, Window.open("Snake - Bend 2", 1024, 960))
    Snake.loop(4294967295n, win, False{}, Snake.init(seed))
