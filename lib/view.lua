-- the screen: three pages, the tailor's three tables.
--   the take     a bar of clicks, then the voice drawn as it sings, over a
--                tape measure; then the tailor measures it: chalk marks on
--                the tape, a pin in each note
--   the notes    the tune as notes (a piano roll) under its chords, the
--                pins in the notes, the tape under them
--   the suit     the dress form, the jacket made as the ensemble grows,
--                the style's touch (a hat, a bow tie, tails, a long coat),
--                the needle stitching while it plays; the chord, the
--                players

local Title = include("lib/title")

local V = {}

local function lv(x) return util.clamp(math.floor(x + 0.5), 0, 15) end

local function ascii(s)
  return (tostring(s):gsub("è", "e"):gsub("é", "e"):gsub("°", "o"))
end

local function text(x, y, s, l, align)
  screen.level(lv(l))
  screen.move(x, y)
  s = ascii(s)
  if align == "r" then screen.text_right(s)
  elseif align == "c" then screen.text_center(s)
  else screen.text(s) end
end

-- a chord's name in the small font, the diminished sign drawn as a ring
local function chord_text(x, y, name, l)
  local dim = name:find("°", 1, true) ~= nil
  local base = name:gsub("°", "")
  text(x, y, base, l)
  if dim then
    local w = screen.text_extents(base)
    screen.level(lv(l))
    screen.rect(x + w + 0.5, y - 5.5, 2, 2)
    screen.stroke()
  end
end
V.chord_text = chord_text

local function page_dots(page)
  for i = 1, 3 do
    screen.level((i == page) and 12 or 2)
    screen.rect(117 + (i - 1) * 4, 1, 2, 2)
    screen.fill()
  end
end

-- a pin: its head at x, y, the needle going down h px
local function pin(x, y, h, l)
  screen.level(lv(l * 0.55))
  screen.move(x + 0.5, y + 1)
  screen.line(x + 0.5, y + 1 + h)
  screen.stroke()
  screen.level(lv(l))
  screen.rect(x - 1, y - 1, 3, 2)
  screen.fill()
end
V.pin = pin

-- the tape measure: a pale strip with a tick a beat, a longer one and the
-- number a bar (from first); fill: how much of it is unrolled (0-1)
local function tape(x0, x1, y, bars, bpb, fill, l, first)
  fill = fill or 1
  l = l or 1
  first = first or 1
  local w = x1 - x0
  local xe = x0 + w * fill
  if xe - x0 < 1 then return end
  screen.level(lv(3 * l))
  screen.rect(x0, y, xe - x0, 8)
  screen.fill()
  screen.level(lv(9 * l))
  screen.rect(x0, y, xe - x0, 1)
  screen.fill()
  local nb = bars * bpb
  for k = 0, nb do
    local x = math.floor(x0 + k * w / nb + 0.5)
    if x <= xe and x < x1 then
      local bar = (k % bpb == 0)
      screen.level(0)
      screen.rect(x, y + 1, 1, bar and 4 or 2)
      screen.fill()
      if bar and k < nb and x + 7 <= xe then
        text(x + 2, y + 7, tostring(k // bpb + first), 0)
      end
    end
  end
end
V.tape = tape

function V.message(s)
  s = ascii(s)
  local a, b = s, nil
  if screen.text_extents(s) > 112 then
    -- two lines, parted at the space nearest the middle
    local at
    for i in s:gmatch("() ") do
      if not at or math.abs(i - #s / 2) < math.abs(at - #s / 2) then at = i end
    end
    if at then a, b = s:sub(1, at - 1), s:sub(at + 1) end
  end
  local w = math.min(124, math.max(screen.text_extents(a), b and screen.text_extents(b) or 0) + 12)
  local h = b and 24 or 15
  local x = math.floor(64 - w / 2)
  screen.level(0)
  screen.rect(x, 23, w, h)
  screen.fill()
  screen.level(8)
  screen.rect(x + 0.5, 23.5, w - 1, h - 1)
  screen.stroke()
  text(64, 33, a, 15, "c")
  if b then text(64, 42, b, 15, "c") end
end

-- ------------------------------------------------------------------------
-- the take

local TOP, BOT = 11, 51         -- the voice's band on the take page
local function pitch_y(m, center)
  return util.clamp(31 - (m - center) * 1.5, TOP, BOT)
end

local function draw_trace(tr, l, upto)
  if not tr then return end
  for x = 0, 127 do
    local c = tr.cols[x]
    if c and c.n > 0 and (not upto or x <= upto) then
      local y = pitch_y(c.sum / c.n, tr.center)
      screen.level(lv(l * (0.45 + 0.55 * util.clamp(c.amp * 6, 0, 1))))
      screen.rect(x, math.floor(y), 1, 2)
      screen.fill()
    end
  end
end

local function bar_lines(bars, bpb, l)
  for b = 1, bars - 1 do
    local x = math.floor(b * 128 / bars)
    screen.level(lv(l))
    for y = TOP, BOT, 3 do screen.rect(x, y, 1, 1) end
    screen.fill()
  end
end

-- a metronome: its pendulum swings once a beat
local function metronome(cx, by, frac, beat, l)
  screen.level(lv(3 * l))
  screen.move(cx - 9, by)
  screen.line(cx + 9, by)
  screen.line(cx + 4, by - 26)
  screen.line(cx - 4, by - 26)
  screen.close()
  screen.fill()
  local dir = (beat % 2 == 1) and 1 or -1
  local a = math.cos(frac * math.pi) * 0.5 * dir
  local px, py = cx, by - 4
  local ex, ey = px + math.sin(a) * 26, py - math.cos(a) * 26
  screen.level(lv(13 * l))
  screen.move(px, py)
  screen.line(ex, ey)
  screen.stroke()
  local wx, wy = px + math.sin(a) * 16, py - math.cos(a) * 16
  screen.rect(math.floor(wx - 2), math.floor(wy - 1), 4, 3)
  screen.fill()
end

local function header(r, l)
  text(1, 7, string.format("%d bpm  %d/4  %d bars", r.bpm, r.bpb, r.bars), l)
end

-- the source's little picture: a note sung, a microphone, keys
local function source_icon(kind, x, y, l)
  screen.level(lv(l))
  if kind == "demo" then
    screen.rect(x, y + 9, 4, 3)
    screen.rect(x + 3, y, 1, 10)
    screen.rect(x + 4, y + 1, 2, 1)
    screen.rect(x + 6, y + 2, 1, 2)
    screen.fill()
  elseif kind == "mic" then
    screen.rect(x + 1, y, 4, 7)
    screen.fill()
    screen.move(x - 0.5, y + 5)
    screen.line(x - 0.5, y + 8.5)
    screen.line(x + 6.5, y + 8.5)
    screen.line(x + 6.5, y + 5)
    screen.stroke()
    screen.rect(x + 3, y + 9, 1, 3)
    screen.rect(x + 1, y + 12, 5, 1)
    screen.fill()
  else
    screen.rect(x - 2.5, y + 3.5, 12, 8)
    screen.stroke()
    for k = 0, 2 do screen.rect(x - 1 + k * 4, y + 4, 2, 4) end
    screen.fill()
  end
end

local function rec_idle(r, now)
  header(r, 6)
  local bob = math.floor(math.sin(now * 3) * 1.5 + 0.5)
  source_icon(r.input, 10, 17 + bob, 8)
  source_icon(r.input, 112, 17 - bob, 8)
  -- the source
  if r.input == "demo" then
    text(64, 24, r.label, 12, "c")
    if r.tune then text(64, 34, r.tune .. ", " .. (r.voice or ""), 5, "c") end
  elseif r.input == "mic" then
    text(64, 22, r.label, 12, "c")
    -- a tuner: the note heard, its cents on a little scale
    screen.level(2)
    screen.rect(34, 30, 60, 1)
    screen.fill()
    screen.level(5)
    screen.rect(64, 27, 1, 7)
    screen.fill()
    if r.live then
      local x = 64 + util.clamp(r.live.cents, -50, 50) * 0.6
      screen.level(15)
      screen.rect(math.floor(x) - 1, 28, 3, 5)
      screen.fill()
      text(64, 42, r.live.name, 12, "c")
    else
      -- full at 40 dB out of the room
      local m = util.clamp(r.over and (r.over * 1.5) or (r.level * 300), 0, 60)
      screen.level(6)
      screen.rect(34, 36, m, 2)
      screen.fill()
    end
  else
    text(64, 24, r.label, 12, "c")
    if r.live then text(64, 34, "heard", 5, "c") end
  end
  local hint = (r.input == "demo") and "K3: the demo sings" or ((r.input == "mic") and "K3: sing after the clicks" or "K3: play after the clicks")
  local pulse = 10 + 5 * math.abs(math.sin(now * 2.2))
  text(64, 50, hint, pulse, "c")
  tape(0, 128, 55, r.bars, r.bpb, 1, 0.8)
end

local function rec_countin(r, now)
  header(r, 4)
  metronome(32, 49, r.frac, r.beat, 1)
  local digit = tostring(r.beat)
  local l = 15 - math.floor(r.frac * 8)
  Title.draw(digit, 74, 12, 4, function() return 0, 0, l end, true)
  -- the beats of the bar of clicks
  for k = 1, r.bpb do
    screen.level((k <= r.beat) and 12 or 2)
    screen.rect(60 + (k - 1) * 10, 46, 6, 2)
    screen.fill()
  end
  text(64, 61, r.input == "demo" and "she sings on the next one" or "sing on the next one", 10, "c")
end

local function rec_record(r, now)
  text(1, 7, string.format("bar %d/%d", r.bar, r.bars), 12)
  if r.tune then
    -- a long name loses its last words
    local s = ascii(r.tune)
    while screen.text_extents(s) > 60 and s:find(" ") do s = s:match("^(.*)%s%S+$") end
    text(112, 7, s, 4, "r")
  end
  -- the red light
  if math.floor(now * 3) % 3 ~= 0 then
    screen.level(15)
    screen.move(46 + 2, 4)
    screen.circle(46, 4, 2)
    screen.fill()
  end
  bar_lines(r.bars, r.bpb, 2)
  local px = math.floor(r.pos * 128)
  screen.level(2)
  screen.rect(px, TOP, 1, BOT - TOP + 2)
  screen.fill()
  draw_trace(r.trace, 13)
  -- the pen, at the voice
  local tr = r.trace
  if tr and tr.last and now - tr.last.at < 0.3 then
    local y = pitch_y(tr.last.m, tr.center)
    screen.level(15)
    screen.move(tr.last.x + 1, y)
    screen.line(tr.last.x + 6, y - 6)
    screen.stroke()
    screen.rect(tr.last.x, math.floor(y) - 1, 2, 3)
    screen.fill()
  end
  tape(0, 128, 55, r.bars, r.bpb, r.pos, 1)
end

-- the tailor at work: chalk marks on the tape, a pin in each note
local function rec_measure(r, now)
  local t = r.t
  text(1, 7, "measuring", 12)
  bar_lines(r.bars, r.bpb, 1)
  local fadet = util.clamp(1 - t / 1.3, 0.25, 1)
  draw_trace(r.trace, 10 * fadet)
  tape(0, 128, 55, r.bars, r.bpb, 1, 1)
  local center = r.trace and r.trace.center or 60
  for _, nt in ipairs(r.raw or {}) do
    local x0 = nt.on / r.total * 128
    local x1 = nt.off / r.total * 128
    local at = util.clamp(x0 / 128, 0, 1) * 0.8
    if t >= at then
      local a = t - at
      -- the chalk mark on the tape
      screen.level(15)
      screen.rect(math.floor(x0), 52, 1, 3 + math.min(3, a * 30))
      screen.fill()
      -- the note, and its pin falling in
      local y = math.floor(pitch_y(nt.pitch, center))
      screen.level(lv(math.min(12, a * 40)))
      screen.rect(math.floor(x0), y, math.max(1, math.floor(x1 - x0)), 2)
      screen.fill()
      local fall = util.clamp(1 - a / 0.15, 0, 1)
      pin(math.floor(x0) + 1, y - 4 - math.floor(fall * 8), 3, 15)
    end
  end
end

function V.record(r, now)
  if r.state == "countin" then rec_countin(r, now)
  elseif r.state == "record" then rec_record(r, now)
  elseif r.state == "measure" then rec_measure(r, now)
  elseif r.state == "analyse" then
    text(1, 7, "measuring", 12)
    draw_trace(r.trace, 8)
    local k = math.floor(now * 8) % 16
    tape(0, 128, 55, r.bars, r.bpb, 1, 1)
    screen.level(15)
    screen.rect(k * 8, 52, 1, 3)
    screen.fill()
  else rec_idle(r, now) end
end

-- ------------------------------------------------------------------------
-- the notes

local function card(c)
  -- a tailor's ticket on a string
  local x, y, w, h = 7, 11, 114, 44
  screen.level(0)
  screen.rect(x - 2, y - 2, w + 4, h + 4)
  screen.fill()
  screen.level(2)
  screen.rect(x, y, w, h)
  screen.fill()
  screen.level(9)
  screen.rect(x + 0.5, y + 0.5, w - 1, h - 1)
  screen.stroke()
  screen.level(0)
  screen.move(x + 7, y + 6)
  screen.circle(x + 6, y + 6, 1.5)
  screen.fill()
  screen.level(6)
  screen.move(x + 6, y + 6)
  screen.line(x - 2, y - 2)
  screen.stroke()
  text(x + 12, y + 9, c.key, 15)
  text(x + 12, y + 17, c.tempo .. ", " .. c.swing, 10)
  text(x + 12, y + 25, c.notes, 10)
  if c.tuning ~= "" then text(x + 12, y + 33, "sung " .. c.tuning, 10) end
  text(x + w - 4, y + h - 2, "E3: other chords", 5, "r")
end

function V.roll(R, now)
  if not R then
    text(64, 28, "no tune yet", 10, "c")
    text(64, 40, "E1: back, K3: a take", 5, "c")
    page_dots(2)
    return
  end
  local tpbar = R.bpb * 4
  local wt = 4 * tpbar
  local t0 = R.window * wt
  local ppt = 128 / wt
  local function tx(t) return (t - t0) * ppt end
  -- the pitch range
  local lo, hi = 999, -999
  for _, nt in ipairs(R.notes) do lo = math.min(lo, nt.note); hi = math.max(hi, nt.note) end
  local span = math.max(8, hi - lo + 2)
  local ps = math.min(3, 36 / span)
  local mid = (lo + hi) / 2
  local function ny(m) return math.floor(31 - (m - mid) * ps + 0.5) end
  -- each chord's span, every other one shaded
  local nsl = #R.names
  local shade = true
  for s = 1, nsl do
    local a = (s - 1) * R.st
    if a >= t0 and a < t0 + wt then
      if s == 1 or R.names[s] ~= R.names[s - 1] then shade = not shade end
      if shade then
        screen.level(1)
        screen.rect(math.floor(tx(a)), 10, math.floor(R.st * ppt + 0.5), 42)
        screen.fill()
      end
    elseif s == 1 or R.names[s] ~= R.names[s - 1] then
      shade = not shade
    end
  end
  -- bar lines
  for b = 0, 4 do
    local x = math.floor(b * tpbar * ppt)
    if x > 0 and x < 128 then
      screen.level(3)
      for y = 10, 51, 2 do screen.rect(x, y, 1, 1) end
      screen.fill()
    end
  end
  -- the chords
  for s = 1, nsl do
    local a = (s - 1) * R.st
    if a >= t0 and a < t0 + wt then
      local x = math.floor(tx(a))
      local w = math.floor(R.st * ppt + 0.5)
      local sel = s >= R.ca and s <= R.cb
      local first = s == 1 or R.names[s] ~= R.names[s - 1] or a == t0 or sel or (R.ca == s - 1 and R.cb < s)
      if sel then
        screen.level(10)
        screen.rect(x, 0, ((R.cb - R.ca + 1) * w) - 1, 9)
        screen.fill()
      end
      if first and (s == R.ca or not sel) then
        chord_text(x + 2, 7, R.names[s], sel and 0 or (R.pinned[s] and 15 or 9))
      elseif not sel then
        screen.level(3)
        screen.rect(x + 2, 4, 3, 1)
        screen.fill()
      end
      if R.pinned[s] then
        screen.level(sel and 0 or 15)
        screen.rect(x + w - 3, 1, 2, 2)
        screen.fill()
      end
    end
  end
  -- the notes, a pin in each
  for i, nt in ipairs(R.notes) do
    if nt.tick + nt.len > t0 and nt.tick < t0 + wt then
      local x = math.floor(tx(nt.tick))
      local w = math.max(1, math.floor(nt.len * ppt) - 1)
      local y = ny(nt.note)
      local cur = R.k1 and i == R.ncur
      local on = R.play and R.play >= nt.tick and R.play < nt.tick + nt.len
      local l = nt.chromatic and 7 or 11
      if on then l = 15 end
      screen.level(l)
      screen.rect(x, y, w, 2)
      screen.fill()
      if cur then
        screen.level(15)
        screen.rect(x - 1.5, y - 1.5, w + 3, 5)
        screen.stroke()
      end
      if x >= 0 then pin(x + 1, y - 4, 2, on and 15 or 7) end
    end
  end
  -- where it plays
  if R.play then
    local x = math.floor(tx(R.play))
    if x >= 0 and x < 128 then
      screen.level(6)
      screen.rect(x, 10, 1, 42)
      screen.fill()
    end
  end
  -- the tape, the bars of this window
  local bars = math.min(4, R.bars - R.window * 4)
  tape(0, math.floor(bars * tpbar * ppt), 55, bars, R.bpb, 1, 1, R.window * 4 + 1)
  if R.card then card(R.card) end
end

-- ------------------------------------------------------------------------
-- the suit

local CX = 26
local function poly(pts, mirror, close)
  for k, p in ipairs(pts) do
    local x = mirror and (2 * CX - p[1]) or p[1]
    if k == 1 then screen.move(x, p[2]) else screen.line(x, p[2]) end
  end
  if close then screen.close() end
end

-- a dashed line along the points: on px of thread, off px of air, the
-- pattern moving by phase
local function dashed(pts, mirror, on, off, l, phase)
  screen.level(lv(l))
  local acc = phase or 0
  for k = 1, #pts - 1 do
    local a, b = pts[k], pts[k + 1]
    local ax, bx = a[1], b[1]
    if mirror then ax, bx = 2 * CX - ax, 2 * CX - bx end
    local dx, dy = bx - ax, b[2] - a[2]
    local len = math.sqrt(dx * dx + dy * dy)
    local d = 0
    while d < len do
      local pos = (acc + d) % (on + off)
      if pos < on then
        screen.rect(math.floor(ax + dx * d / len), math.floor(a[2] + dy * d / len), 1, 1)
      end
      d = d + 1
    end
    acc = acc + len
  end
  screen.fill()
end

local FORM = { { CX - 4, 13 }, { CX - 16, 17 }, { CX - 18, 22 }, { CX - 16, 32 }, { CX - 12, 40 }, { CX - 14, 47 },
  { CX + 14, 47 }, { CX + 12, 40 }, { CX + 16, 32 }, { CX + 18, 22 }, { CX + 16, 17 }, { CX + 4, 13 } }
-- the jacket's left half (the right is its mirror), from the V of the
-- lapels round to the hem
local JACKET = { { CX, 30 }, { CX - 6, 13 }, { CX - 18, 17 }, { CX - 20, 23 }, { CX - 18, 33 }, { CX - 14, 41 },
  { CX - 16, 50 }, { CX, 51 } }
local LONG = { { CX, 30 }, { CX - 6, 13 }, { CX - 18, 17 }, { CX - 20, 23 }, { CX - 18, 33 }, { CX - 15, 41 },
  { CX - 19, 59 }, { CX, 59 } }
local LAPEL = { { CX - 6, 13 }, { CX - 10, 19 }, { CX - 7, 21 }, { CX, 30 } }
local SLEEVE = { { CX - 18, 17 }, { CX - 23, 21 }, { CX - 24, 38 }, { CX - 20, 42 }, { CX - 18, 33 }, { CX - 20, 23 } }
local TAIL = { { CX - 15, 47 }, { CX - 17, 60 }, { CX - 11, 60 }, { CX - 8, 50 } }

local function outline_of(long)
  local src = long and LONG or JACKET
  local out = {}
  for _, p in ipairs(src) do out[#out + 1] = p end
  for k = #src, 1, -1 do out[#out + 1] = { 2 * CX - src[k][1], src[k][2] } end
  return out
end

-- a point at fraction f along a closed outline
local function along(pts, f)
  local total = 0
  local lens = {}
  for k = 1, #pts - 1 do
    local dx, dy = pts[k + 1][1] - pts[k][1], pts[k + 1][2] - pts[k][2]
    lens[k] = math.sqrt(dx * dx + dy * dy)
    total = total + lens[k]
  end
  local d = (f % 1) * total
  for k = 1, #pts - 1 do
    if d <= lens[k] then
      local u = d / math.max(lens[k], 0.001)
      return pts[k][1] + (pts[k + 1][1] - pts[k][1]) * u, pts[k][2] + (pts[k + 1][2] - pts[k][2]) * u
    end
    d = d - lens[k]
  end
  return pts[#pts][1], pts[#pts][2]
end

local function dress_form(D, now)
  local style, lvl = D.style, D.has and D.level or 0
  local long = style == "chorale"
  -- the stand
  screen.level(4)
  screen.rect(CX - 1, 47, 2, 13)
  screen.fill()
  screen.rect(CX - 10, 60, 20, 2)
  screen.fill()
  -- the form
  screen.level(2)
  poly(FORM, false, true)
  screen.fill()
  screen.level(4)
  screen.rect(CX - 3, 9, 6, 4)
  screen.fill()
  screen.level(6)
  screen.rect(CX - 4, 7, 8, 2)
  screen.fill()
  local J = long and LONG or JACKET
  if lvl == 0 then
    -- only the chalk: what is still to be made
    dashed(outline_of(long), false, 2, 2, 6, 0)
    return
  end
  -- tails, behind
  if lvl >= 2 and (style == "waltz" or style == "orch") then
    screen.level(4)
    poly(TAIL, false, true); screen.fill()
    poly(TAIL, true, true); screen.fill()
  end
  if lvl >= 3 then
    screen.level(5)
    poly(SLEEVE, false, true); screen.fill()
    poly(SLEEVE, true, true); screen.fill()
    screen.level(9)
    screen.rect(CX - 24, 37, 4, 1); screen.rect(CX + 20, 37, 4, 1)
    screen.fill()
  end
  if lvl >= 2 then
    screen.level(lvl >= 3 and 6 or 4)
    poly(J, false, true); screen.fill()
    poly(J, true, true); screen.fill()
    -- the shirt in the V
    screen.level(11)
    screen.move(CX - 6, 13); screen.line(CX + 6, 13); screen.line(CX, 30); screen.close()
    screen.fill()
    screen.level(lvl >= 3 and 10 or 8)
    poly(LAPEL, false, true); screen.fill()
    poly(LAPEL, true, true); screen.fill()
  end
  if lvl == 1 then
    -- basted: white thread in long stitches along the chalk
    dashed(outline_of(long), false, 2, 2, 4, 0)
    dashed(J, false, 3, 3, 12, 0)
    dashed(J, true, 3, 3, 12, 0)
    dashed(LAPEL, false, 3, 3, 9, 0)
    dashed(LAPEL, true, 3, 3, 9, 0)
  end
  if lvl >= 3 then
    screen.level(14)
    screen.rect(CX - 1, 35, 2, 2)
    screen.rect(CX - 1, 42, 2, 2)
    if long then screen.rect(CX - 1, 49, 2, 2) end
    screen.fill()
  end
  if lvl >= 4 then
    -- the pockets, a handkerchief, the edge stitched
    screen.level(10)
    screen.rect(CX - 14, 43, 7, 1); screen.rect(CX + 7, 43, 7, 1)
    screen.fill()
    screen.level(14)
    screen.move(CX - 14, 22); screen.line(CX - 9, 22); screen.line(CX - 12, 19); screen.close()
    screen.fill()
    dashed(J, false, 1, 1, 10, 0)
    dashed(J, true, 1, 1, 10, 0)
  end
  -- the style's touch
  if style == "bossa" then
    -- a hat on the stand's knob
    screen.level(lvl >= 2 and 9 or 6)
    screen.rect(CX - 9, 5, 18, 2)
    screen.rect(CX - 5, 1, 10, 4)
    screen.fill()
    screen.level(lvl >= 2 and 2 or 1)
    screen.rect(CX - 5, 3, 10, 1)
    screen.fill()
  elseif style == "chorale" and lvl >= 2 then
    -- a high collar
    screen.level(12)
    screen.rect(CX - 4, 10, 8, 3)
    screen.fill()
  end
  if (style == "ballad" or style == "orch") and lvl >= 2 then
    screen.level(15)
    screen.move(CX - 4, 12); screen.line(CX - 4, 16); screen.line(CX, 14); screen.close(); screen.fill()
    screen.move(CX + 4, 12); screen.line(CX + 4, 16); screen.line(CX, 14); screen.close(); screen.fill()
  end
  -- the needle, stitching round while it plays
  if D.playing then
    local ol = outline_of(long)
    local f = now * 0.11
    local x, y = along(ol, f)
    local px, py = along(ol, f - 0.04)
    screen.level(7)
    screen.move(px, py)
    screen.line(x, y)
    screen.stroke()
    screen.level(15)
    screen.move(x, y)
    screen.line(x + 5, y - 5)
    screen.stroke()
    if D.mel_age and D.mel_age < 0.15 then
      local r = 2 + (0.15 - D.mel_age) * 20
      screen.level(15)
      screen.rect(math.floor(x + 5 - r), math.floor(y - 5), math.floor(2 * r), 1)
      screen.rect(math.floor(x + 5), math.floor(y - 5 - r), 1, math.floor(2 * r))
      screen.fill()
    end
  end
end

function V.dress(D, now)
  dress_form(D, now)
  local x0 = 58
  local name = D.name
  if x0 + screen.text_extents(name) > 114 then name = name:gsub("orchestra", "orch.") end
  text(x0, 7, name, 13)
  text(x0, 16, D.level_name, 6)
  -- the ensemble's four steps
  for k = 1, 4 do
    screen.level((k <= D.level) and 10 or 2)
    screen.rect(110 + (k - 1) * 4, 12, 3, 3)
    screen.fill()
  end
  if not D.has then
    text(x0, 34, "no tune yet", 10)
    text(x0, 44, "E1: the take", 5)
    return
  end
  -- the chord, big; the next one small
  if D.chord then
    local base = D.chord
    local s = (Title.cells(base) * 2 <= 46) and 2 or 1
    Title.draw(base, x0, 20, s, function() return 0, 0, 15 end, true)
    if D.next then
      chord_text(110, 34, D.next, 5)
      screen.level(4)
      screen.move(104, 31); screen.line(108, 31); screen.stroke()
    end
  end
  -- who plays: each part lights when it sounds
  local parts = D.parts or {}
  -- (side by side by their widths: "bass" and "str" ran together in
  -- columns)
  local x, y = x0, 45
  for _, p in ipairs(parts) do
    local w = screen.text_extents(ascii(p.label))
    if x > x0 and x + w > 128 then x, y = x0, y + 7 end
    local l = 3 + 12 * math.exp(-p.age / 0.18)
    if not D.playing then l = 5 end
    text(x, y, p.label, l)
    x = x + w + 6
  end
  -- the tape: how far the suit is sewn
  if D.playing or D.progress then
    tape(x0, 128, 56, D.bars or 4, 1, 1, 0.6)
    local f = D.progress or 0
    local x = math.floor(x0 + (128 - x0) * f)
    screen.level(15)
    screen.rect(x0, 55, x - x0, 1)
    screen.rect(math.min(127, x), 53, 1, 4)
    screen.fill()
    if D.intro then text(127, 36, "intro", 6, "r") end
  else
    text(x0, 62, "K3: play", 10 + 5 * math.abs(math.sin(now * 2.2)))
  end
end

-- ------------------------------------------------------------------------

function V.draw(d, now)
  screen.clear()
  screen.font_face(1)
  screen.font_size(8)
  screen.line_width(1)
  if d.page == 1 then
    V.record(d.rec, now)
    page_dots(1)
  elseif d.page == 2 then
    V.roll(d.roll, now)
  else
    V.dress(d.dress, now)
    page_dots(3)
  end
  if d.msg then V.message(d.msg) end
  screen.update()
end

return V
