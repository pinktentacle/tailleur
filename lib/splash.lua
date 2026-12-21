-- the opening: a hummed tune is drawn by a pen, wobbling as voices do; a
-- tape measure slides in under it and the tailor chalks where each note
-- starts; the wobbles are pinned into straight notes; then a needle
-- stitches the title along the chalk while the notes fade, a glint runs
-- along it, and the line under it says what it does. Silent; any key
-- skips it.

local Title = include("lib/title")

local S = {}

S.DUR = 3.3
local WORD = "tailleur"
local SC = 3
local TY = 8                     -- the title's ascender line
local TAPE_Y = 54
local PEN0, PEN1 = 0.05, 0.95    -- the pen draws the hum
local TAPE0, TAPE1 = 0.55, 0.95  -- the tape slides in
local CHALK0 = 0.9               -- the chalk marks
local PIN0, PIN1 = 1.15, 1.6     -- the wobbles pinned straight
local SEW0, SEW1 = 1.65, 2.6     -- the needle sews the title
local GLINT = 2.65

-- the hummed tune: the start of a round, as notes { beat, beats, step }
local NOTES = { { 0, 1, 0 }, { 1, 1, 2 }, { 2, 1, 4 }, { 3, 1, 0 }, { 4, 1, 0 }, { 5, 1, 2 }, { 6, 1, 4 }, { 7, 1, 0 },
  { 8, 1, 4 }, { 9, 1, 5 }, { 10, 2, 7 } }
local BEATS = 12
local X0, X1 = 6, 122

local function ease(x) x = util.clamp(x, 0, 1); return 1 - (1 - x) ^ 3 end
local function lv(x) return util.clamp(math.floor(x + 0.5), 0, 15) end
local function hash(i, k)
  local h = math.sin(i * 12.9898 + k * 78.233) * 43758.5453
  return h - math.floor(h)
end

local function bx(b) return X0 + (X1 - X0) * b / BEATS end
local function ny(step) return 40 - step * 2.4 end

-- the voice at x: the note's height, with a scoop up into it and a
-- vibrato that grows
local function voice_y(x)
  for i, n in ipairs(NOTES) do
    local a, b = bx(n[1]), bx(n[1] + n[2])
    if x >= a and x < b then
      local u = (x - a) / (b - a)
      local y = ny(n[3])
      if u < 0.18 then y = y + (1 - u / 0.18) * 3 end
      y = y + math.sin(x * 1.3 + i) * 1.6 * util.clamp((u - 0.25) * 2, 0, 1)
      y = y + (hash(i, 5) - 0.5) * 1.2
      return y, i, u
    end
  end
  return nil
end

local cells, tx0
local function layout()
  if cells then return end
  cells = Title.cell_list(WORD, SC)
  tx0 = math.floor(64 - Title.cells(WORD) * SC / 2)
  for _, c in ipairs(cells) do c.x = tx0 + c[1]; c.y = TY + c[2] end
end

local function sew_x(t)
  return tx0 - 4 + (Title.cells(WORD) * SC + 8) * ease((t - SEW0) / (SEW1 - SEW0))
end

function S.draw(t)
  layout()
  screen.clear()
  screen.font_face(1)
  screen.font_size(8)
  screen.line_width(1)
  local fade = 1
  if t > S.DUR - 0.25 then fade = util.clamp((S.DUR - t) / 0.25, 0, 1) end
  local notes_l = 1 - util.clamp((t - SEW0) / 0.6, 0, 1)

  -- the tape measure
  if t > TAPE0 then
    local e = ease((t - TAPE0) / (TAPE1 - TAPE0))
    local off = math.floor((1 - e) * -128)
    screen.level(lv(3 * fade))
    screen.rect(off, TAPE_Y, 128, 8)
    screen.fill()
    screen.level(lv(9 * fade))
    screen.rect(off, TAPE_Y, 128, 1)
    screen.fill()
    for b = 0, BEATS do
      local x = math.floor(bx(b) + off + 0.5)
      screen.level(0)
      screen.rect(x, TAPE_Y + 1, 1, (b % 4 == 0) and 4 or 2)
      screen.fill()
    end
    for k = 0, 2 do
      screen.level(0)
      screen.move(math.floor(bx(k * 4) + off) + 3, TAPE_Y + 7)
      screen.text(tostring(k + 1))
    end
  end

  -- the hum, drawn by the pen, then pinned straight
  if notes_l > 0 then
    local pen = X0 + (X1 - X0) * util.clamp((t - PEN0) / (PEN1 - PEN0), 0, 1)
    local pinned = util.clamp((t - PIN0) / (PIN1 - PIN0), 0, 1)
    for x = X0, math.floor(pen) do
      local y, i, u = voice_y(x)
      if y then
        local yn = ny(NOTES[i][3])
        local p = ease(util.clamp(pinned * 1.6 - (i - 1) * 0.06, 0, 1))
        local yy = y + (yn - y) * p
        local gap = (p > 0.5 and u > 0.92)
        if not gap then
          screen.level(lv((9 + 4 * p) * notes_l * fade))
          screen.rect(x, math.floor(yy), 1, 2)
          screen.fill()
        end
      end
    end
    if t < PEN1 + 0.05 then
      local y = voice_y(math.min(pen, X1 - 1)) or 30
      screen.level(lv(15 * fade))
      screen.move(pen + 1, y)
      screen.line(pen + 6, y - 7)
      screen.stroke()
    end
    -- the chalk marks, then the pins
    for i, n in ipairs(NOTES) do
      local x = math.floor(bx(n[1]))
      local tc = CHALK0 + (i - 1) * 0.022
      if t > tc then
        screen.level(lv(14 * notes_l * fade))
        screen.rect(x, TAPE_Y - 3, 1, 3)
        screen.fill()
      end
      local tp = PIN0 + (i - 1) * 0.035
      if t > tp then
        local fall = util.clamp(1 - (t - tp) / 0.12, 0, 1)
        local y = math.floor(ny(n[3])) - 4 - math.floor(fall * 8)
        screen.level(lv(7 * notes_l * fade))
        screen.rect(x + 1, y + 1, 1, 3)
        screen.fill()
        screen.level(lv(15 * notes_l * fade))
        screen.rect(x, y - 1, 3, 2)
        screen.fill()
      end
    end
  end

  -- the title: chalk dots, then sewn cell by cell as the needle passes
  if t > SEW0 - 0.3 then
    local chalk = util.clamp((t - SEW0 + 0.3) / 0.3, 0, 1)
    local nx = sew_x(t)
    for _, c in ipairs(cells) do
      if t >= SEW0 and c.x < nx then
        local a = (nx - c.x) / 30
        local l = 15 - 4 * math.exp(-a * 3)
        if t > GLINT then
          local gx = -10 + (t - GLINT) * 260
          local d = math.abs((c.x - c.y * 0.5) - gx)
          l = (d < 6) and 15 or 13
        end
        screen.level(lv(l * fade))
        screen.rect(c.x, c.y, SC, SC)
        screen.fill()
      else
        screen.level(lv(4 * chalk * fade))
        screen.rect(c.x + 1, c.y + 1, 1, 1)
        screen.fill()
      end
    end
    -- the needle and its thread
    if t >= SEW0 and t < SEW1 + 0.1 then
      local bob = math.sin(t * 60) * 4
      local y = TY + 10 + bob
      screen.level(lv(6 * fade))
      screen.move(nx - 30, TY + 26)
      screen.line(nx, y)
      screen.stroke()
      screen.level(lv(15 * fade))
      screen.move(nx, y)
      screen.line(nx + 3, y - 9)
      screen.stroke()
    end
  end

  -- the line under it
  if t > SEW1 - 0.15 then
    local a = util.clamp((t - SEW1 + 0.15) / 0.4, 0, 1)
    screen.level(lv(8 * a * fade))
    screen.move(64, 44)
    screen.text_center("your tune, made to measure")
  end
  screen.update()
end

-- the grid: the hum across the columns, the tape on the bottom row, a
-- running stitch
function S.grid(g, t, cols, rows)
  for kx = 1, cols do
    -- on sixteen columns, whatever the grid's size
    local x = (kx - 0.5) * 16 / cols + 0.5
    local b = (x - 1) * BEATS / 16
    local step = 0
    for _, n in ipairs(NOTES) do if b >= n[1] and b < n[1] + n[2] then step = n[3] end end
    local at = PEN0 + (PEN1 - PEN0) * (x - 1) / 16
    if t > at and t < SEW0 + 0.4 then
      local y = rows - 1 - math.floor(step * (rows - 2) / 7 + 0.5)
      g:led(kx, util.clamp(y, 1, rows - 1), (t > PIN0) and 12 or 7)
    end
    if t > TAPE0 + (x - 1) * 0.02 then g:led(kx, rows, (kx % 4 == 1) and 6 or 3) end
    if t > SEW0 then
      local ph = math.floor((t - SEW0) * 12)
      if (kx + ph) % 4 < 2 then g:led(kx, rows // 2, 9) end
    end
  end
end

return S
