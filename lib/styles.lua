-- the suit: the tune dressed in a style, by an ensemble from a solo
-- player to a small orchestra.
--
--   bossa nova       a nylon guitar (the thumb on one and three, the
--                    fingers on the bossa clave), brushes, cross-stick and a
--                    soft kick, a double bass
--   chorale          four voices on an organ, the tune on top: the alto,
--                    tenor and bass found by voice-leading (smooth motion,
--                    no parallel fifths or octaves, the third never left
--                    out, passing notes in the bass); a pedal, strings, a
--                    descant
--   waltz            an accordion's oom-pah-pah (in 4/4 a musette
--                    two-step), a guitar on the "pah", a bass
--   ballad           piano arpeggios, soft strings, a bass, brushes
--   small orchestra  harp arpeggios, strings, pizzicato bass, a woodwind
--                    countermelody, timpani
--
-- Levels: 1 the style's own instrument alone, the tune included; 2 a duo
-- (the tune on its instrument); 3 a band; 4 the orchestra.
--
-- arrange(ctx) gives score.bars[b] = { events } for b = 0 (an intro bar),
-- 1..bars (the tune) and bars + 1 (the last chord); each event:
-- { t (ticks in the bar, four a beat), i (instrument), n (midi), v (0-1),
--   d (beats), p (part), x, pan }

local A = {}

A.INST = { guitar = 0, harp = 1, piano = 2, organ = 3, accordion = 4, flute = 5, clarinet = 6, vibes = 7,
  violin = 8, strings = 9, upright = 10, brush = 11, rim = 12, kick = 13, timp = 14 }
A.SHORT = { guitar = "gtr", harp = "harp", piano = "pno", organ = "org", accordion = "acc", flute = "flt",
  clarinet = "clar", vibes = "vib", violin = "vln", strings = "str", upright = "bass", brush = "brsh",
  rim = "rim", kick = "kick", timp = "timp" }
A.STYLES = {
  { id = "bossa", name = "bossa nova", core = "guitar", mel = "flute" },
  { id = "chorale", name = "chorale", core = "organ", mel = "clarinet" },
  { id = "waltz", name = "waltz", name4 = "musette", core = "accordion", mel = "violin" },
  { id = "ballad", name = "ballad", core = "piano", mel = "vibes" },
  { id = "orch", name = "small orchestra", core = "harp", mel = "flute" },
}
A.LEVELS = { "solo", "duo", "band", "orchestra" }
A.MELODY = { "auto", "flute", "clarinet", "vibes", "violin", "accordion", "guitar", "piano" }
A.RANGE = { flute = { 60, 96 }, clarinet = { 50, 89 }, vibes = { 53, 89 }, violin = { 55, 98 },
  accordion = { 53, 89 }, guitar = { 47, 83 }, piano = { 48, 96 }, organ = { 48, 84 }, harp = { 48, 91 } }
A.PARTS = { "mel", "core", "bass", "drums", "pad", "counter", "timp" }

local MAJ = { [0] = true, [2] = true, [4] = true, [5] = true, [7] = true, [9] = true, [11] = true }
local MIN = { [0] = true, [2] = true, [3] = true, [5] = true, [7] = true, [8] = true, [10] = true, [11] = true }

function A.style_name(si, bpb)
  local s = A.STYLES[si]
  if bpb == 4 and s.name4 then return s.name4 end
  return s.name
end

function A.melody_inst(si, choice)
  local name = A.MELODY[choice or 1]
  if not name or name == "auto" then return A.STYLES[si].mel end
  return name
end

-- ------------------------------------------------------------------------
-- notes and voicings

-- the note of pitch class pc nearest to target, within lo..hi
local function near(pc, target, lo, hi)
  local t = math.floor(target + 0.5)
  local n = t + ((pc - t) % 12)
  if n - target > 6 then n = n - 12 end
  while lo and n < lo do n = n + 12 end
  while hi and n > hi do n = n - 12 end
  return n
end
A.near = near

local function stack(pcs, r, low, n)
  local out = { low }
  local k, last = r, low
  while #out < n do
    k = k % #pcs + 1
    local nt = last + ((pcs[k] - last) % 12)
    if nt == last then nt = nt + 12 end
    out[#out + 1] = nt
    last = nt
  end
  return out
end

-- n notes of a chord in close position, under top, the nearest to prev
-- (or around center)
local function voicing(ch, n, center, top, prev)
  local pcs = {}
  for k, t in ipairs(ch.tones) do pcs[k] = t end
  if n <= 3 and #pcs == 4 then table.remove(pcs, 3) end
  local best, bv = math.huge, nil
  for r = 1, #pcs do
    local base = center - 8
    local low0 = base + ((pcs[r] - base) % 12)
    for _, low in ipairs({ low0, low0 - 12 }) do
      local v = stack(pcs, r, low, n)
      local cost = 0
      if prev and #prev == #v then
        for k = 1, #v do cost = cost + math.abs(v[k] - prev[k]) end
      else
        local s = 0
        for k = 1, #v do s = s + v[k] end
        cost = math.abs(s / #v - center) * 2
      end
      if v[#v] > top then cost = cost + (v[#v] - top) * 3 end
      if v[1] < center - 14 then cost = cost + 20 end
      if cost < best then best, bv = cost, v end
    end
  end
  return bv
end
A.voicing = voicing

-- the alto, tenor and bass under a soprano: { b, t, a, s }
local function satb(ch, sop, prev)
  local pcs = ch.tones
  local npc = #pcs
  local function idx(m)
    local pc = m % 12
    for k = 1, npc do if pcs[k] == pc then return k end end
    return nil
  end
  local function list(lo, hi)
    local out = {}
    for m = lo, hi do if idx(m) then out[#out + 1] = m end end
    return out
  end
  local B, T, Al = list(40, 57), list(48, 67), list(55, 74)
  local si = idx(sop)
  local best, bv = math.huge, nil
  for pass = 1, 2 do
    local ceil = (pass == 1) and sop or 99
    for _, b in ipairs(B) do
      local bk = idx(b)
      local bc = (bk == 1) and 0 or ((bk == 2) and 2.5 or 6)
      for _, t in ipairs(T) do
        if t > b and t - b <= 19 then
          local tk = idx(t)
          for _, a in ipairs(Al) do
            if a > t and a - t <= 12 and a < ceil then
              local ak = idx(a)
              local c = bc
              local n1, n2, n3, n4 = 0, 0, 0, 0
              for _, k in ipairs({ bk, tk, ak, si or 0 }) do
                if k == 1 then n1 = n1 + 1 elseif k == 2 then n2 = n2 + 1 elseif k == 3 then n3 = n3 + 1 elseif k == 4 then n4 = n4 + 1 end
              end
              if n2 == 0 then c = c + 8 end
              if n2 > 1 then c = c + 2 end
              if n3 == 0 then c = c + 1.5 end
              if npc == 4 and n4 == 0 then c = c + 2 end
              if pass == 1 and sop - a > 12 then c = c + 4 end
              if prev then
                c = c + math.abs(b - prev[1]) * 0.35 + math.abs(t - prev[2]) * 0.6 + math.abs(a - prev[3]) * 0.6
                local now = { b, t, a, sop }
                for i = 1, 3 do
                  for j = i + 1, 4 do
                    local i1 = (now[j] - now[i]) % 12
                    local i0 = (prev[j] - prev[i]) % 12
                    if (i1 == 7 or i1 == 0) and i1 == i0 and now[i] ~= prev[i] and now[j] ~= prev[j] then c = c + 6 end
                  end
                end
              else
                c = c + math.abs(t - 55) * 0.1 + math.abs(a - 62) * 0.1 + math.abs(b - 48) * 0.1
              end
              if c < best then best, bv = c, { b, t, a, sop } end
            end
          end
        end
      end
    end
    if bv then break end
  end
  return bv or { near(ch.root, 48, 40, 57), near(pcs[2], 55, 48, 67), near(pcs[3] or pcs[1], 62, 55, 74), sop }
end
A.satb = satb

-- ------------------------------------------------------------------------

function A.arrange(ctx)
  local bpb, N, st = ctx.bpb, ctx.bars, ctx.st
  local tpbar = bpb * 4
  local T = N * tpbar
  local lvl = ctx.level
  local style = A.STYLES[ctx.style]
  local core = style.core
  local minst = (lvl == 1) and core or ctx.inst
  local scale = (ctx.mode == "minor") and MIN or MAJ
  local out = {}
  for b = 0, N + 1 do out[b] = {} end
  local parts = {}
  local function part(key, inst) if not parts[key] then parts[key] = inst; parts[#parts + 1] = key end end

  local function put(abs, inst, note, vel, dur, p, x, pan)
    if note and (note < 21 or note > 108) then return end
    local bar = math.floor(abs / tpbar) + 1
    if bar < 1 or bar > N then return end
    local e = out[bar]
    e[#e + 1] = { t = abs - (bar - 1) * tpbar, i = inst, n = note, v = vel, d = dur, p = p, x = x or 0, pan = pan or 0 }
    part(p, inst)
  end
  local function chord_at(abs) return ctx.chords[math.min(#ctx.chords, math.floor(abs / st) + 1)] end
  local function in_scale(m) return scale[(m - ctx.tonic) % 12] == true end
  local function step(m, d)
    local n = m
    for _ = 1, 12 do
      n = n + d
      if in_scale(n) then return n end
    end
    return m + d
  end

  -- the tune, an octave up or down to suit its instrument
  local lo, hi = 999, -999
  for _, nt in ipairs(ctx.mel) do lo = math.min(lo, nt.note); hi = math.max(hi, nt.note) end
  local rg = A.RANGE[minst] or { 48, 96 }
  local ms = 0
  if lo <= hi then
    while lo + ms < rg[1] and hi + ms + 12 <= rg[2] + 2 do ms = ms + 12 end
    while hi + ms > rg[2] and lo + ms - 12 >= rg[1] - 2 do ms = ms - 12 end
    -- the accompaniment stays under a tune that sits low
    while lo + ms < 57 and hi + ms + 12 <= rg[2] + 4 do ms = ms + 12 end
  end
  -- each slot: the tune's lowest note, its onsets
  local nslots = #ctx.chords
  local info = {}
  for s = 1, nslots do info[s] = { lo = 999, hi = -999, on = 0, held = 0 } end
  for _, nt in ipairs(ctx.mel) do
    local a, b = nt.tick, nt.tick + nt.len
    for s = math.floor(a / st) + 1, math.min(nslots, math.floor((b - 1) / st) + 1) do
      info[s].lo = math.min(info[s].lo, nt.note + ms)
      info[s].hi = math.max(info[s].hi, nt.note + ms)
      if a >= (s - 1) * st then info[s].on = info[s].on + 1 end
    end
  end
  local function top_at(abs, def)
    local s = math.min(nslots, math.floor(abs / st) + 1)
    if info[s].lo < 999 then return math.min(def, info[s].lo - 2) end
    return def
  end
  -- the note of the tune sounding at a tick
  local function sop_at(abs)
    for _, nt in ipairs(ctx.mel) do
      if nt.tick <= abs and nt.tick + nt.len > abs then return nt.note + ms end
    end
    local s = math.min(nslots, math.floor(abs / st) + 1)
    if info[s].lo < 999 then return info[s].lo end
    return nil
  end

  -- the tune
  local mvel = (lvl == 1) and 1.05 or 1
  local mx = (minst == "accordion") and 2 or 0
  local plucked = (minst == "guitar" or minst == "harp" or minst == "piano" or minst == "vibes")
  for _, nt in ipairs(ctx.mel) do
    local d = nt.len / 4
    put(nt.tick, minst, nt.note + ms, util.clamp(nt.vel * mvel, 0.1, 1.2), plucked and (d + 0.15) or (d * 0.96),
      "mel", mx, 0.05)
  end

  -- a countermelody: guide tones under the tune, moving where it rests
  -- (below the tune on the clarinet; above it on the flute when the tune is
  -- the clarinet's)
  local function counter(inst, vel)
    local above = inst == "flute"
    local prev = nil
    local targets = {}
    for s = 1, nslots do
      local ch = ctx.chords[s]
      local inf = info[s]
      local chi = math.min(79, (inf.lo < 999) and (inf.lo - 3) or 74)
      local clo = math.max(52, chi - 14)
      if above then
        clo = math.max(64, (inf.hi > -999) and (inf.hi + 3) or 74)
        chi = math.min(93, clo + 12)
      end
      local cand = { ch.tones[2], ch.tones[#ch.tones == 4 and 4 or 3] }
      local target, bd = nil, math.huge
      for _, pc in ipairs(cand) do
        local n = near(pc, prev or (clo + chi) / 2, clo, chi)
        local d = prev and math.abs(n - prev) or 0
        if d < bd then target, bd = n, d end
      end
      targets[s] = target
      prev = target
    end
    -- each guide tone on its slot's first beat; where the tune holds or
    -- rests, a step of the scale halfway leads on to the next one
    for s = 1, nslots do
      local t0 = (s - 1) * st
      local tg, nx = targets[s], targets[s + 1]
      if nx and info[s].on <= 1 and math.abs(nx - tg) >= 2 and st >= 8 then
        local half = st // 2
        put(t0, inst, tg, vel * 0.9, half / 4 * 0.95, "counter", 0, 0.35)
        put(t0 + half, inst, step(tg, (nx > tg) and 1 or -1), vel * 0.8, half / 4 * 0.95, "counter", 0, 0.35)
      else
        put(t0, inst, tg, vel * 0.85, st / 4 * 0.97, "counter", 0, 0.35)
      end
    end
  end
  local ww = (minst == "clarinet") and "flute" or "clarinet"

  -- a pad of strings, a chord a slot
  local function pad(vel, n)
    local prev = nil
    for s = 1, nslots do
      local t0 = (s - 1) * st
      local v = voicing(ctx.chords[s], n or 4, 60, top_at(t0, 76), prev)
      prev = v
      for k, nt in ipairs(v) do
        put(t0, "strings", nt, vel, st / 4 + 0.05, "pad", 0, ((k % 2 == 0) and 0.3 or -0.3))
      end
    end
  end

  -- the bass: a note a slot (or two), the root, the fifth when the chord stays
  local prevb = nil
  local function bassline(per_slot, x, vel, approach)
    for s = 1, nslots do
      local ch = ctx.chords[s]
      local t0 = (s - 1) * st
      -- while the chord holds, the bass goes root, fifth, root...
      local pc = ch.root
      if s > 1 and ctx.chords[s - 1].i == ch.i and prevb and prevb % 12 == ch.root then pc = (ch.root + 7) % 12 end
      local n = near(pc, prevb or 43, 36, 50)
      local len = st / 4 / per_slot
      put(t0, "upright", n, vel, len * 0.92, "bass", x)
      prevb = n
      if per_slot == 2 then
        local f = near((ch.root + 7) % 12, n, 36, 52)
        put(t0 + st / 2, "upright", f, vel * 0.9, len * 0.9, "bass", x)
        prevb = f
      end
      -- leading into the next chord from a semitone away
      local nx = ctx.chords[s + 1]
      if approach and nx and nx.root ~= ch.root and st >= 8 then
        local target = near(nx.root, prevb, 36, 50)
        local ap = target + ((prevb < target) and -1 or 1)
        put(t0 + st - 2, "upright", ap, vel * 0.8, 0.45, "bass", x)
      end
    end
  end

  local S = style.id
  if S == "bossa" then
    local prevv, pb = nil, nil
    for bar = 1, N do
      local b0 = (bar - 1) * tpbar
      local thumbs = (bpb == 4) and { 0, 8 } or { 0, 8 }
      for k, t in ipairs(thumbs) do
        local ch = chord_at(b0 + t)
        local pc = ch.root
        if k == 2 and chord_at(b0).i == ch.i then pc = (ch.root + 7) % 12 end
        local n = near(pc, pb or 45, 40, 52)
        pb = n
        put(b0 + t, "guitar", n, 0.6, (bpb == 4) and 1.8 or ((k == 1) and 1.8 or 0.9), "core", 0, -0.15)
      end
      local pat
      if bpb == 4 then pat = (bar % 2 == 1) and { 0, 6, 12 } or { 4, 10 } else pat = { 0, 6, 10 } end
      for _, t in ipairs(pat) do
        local ch = chord_at(b0 + t)
        local v = voicing(ch, 3, 59, top_at(b0 + t, 69), prevv)
        prevv = v
        for k, nt in ipairs(v) do put(b0 + t + (k - 1) * 0.03, "guitar", nt, 0.46 + 0.03 * k, 0.85, "core", 0, -0.15) end
      end
    end
    if lvl >= 3 then
      bassline((bpb == 4) and 1 or 1, 0, 0.78, true)
      for bar = 1, N do
        local b0 = (bar - 1) * tpbar
        for e = 0, tpbar - 2, 2 do
          put(b0 + e, "brush", 60, (e % 4 == 0) and 0.42 or 0.26, 0.3, "drums", 0, 0.2)
        end
        local pat
        if bpb == 4 then pat = (bar % 2 == 1) and { 0, 6, 12 } or { 4, 10 } else pat = { 6, 10 } end
        for _, t in ipairs(pat) do put(b0 + t, "rim", 60, 0.42, 0.2, "drums", 0, 0.1) end
        local kk = (bpb == 4) and { { 0, 0.5 }, { 6, 0.3 }, { 8, 0.5 }, { 14, 0.3 } } or { { 0, 0.5 }, { 10, 0.3 } }
        for _, x in ipairs(kk) do put(b0 + x[1], "kick", 36, x[2], 0.4, "drums") end
      end
    end
    if lvl >= 4 then
      pad(0.3, 4)
      counter(ww, 0.42)
    end
  elseif S == "chorale" then
    local prev = nil
    local voices = {}
    for s = 1, nslots do
      local t0 = (s - 1) * st
      local sop = sop_at(t0) or (prev and prev[4]) or 72
      local v = satb(ctx.chords[s], sop, prev)
      voices[s] = v
      prev = v
    end
    -- the inner voices held while they stay, the bass walking by step
    -- across a third
    local held = { {}, {}, {} }
    for s = 1, nslots do
      local t0 = (s - 1) * st
      for k = 1, 3 do
        local n = voices[s][k]
        local h = held[k]
        if h.n == n and h.e then
          h.e.d = h.e.d + st / 4
        else
          local bar = math.floor(t0 / tpbar) + 1
          put(t0, "organ", n, 0.62, st / 4, "core", 0, ({ -0.15, 0.1, 0.25 })[k])
          local list = out[bar]
          held[k] = { n = n, e = list[#list] }
        end
      end
      local nx = voices[s + 1]
      if nx then
        local b, bn = voices[s][1], nx[1]
        local d = bn - b
        if (math.abs(d) == 3 or math.abs(d) == 4) and st >= 8 and held[1].e then
          local pass = step(b, (d > 0) and 1 or -1)
          if pass ~= bn and pass ~= b then
            held[1].e.d = held[1].e.d - 1
            put(t0 + st - 4, "organ", pass, 0.55, 1, "core", 0, -0.15)
            held[1] = {}
          end
        end
      end
    end
    if lvl >= 3 then
      for s = 1, nslots do
        local t0 = (s - 1) * st
        local b = voices[s][1]
        put(t0, "organ", b, 0.55, st / 4, "bass", 1)
        put(t0, "strings", voices[s][2], 0.24, st / 4 + 0.05, "pad", 0, -0.3)
        put(t0, "strings", voices[s][3], 0.24, st / 4 + 0.05, "pad", 0, 0.3)
      end
    end
    if lvl >= 4 then
      -- a descant above the tune where it holds
      local dprev = nil
      local dinst = (minst == "violin") and "flute" or "violin"
      for s = 1, nslots do
        local t0 = (s - 1) * st
        local sop = voices[s][4]
        if info[s].on <= 2 then
          local best, bn = math.huge, nil
          for _, pc in ipairs(ctx.chords[s].tones) do
            for m = sop + 3, sop + 9 do
              if m % 12 == pc and m <= 96 then
                local c = dprev and math.abs(m - dprev) or math.abs(m - sop - 5)
                if c < best then best, bn = c, m end
              end
            end
          end
          if bn then
            put(t0, dinst, bn, 0.38, st / 4 * 0.96, "counter", 0, 0.35)
            dprev = bn
          end
        end
      end
      put(0, "timp", near(ctx.tonic, 45, 40, 52), 0.45, 1.5, "timp")
    end
  elseif S == "waltz" then
    local prevv, pv = nil, nil
    for bar = 1, N do
      local b0 = (bar - 1) * tpbar
      local ooms = (bpb == 3) and { 0 } or { 0, 8 }
      local pahs = (bpb == 3) and { 4, 8 } or { 4, 12 }
      for k, t in ipairs(ooms) do
        local ch = chord_at(b0 + t)
        local pc = ch.root
        local same = (bar > 1 and chord_at(b0 - 1).i == ch.i) or (k == 2 and chord_at(b0).i == ch.i)
        if same and ((bpb == 3 and bar % 2 == 0) or k == 2) then pc = (ch.root + 7) % 12 end
        local n = near(pc, pv or 45, 40, 52)
        pv = n
        put(b0 + t, "accordion", n, 0.62, 0.8, "core", 1, -0.1)
      end
      for _, t in ipairs(pahs) do
        local ch = chord_at(b0 + t)
        local v = voicing(ch, 3, 60, top_at(b0 + t, 69), prevv)
        prevv = v
        for _, nt in ipairs(v) do put(b0 + t, "accordion", nt, 0.48, 0.42, "core", 0, -0.1) end
      end
    end
    if lvl >= 3 then
      bassline(1, 0, 0.72, false)
      local pg = nil
      for bar = 1, N do
        local b0 = (bar - 1) * tpbar
        for _, t in ipairs((bpb == 3) and { 4, 8 } or { 4, 12 }) do
          local v = voicing(chord_at(b0 + t), 4, 57, top_at(b0 + t, 67), pg)
          pg = v
          for k, nt in ipairs(v) do put(b0 + t + (k - 1) * 0.025, "guitar", nt, 0.42, 0.28, "core", 1, 0.25) end
        end
      end
    end
    if lvl >= 4 then
      pad(0.22, 3)
      counter(ww, 0.4)
      for bar = 1, N do
        local b0 = (bar - 1) * tpbar
        put(b0, "brush", 60, 0.22, 0.6, "drums", 0, 0.2)
        for _, t in ipairs((bpb == 3) and { 4, 8 } or { 4, 12 }) do put(b0 + t, "brush", 60, 0.3, 0.2, "drums", 1, 0.2) end
      end
    end
  elseif S == "ballad" then
    local prevv = nil
    local lh = (bpb == 4) and { 0, 7, 12, 16, 19, 16, 12, 7 } or { 0, 7, 12, 16, 19, 16 }
    for s = 1, nslots do
      local ch = ctx.chords[s]
      local t0 = (s - 1) * st
      local root = near(ch.root, 43, 36, 48)
      local third = ch.tones[2] - ch.root
      local fifth = ch.tones[3] - ch.root
      -- the arpeggio runs on through the bar while the chord stays; a new
      -- chord starts it again from its root
      local cont = s > 1 and ctx.chords[s - 1].i == ch.i and (t0 % tpbar) ~= 0
      for k = 0, st // 2 - 1 do
        local ix = k + 1
        if cont then ix = ((t0 % tpbar) + k * 2) // 2 + 1 end
        local iv = lh[ix] or 12
        local n
        if iv == 0 then n = root
        elseif iv == 7 then n = root + (fifth % 12)
        elseif iv == 12 then n = root + 12
        elseif iv == 16 then n = root + 12 + (third % 12)
        else n = root + 12 + (fifth % 12) end
        put(t0 + k * 2, "piano", n, (k == 0) and 0.55 or 0.4, 1.6, "core", 0, -0.2)
      end
      local v = voicing(ch, 3, 64, top_at(t0, 72), prevv)
      prevv = v
      for k, nt in ipairs(v) do put(t0 + (k - 1) * 0.02, "piano", nt, 0.34, st / 4, "core", 0, -0.2) end
    end
    if lvl >= 3 then
      bassline(1, 0, 0.7, bpb == 4)
      pad((lvl >= 4) and 0.28 or 0.2, 4)
    end
    if lvl >= 4 then
      counter(ww, 0.38)
      for bar = 1, N do
        local b0 = (bar - 1) * tpbar
        for beat = 0, bpb - 1 do
          put(b0 + beat * 4, "brush", 60, 0.2, 0.9, "drums", 0, 0.2)
          if beat % 2 == 1 then put(b0 + beat * 4, "brush", 60, 0.28, 0.2, "drums", 1, 0.2) end
        end
      end
    end
  elseif S == "orch" then
    for s = 1, nslots do
      local ch = ctx.chords[s]
      local t0 = (s - 1) * st
      local root = near(ch.root, 45, 40, 52)
      local tones = {}
      local m = root
      local idx = 1
      local pcs = ch.tones
      while #tones < 7 do
        tones[#tones + 1] = m
        idx = idx % #pcs + 1
        local nt = m + ((pcs[idx] - m) % 12)
        if nt == m then nt = nt + 12 end
        if nt - m < 3 and #tones > 1 then
          idx = idx % #pcs + 1
          nt = m + ((pcs[idx] - m) % 12)
        end
        m = nt
      end
      local ntk = st // 2
      local cap = top_at(t0, 84)
      for k = 0, ntk - 1 do
        local j = (k < 4) and (k + 1) or (8 - k)
        if ntk == 6 then j = k + 1 end
        local n = tones[math.max(1, math.min(#tones, j))]
        while n > cap and n - 12 >= 40 do n = n - 12 end
        put(t0 + k * 2, "harp", n, (k == 0) and 0.55 or 0.42, 1.8, "core", 0, -0.3)
      end
    end
    if lvl >= 3 then
      for bar = 1, N do
        local b0 = (bar - 1) * tpbar
        for _, t in ipairs((bpb == 4) and { 0, 8 } or { 0 }) do
          local ch = chord_at(b0 + t)
          local pc = (t == 8 and chord_at(b0).i == ch.i) and ((ch.root + 7) % 12) or ch.root
          local n = near(pc, prevb or 43, 36, 50)
          prevb = n
          put(b0 + t, "upright", n, 0.7, 0.6, "bass", 1)
        end
      end
      pad(0.28, 4)
    end
    if lvl >= 4 then
      counter(ww, 0.42)
      put(0, "timp", near(ctx.tonic, 45, 40, 52), 0.5, 1, "timp")
      for bar = 5, N, 4 do
        local ch = chord_at((bar - 1) * tpbar)
        put((bar - 1) * tpbar, "timp", near(ch.root, 45, 40, 52), 0.38, 1, "timp")
      end
      -- a roll into the last bar
      local lc = chord_at(T - tpbar)
      put(T - tpbar, "timp", near(lc.root, 45, 40, 52), 0.45, bpb * 0.9, "timp", 1)
    end
  end

  -- the intro: the first bar's accompaniment alone
  for _, e in ipairs(out[1]) do
    if e.p ~= "mel" and e.p ~= "counter" and e.p ~= "timp" then
      local c = {}
      for k, v in pairs(e) do c[k] = v end
      out[0][#out[0] + 1] = c
    end
  end

  -- the last chord, held
  local home = ctx.home
  local fin = out[N + 1]
  local function last(inst, note, vel, dur, p, x, pan, t)
    fin[#fin + 1] = { t = t or 0, i = inst, n = note, v = vel, d = dur, p = p, x = x or 0, pan = pan or 0 }
  end
  local hold = bpb + 1
  local lastn = ctx.mel[#ctx.mel]
  local ends_late = lastn and (lastn.tick + lastn.len >= T - 4)
  if lastn and ends_late then
    local m = near(home.tones[1], lastn.note + ms, nil, nil)
    for _, pc in ipairs(home.tones) do
      local c = near(pc, lastn.note + ms, nil, nil)
      if math.abs(c - lastn.note - ms) < math.abs(m - lastn.note - ms) then m = c end
    end
    last(minst, m, 0.7, hold, "mel", mx, 0.05)
  end
  local hv = voicing(home, 4, 60, 74, nil)
  local hb = near(home.root, 43, 36, 50)
  if core == "guitar" then
    last("guitar", near(home.root, 45, 40, 52), 0.6, hold, "core", 0, -0.15)
    for k, nt in ipairs(hv) do last("guitar", nt, 0.5, hold, "core", 0, -0.15, 0.15 * k) end
  elseif core == "organ" then
    local v = satb(home, (lastn and (lastn.note + ms)) or 72, nil)
    for k = 1, 3 do last("organ", v[k], 0.6, hold, "core", 0, ({ -0.15, 0.1, 0.25 })[k]) end
  elseif core == "accordion" then
    last("accordion", near(home.root, 45, 40, 52), 0.6, hold, "core", 1, -0.1)
    for _, nt in ipairs(voicing(home, 3, 60, 69, nil)) do last("accordion", nt, 0.5, hold, "core", 0, -0.1) end
  elseif core == "piano" then
    last("piano", hb, 0.55, hold, "core", 0, -0.2)
    last("piano", hb + 7 + (((home.tones[3] - home.root) % 12) - 7), 0.4, hold, "core", 0, -0.2, 0.5)
    for k, nt in ipairs(hv) do last("piano", nt, 0.4, hold, "core", 0, -0.2, 1 + 0.06 * k) end
  elseif core == "harp" then
    local m = near(home.root, 45, 40, 52)
    local k = 0
    while m <= 86 do
      last("harp", m, 0.42 + 0.01 * k, hold, "core", 0, -0.3, k * 0.5)
      k = k + 1
      local best = m + 12
      for _, pc in ipairs(home.tones) do
        local c = m + ((pc - m) % 12)
        if c == m then c = c + 12 end
        if c < best then best = c end
      end
      m = best
    end
  end
  if parts.bass then
    if S == "chorale" then last("organ", near(home.root, 48, 40, 52), 0.55, hold, "bass", 1)
    else last("upright", hb, 0.72, hold, "bass", (S == "orch") and 1 or 0) end
  end
  if parts.pad then for k, nt in ipairs(hv) do last("strings", nt, 0.28, hold + 0.5, "pad", 0, (k % 2 == 0) and 0.3 or -0.3) end end
  if parts.timp then last("timp", near(home.root, 45, 40, 52), 0.5, bpb * 0.8, "timp", 1) end
  if parts.drums then
    if S == "bossa" then
      last("rim", 60, 0.4, 0.2, "drums", 0, 0.1)
      last("kick", 36, 0.5, 0.4, "drums")
    else
      last("brush", 60, 0.25, 1.2, "drums", 0, 0.2)
    end
  end

  table.sort(parts, function(a, b)
    local ia, ib = 0, 0
    for i, k in ipairs(A.PARTS) do if k == a then ia = i end; if k == b then ib = i end end
    return ia < ib
  end)
  for b = 0, N + 1 do table.sort(out[b], function(x, y) return x.t < y.t end) end
  return { bars = out, parts = parts, mel_inst = minst, mshift = ms }
end

return A
