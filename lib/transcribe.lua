-- the tailor's measurements: from the voice's pitch frames to a clean
-- melody.
--
--   segment(frames)      the notes sung: where each starts and ends, its
--                        pitch (the median of its steady part), how loud
--   tuning(notes)        how far the voice sits from the piano's tuning
--                        (cents), the duration-weighted median deviation
--   key(notes)           Krumhansl-Schmuckler: the duration profile of the
--                        pitch classes correlated with a major and a minor
--                        key profile, 24 keys; the profiles are Aarden's,
--                        counted in the Essen folksong collection (2003),
--                        which suit a lone melody better than the probe-
--                        tone ratings of Krumhansl & Kessler (1982)
--   snap(notes, key)     each note to the scale; a chromatic note kept only
--                        when it was sung clearly
--   quantize(notes)      onsets to eighths or sixteenths; the swing measured
--                        from pairs of eighths and kept for playback
--
-- Times are in seconds from the first bar until quantize, which gives
-- ticks (four a beat).

local X = {}

local function median(t)
  local n = #t
  if n == 0 then return nil end
  local c = {}
  for i = 1, n do c[i] = t[i] end
  table.sort(c)
  if n % 2 == 1 then return c[(n + 1) // 2] end
  return (c[n // 2] + c[n // 2 + 1]) / 2
end
X.median = median

local function to_midi(f) return 69 + 12 * math.log(f / 440, 2) end
X.to_midi = to_midi

local function med3(a, b, c)
  if a > b then a, b = b, a end
  if b > c then b = c end
  if a > b then return a end
  return b
end

-- ------------------------------------------------------------------------
-- notes from frames: { t, f, has, amp, room }, about a hundred a second;
-- o: { floor (the lowest level that is voice), gate (of the take's loud
-- level), room (from a microphone: by how much a frame's level must stand
-- out of the room's floor sent with it, as a ratio), yield }

function X.segment(frames, o)
  o = o or {}
  local yield = o.yield or function() end
  local n = #frames
  local notes = {}
  if n < 5 then return notes, 0 end
  -- the take's loud level: its 90th percentile
  local amps = {}
  for i = 1, n do amps[i] = frames[i].amp or 0 end
  table.sort(amps)
  local p90 = amps[math.max(1, math.floor(n * 0.9))] or 0
  local gate = math.max(o.floor or 0.003, (o.gate or 0.12) * p90)
  -- a quiet microphone's voice is under any fixed level, and its room's
  -- noise is under none: from a microphone a frame is voice where it stands
  -- out of the room
  local rk = o.room
  local v, m = {}, {}
  for i = 1, n do
    local fr = frames[i]
    v[i] = (fr.has or 0) > 0.5 and (fr.amp or 0) >= gate and (not rk or (fr.amp or 0) >= rk * (fr.room or 0))
      and (fr.f or 0) >= 65 and fr.f <= 2700
    m[i] = v[i] and to_midi(fr.f) or 0
  end
  -- octave slips: a frame an octave away from its neighbours' median is put back
  local fx = {}
  for i = 1, n do
    if v[i] then
      local w = {}
      for j = math.max(1, i - 6), math.min(n, i + 6) do
        if j ~= i and v[j] then w[#w + 1] = m[j] end
      end
      local x = m[i]
      if #w >= 3 then
        local md = median(w)
        if math.abs(x - 12 - md) < 1.3 then x = x - 12
        elseif math.abs(x + 12 - md) < 1.3 then x = x + 12 end
      end
      fx[i] = x
    end
    if i % 300 == 0 then yield() end
  end
  -- and a three-point median along the voiced runs
  local ms = {}
  for i = 1, n do
    if v[i] then
      local a = (i > 1 and v[i - 1]) and fx[i - 1] or fx[i]
      local c = (i < n and v[i + 1]) and fx[i + 1] or fx[i]
      ms[i] = med3(a, fx[i], c)
    end
  end
  yield()

  -- the notes: a voiced run starts one; inside a run, a new attack (the
  -- level falls well under the note's peak and rises again) or a pitch that
  -- moves away from the note's and stays there starts another
  local cur, gap, last_v = nil, 0, 0
  local function close(i1)
    if cur and i1 >= cur.i0 then
      cur.i1 = i1
      notes[#notes + 1] = cur
    end
    cur = nil
  end
  local function open(i, why)
    cur = { i0 = i, peak = frames[i].amp, dip = math.huge, dip_i = i, why = why }
  end
  for i = 1, n do
    if not v[i] then
      gap = gap + 1
      if cur and gap >= 3 then close(last_v) end
    else
      gap = 0
      if not cur then
        open(i, "start")
      else
        local a = frames[i].amp
        if cur.dip < 0.45 * cur.peak and a > 1.8 * cur.dip and a > 0.55 * cur.peak and cur.dip_i - cur.i0 >= 4 then
          local d = cur.dip_i
          close(d - 1)
          open(d, "attack")
          cur.peak = a
        else
          if a >= cur.peak then cur.peak = a; cur.dip = math.huge
          elseif a < cur.dip then cur.dip, cur.dip_i = a, i end
          if i - cur.i0 >= 9 and i + 4 <= n then
            local w = {}
            for j = math.max(cur.i0 + 6, i - 10), i - 1 do
              if v[j] then w[#w + 1] = ms[j] end
            end
            if #w >= 3 then
              local ref = median(w)
              local dir, ok, lo, hi = 0, true, math.huge, -math.huge
              for j = i, i + 4 do
                if not v[j] then ok = false; break end
                local dd = ms[j] - ref
                if math.abs(dd) < 0.65 then ok = false; break end
                local s = (dd > 0) and 1 or -1
                if dir == 0 then dir = s elseif s ~= dir then ok = false; break end
                lo = math.min(lo, ms[j]); hi = math.max(hi, ms[j])
              end
              if ok and hi - lo < 1.0 then
                close(i - 1)
                open(i, "pitch")
              end
            end
          end
        end
      end
      last_v = i
    end
    if i % 400 == 0 then yield() end
  end
  close(last_v)
  yield()

  -- each note: its pitch from its steady middle (not the scoop, not the
  -- fall), its start where the level rose
  local out = {}
  for _, nt in ipairs(notes) do
    local idx = {}
    for j = nt.i0, nt.i1 do if v[j] then idx[#idx + 1] = j end end
    if #idx >= 5 then
      local head = math.min(6, math.floor(#idx * 0.25))
      local tail = math.min(3, math.floor(#idx * 0.15))
      local w = {}
      for k = 1 + head, #idx - tail do w[#w + 1] = ms[idx[k]] end
      local pk = 0
      for j = nt.i0, nt.i1 do pk = math.max(pk, frames[j].amp) end
      local on = frames[nt.i0].t
      if nt.why == "start" then
        -- the voicing is found a little after the level rises
        for j = nt.i0 - 1, math.max(1, nt.i0 - 4), -1 do
          if v[j] or frames[j].amp < 0.3 * pk then break end
          on = frames[j].t
        end
      end
      local off = frames[nt.i1].t + 0.01
      if off - on >= 0.06 then
        out[#out + 1] = { on = on, off = off, pitch = median(w), amp = pk, why = nt.why, i0 = nt.i0, i1 = nt.i1 }
      end
    end
  end
  -- octave errors of the tracker that last a whole note (it locks on the
  -- second harmonic): each note as heard, an octave down or up, whichever
  -- makes the line smoothest -- a tune moves by steps, a tracker by
  -- octaves; down is the likelier mend
  if #out >= 2 then
    local SH, COST = { 0, -12, 12 }, { 0, 0.3, 0.6 }
    local D, B = { {} }, {}
    for st = 1, 3 do D[1][st] = COST[st] end
    for i = 2, #out do
      D[i], B[i] = {}, {}
      for st = 1, 3 do
        local best, from = math.huge, 1
        for r = 1, 3 do
          local c = D[i - 1][r] + math.abs((out[i].pitch + SH[st]) - (out[i - 1].pitch + SH[r])) / 12
          if c < best then best, from = c, r end
        end
        D[i][st], B[i][st] = best + COST[st], from
      end
    end
    local st = 1
    for r = 2, 3 do if D[#out][r] < D[#out][st] then st = r end end
    for i = #out, 1, -1 do
      out[i].pitch = out[i].pitch + SH[st]
      if i > 1 then st = B[i][st] end
    end
  end
  -- a voice that drops out for a moment is still the same note; so is a
  -- "change of pitch" that was only the tracker's octave. Not when the level
  -- fell away in the gap: that is the same note sung again
  local function fell(p, nt)
    local low = math.huge
    for j = p.i1 + 1, nt.i0 - 1 do low = math.min(low, frames[j].amp or 0) end
    return low < 0.25 * math.min(p.amp, nt.amp)
  end
  local merged = {}
  for _, nt in ipairs(out) do
    local p = merged[#merged]
    if p and ((nt.why == "start" and nt.on - p.off < 0.05) or (nt.why == "pitch" and nt.on - p.off < 0.03))
      and math.abs(nt.pitch - p.pitch) < 0.45 and not fell(p, nt) then
      p.off = nt.off
      p.i1 = nt.i1
      p.amp = math.max(p.amp, nt.amp)
    else
      merged[#merged + 1] = nt
    end
  end
  return merged, gate
end

-- ------------------------------------------------------------------------
-- the voice's tuning: the offset (cents) that brings the notes nearest to
-- the piano's semitones, each note weighed by its length

function X.tuning(notes)
  local best, bc = math.huge, 0
  for c = -50, 49 do
    local s = 0
    for _, nt in ipairs(notes) do
      local d = nt.pitch - c / 100
      local e = d - math.floor(d + 0.5)
      s = s + math.abs(e) * (nt.off - nt.on)
    end
    if s < best - 1e-9 then best, bc = s, c end
  end
  return bc
end

-- ------------------------------------------------------------------------
-- the key

local KK_MAJ = { 6.35, 2.23, 3.48, 2.33, 4.38, 4.09, 2.52, 5.19, 2.39, 3.66, 2.29, 2.88 }
local KK_MIN = { 6.33, 2.68, 3.52, 5.38, 2.60, 3.53, 2.54, 4.75, 3.98, 2.69, 3.34, 3.17 }
local KMAJ = { 17.7661, 0.145624, 14.9265, 0.160186, 19.8049, 11.3587, 0.291248, 22.062, 0.145624, 8.15494, 0.232998, 4.95122 }
local KMIN = { 18.2648, 0.737619, 14.0499, 16.8599, 0.702494, 14.4362, 0.702494, 18.6161, 4.56621, 1.93186, 7.37619, 1.75623 }

local function pearson(a, b)
  local n = #a
  local ma, mb = 0, 0
  for i = 1, n do ma = ma + a[i]; mb = mb + b[i] end
  ma, mb = ma / n, mb / n
  local sab, saa, sbb = 0, 0, 0
  for i = 1, n do
    local x, y = a[i] - ma, b[i] - mb
    sab = sab + x * y; saa = saa + x * x; sbb = sbb + y * y
  end
  if saa <= 0 or sbb <= 0 then return 0 end
  return sab / math.sqrt(saa * sbb)
end

-- notes: { note (whole), w (weight: length, and more on the strong beats) };
-- the first and the last notes count half again (a tune starts and ends
-- near home). A short tune often leaves the major key and its relative
-- minor in doubt (the same notes): the minor must then win clearly, as
-- most of the tunes one hums are in major.
local REL_MARGIN = 0.05
function X.key(notes)
  local h = {}
  for i = 1, 12 do h[i] = 0 end
  for i, nt in ipairs(notes) do
    local w = nt.w or 1
    if i == #notes then w = w * 1.5 end
    if i == 1 then w = w * 1.5 end
    local pc = math.floor(nt.note) % 12
    h[pc + 1] = h[pc + 1] + w
  end
  local best = { r = -2 }
  local all = {}
  for tonic = 0, 11 do
    for _, mode in ipairs({ "major", "minor" }) do
      local prof = (mode == "major") and KMAJ or KMIN
      local prof2 = (mode == "major") and KK_MAJ or KK_MIN
      local p, p2 = {}, {}
      for pc = 0, 11 do
        p[pc + 1] = prof[((pc - tonic) % 12) + 1]
        p2[pc + 1] = prof2[((pc - tonic) % 12) + 1]
      end
      local r = (pearson(h, p) + pearson(h, p2)) / 2
      all[#all + 1] = { tonic = tonic, mode = mode, r = r }
      if r > best.r then best = { tonic = tonic, mode = mode, r = r } end
    end
  end
  if best.mode == "minor" then
    local rel = (best.tonic + 3) % 12
    for _, k in ipairs(all) do
      if k.tonic == rel and k.mode == "major" and k.r > best.r - REL_MARGIN then
        best = { tonic = k.tonic, mode = "major", r = k.r }
        break
      end
    end
  end
  table.sort(all, function(a, b) return a.r > b.r end)
  best.second = all[2]
  best.all = all
  return best
end

-- ------------------------------------------------------------------------
-- to the scale

X.SCALE = {
  major = { [0] = true, [2] = true, [4] = true, [5] = true, [7] = true, [9] = true, [11] = true },
  -- minor: the natural scale and its raised seventh
  minor = { [0] = true, [2] = true, [3] = true, [5] = true, [7] = true, [8] = true, [10] = true, [11] = true },
}

function X.in_scale(note, tonic, mode)
  return X.SCALE[mode][(math.floor(note) - tonic) % 12] == true
end

-- policy: 1 a chromatic note kept when sung clearly, 2 all to the scale,
-- 3 as sung (nearest semitone)
function X.snap(notes, tonic, mode, policy)
  local sc = X.SCALE[mode] or X.SCALE.major
  local nchrom = 0
  for _, nt in ipairs(notes) do
    local p = nt.pitch
    local n = math.floor(p + 0.5)
    nt.chromatic = false
    if policy == 3 or sc[(n - tonic) % 12] then
      nt.note = n
    else
      local clear = math.abs(p - n) < 0.25 and (nt.off - nt.on) >= 0.18
      if policy == 1 and clear then
        nt.note = n
        nt.chromatic = true
      else
        local up, dn = sc[(n + 1 - tonic) % 12], sc[(n - 1 - tonic) % 12]
        if up and dn then nt.note = (p >= n) and (n + 1) or (n - 1)
        elseif up then nt.note = n + 1
        else nt.note = n - 1 end
      end
    end
    if nt.chromatic then nchrom = nchrom + 1 end
  end
  return nchrom
end

-- the scale step above (d = 1) or below (d = -1)
function X.step(note, d, tonic, mode)
  local n = note
  for _ = 1, 12 do
    n = n + d
    if X.in_scale(n, tonic, mode) then return n end
  end
  return note + d
end

-- ------------------------------------------------------------------------
-- the rhythm

-- notes: { on, off (s), note, amp }; o: { bd (s a beat), bpb, bars,
-- grid = "auto" | "8" | "16", lat (s, the input's lateness) }
function X.quantize(notes, o)
  local total = o.bpb * o.bars
  local list = {}
  for _, nt in ipairs(notes) do
    local on, off = (nt.on - (o.lat or 0)) / o.bd, (nt.off - (o.lat or 0)) / o.bd
    if on >= -0.45 and on < total - 0.15 then
      list[#list + 1] = { on = math.max(on, 0), off = math.min(off, total + 0.5), note = nt.note, amp = nt.amp or 0.5,
        src = nt }
    end
  end
  local res = {}
  for _, x in ipairs(list) do
    local r = x.on - math.floor(x.on + 0.5)
    if math.abs(r) < 0.2 then res[#res + 1] = r end
  end
  -- the voice's lateness, from the notes near a beat
  local late = (#res >= 3) and median(res) or 0
  late = math.min(math.max(late, -0.15), 0.15)
  for _, x in ipairs(list) do
    x.on = math.max(0, x.on - late)
    x.off = x.off - late
  end
  -- the swing, from pairs of eighths: a note on the beat, the next one
  -- inside that beat, and nothing else before the next beat
  local pos = {}
  for i = 2, #list do
    local a, b = list[i - 1], list[i]
    local ka = math.floor(a.on + 0.5)
    if math.abs(a.on - ka) < 0.15 then
      local f = b.on - ka
      if f > 0.38 and f < 0.82 and (i == #list or list[i + 1].on > ka + 0.85) then pos[#pos + 1] = f end
    end
  end
  local r = 0.5
  if #pos >= 2 then r = math.min(math.max(median(pos), 0.5), 0.75) end
  if o.swing_fixed then r = o.swing_fixed end
  local swung = (o.grid ~= "16") and r >= 0.56
  local pen16 = (o.grid == "8") and 9 or ((o.grid == "16") and 0 or 0.05)
  local C
  if swung then
    C = { { 0, 0, 0 }, { r / 2, 1, 0.12 }, { r, 2, 0 }, { (1 + r) / 2, 3, 0.12 }, { 1, 4, 0 } }
  else
    C = { { 0, 0, 0 }, { 0.25, 1, pen16 }, { 0.5, 2, 0 }, { 0.75, 3, pen16 }, { 1, 4, 0 } }
  end
  local function q(b)
    local k = math.floor(b)
    local f = b - k
    local best, bt = math.huge, 0
    for _, c in ipairs(C) do
      local e = math.abs(f - c[1]) + c[3]
      if e < best then best, bt = e, c[2] end
    end
    return k * 4 + bt
  end
  local T = total * 4
  local qs = {}
  for _, x in ipairs(list) do
    x.tick = q(x.on)
    x.tick_off = q(x.off)
    if x.tick < T then qs[#qs + 1] = x end
  end
  table.sort(qs, function(a, b) return a.tick < b.tick or (a.tick == b.tick and a.on < b.on) end)
  -- two notes on one tick: the stronger stays
  local kept = {}
  for _, x in ipairs(qs) do
    local p = kept[#kept]
    if p and p.tick == x.tick then
      if (x.off - x.on) * x.amp > (p.off - p.on) * p.amp then
        x.tick_off = math.max(x.tick_off, p.tick_off)
        kept[#kept] = x
      else
        p.tick_off = math.max(x.tick_off, p.tick_off)
      end
    else
      kept[#kept + 1] = x
    end
  end
  local top = 0
  for _, x in ipairs(kept) do top = math.max(top, x.amp) end
  local mel = {}
  for i, x in ipairs(kept) do
    local nx = kept[i + 1]
    local e = math.max(x.tick + 1, x.tick_off)
    if nx then
      if e > nx.tick then e = nx.tick end
      -- a breath is not a rest
      if nx.tick - e <= 2 then e = nx.tick end
    else
      e = math.min(e, T)
      if T - e <= 4 then e = T end
    end
    mel[#mel + 1] = { tick = x.tick, len = math.max(1, e - x.tick), note = x.note,
      vel = 0.55 + 0.45 * math.sqrt(x.amp / math.max(top, 1e-6)), chromatic = x.src.chromatic }
  end
  return { notes = mel, swing = swung and r or 0.5, measured = r, pairs = #pos, late = late }
end

return X
