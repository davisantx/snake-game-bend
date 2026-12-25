# Snake 2D (Bend 2) -- Provas formais de todas as leis em LAWS.bend
#
# Verificacao:
#   bend PROOF.bend
#   bend PROOF.bend --verdict

import Base
import ./main.bend as Game
import ./LAWS.bend as Laws

def Laws.esc_quits(rest, g):
  {==}

def Laws.close_quits(rest, g):
  {==}

def Laws.opposite_involutive(d):
  match d:
    case Game.Up{}:
      {==}
    case Game.Down{}:
      {==}
    case Game.Left{}:
      {==}
    case Game.Right{}:
      {==}

def Laws.opposite_never_equal(d):
  match d:
    case Game.Up{}:
      {==}
    case Game.Down{}:
      {==}
    case Game.Left{}:
      {==}
    case Game.Right{}:
      {==}

def Laws.mode_toggle_involutive(m):
  match m:
    case Game.Solid{}:
      {==}
    case Game.Portal{}:
      {==}

def Laws.queue_blocks_reverse(cur):
  match cur:
    case Game.Up{}:
      {==}
    case Game.Down{}:
      {==}
    case Game.Left{}:
      {==}
    case Game.Right{}:
      {==}

def Laws.queue_blocks_same(cur):
  match cur:
    case Game.Up{}:
      {==}
    case Game.Down{}:
      {==}
    case Game.Left{}:
      {==}
    case Game.Right{}:
      {==}

def Laws.queue_blocks_second_reverse(cur, d1):
  match d1:
    case Game.Up{}:
      {==}
    case Game.Down{}:
      {==}
    case Game.Left{}:
      {==}
    case Game.Right{}:
      {==}

def Laws.solid_left_wall_kills(y):
  {==}

def Laws.solid_right_wall_kills(y):
  {==}

def Laws.solid_top_wall_kills(x):
  {==}

def Laws.solid_bottom_wall_kills(x):
  {==}

def Laws.portal_always_in_bounds():
  {==}

def Laws.pause_resume_identity(mo, body, dir, q, food, bonus, sc, bs, bp, ap, ta, fr, sd):
  {==}

def Laws.eat_regular_adds_10(s):
  {==}

def Laws.eat_bonus_adds_30(s):
  {==}
