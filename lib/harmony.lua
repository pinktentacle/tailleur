-- the chords under the tune, as MySong finds them (Simon, Morris & Basu,
-- "MySong: automatic accompaniment generation for vocal melodies", CHI
-- 2008): a hidden Markov model whose hidden states are chords, one a bar
-- or a half bar, whose observations are the melody's notes in that time,
-- weighed by how long they sound and whether they fall on the beat; the
-- best sequence by Viterbi. Here the chords are the key's own, the
-- dominant seventh and four secondary dominants (minor keys too), the
-- transitions plausible progressions (dominant to tonic, predominant to
-- dominant, a secondary dominant to its chord), and the last bar comes
-- home. Like MySong's "jazz factor", colour opens the door to the sevenths
-- and the secondary dominants.

local H = {}

local SHARP = { "C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B" }
local FLAT = { "C", "Db", "D", "Eb", "E", "F", "Gb", "G", "Ab", "A", "Bb", "B" }
local FLAT_MAJ = { [1] = true, [3] = true, [5] = true, [6] = true, [8] = true, [10] = true }
local FLAT_MIN = { [0] = true, [2] = true, [3] = true, [5] = true, [7] = true, [10] = true }

function H.pc_name(pc, tonic, mode)
  local flat = (mode == "minor") and FLAT_MIN[tonic] or FLAT_MAJ[tonic]
  return (flat and FLAT or SHARP)[(pc % 12) + 1]
end

function H.key_name(tonic, mode)
  return H.pc_name(tonic, tonic, mode) .. " " .. mode
end

-- fn: T tonic, S predominant, D dominant; to: a secondary dominant's chord
H.VOCAB = {
  major = {
    { id = "I", root = 0, q = "", tones = { 0, 4, 7 }, prior = 1.0, fn = "T" },
    { id = "ii", root = 2, q = "m", tones = { 0, 3, 7 }, prior = 0.55, fn = "S" },
    { id = "iii", root = 4, q = "m", tones = { 0, 3, 7 }, prior = 0.3, fn = "T" },
    { id = "IV", root = 5, q = "", tones = { 0, 4, 7 }, prior = 0.85, fn = "S" },
    { id = "V", root = 7, q = "", tones = { 0, 4, 7 }, prior = 0.8, fn = "D" },
    { id = "V7", root = 7, q = "7", tones = { 0, 4, 7, 10 }, prior = 0.55, fn = "D", seventh = true },
    { id = "vi", root = 9, q = "m", tones = { 0, 3, 7 }, prior = 0.6, fn = "T" },
    { id = "V/V", root = 2, q = "7", tones = { 0, 4, 7, 10 }, prior = 0.22, sec = true, to = 7, seventh = true },
    { id = "V/vi", root = 4, q = "7", tones = { 0, 4, 7, 10 }, prior = 0.18, sec = true, to = 9, seventh = true },
    { id = "V/IV", root = 0, q = "7", tones = { 0, 4, 7, 10 }, prior = 0.16, sec = true, to = 5, seventh = true },
    { id = "V/ii", root = 9, q = "7", tones = { 0, 4, 7, 10 }, prior = 0.14, sec = true, to = 2, seventh = true },
    { id = "iv", root = 5, q = "m", tones = { 0, 3, 7 }, prior = 0.1, fn = "S" },
  },
  minor = {
    { id = "i", root = 0, q = "m", tones = { 0, 3, 7 }, prior = 1.0, fn = "T" },
    { id = "ii°", root = 2, q = "°", tones = { 0, 3, 6 }, prior = 0.25, fn = "S" },
    { id = "III", root = 3, q = "", tones = { 0, 4, 7 }, prior = 0.5, fn = "T" },
    { id = "iv", root = 5, q = "m", tones = { 0, 3, 7 }, prior = 0.8, fn = "S" },
    { id = "v", root = 7, q = "m", tones = { 0, 3, 7 }, prior = 0.25, fn = "D" },
    { id = "V", root = 7, q = "", tones = { 0, 4, 7 }, prior = 0.7, fn = "D" },
    { id = "V7", root = 7, q = "7", tones = { 0, 4, 7, 10 }, prior = 0.55, fn = "D", seventh = true },
    { id = "VI", root = 8, q = "", tones = { 0, 4, 7 }, prior = 0.6, fn = "S" },
    { id = "VII", root = 10, q = "", tones = { 0, 4, 7 }, prior = 0.45, fn = "D" },
    { id = "V/III", root = 10, q = "7", tones = { 0, 4, 7, 10 }, prior = 0.18, sec = true, to = 3, seventh = true },
    { id = "V/iv", root = 0, q = "7", tones = { 0, 4, 7, 10 }, prior = 0.18, sec = true, to = 5, seventh = true },
    { id = "IV", root = 5, q = "", tones = { 0, 4, 7 }, prior = 0.1, fn = "S" },
  },
}
H.BY_ID = { major = {}, minor = {} }
for mode, list in pairs(H.VOCAB) do
  for i, c in ipairs(list) do H.BY_ID[mode][c.id] = i end
end

-- a chord of the vocabulary in a key: its root, its tones (pitch
-- classes), its name
function H.chord(tonic, mode, i)
  local c = H.VOCAB[mode][i]
  local root = (tonic + c.root) % 12
  local tones = {}
  for k, t in ipairs(c.tones) do tones[k] = (root + t) % 12 end
  return { i = i, id = c.id, root = root, rel = c.tones, tones = tones, q = c.q,
    name = H.pc_name(root, tonic, mode) .. c.q, seventh = c.seventh }
end

-- how well a pitch class (d semitones above the chord's root) sits on a chord
local function fit(c, d)
  for k, t in ipairs(c.tones) do
    if d == t then return (k <= 3) and 1.0 or 0.8 end
  end
  if d == 2 then return -0.2 end        -- a ninth
  if d == 9 then return -0.3 end        -- a sixth
  for _, t in ipairs(c.tones) do
    if (d - t) % 12 == 1 then return -0.9 end   -- a semitone above a chord tone: it rubs
  end
  return -0.6
end

local function trans(a, b, jazz)
  if a == b then return 0.6 end
  if a.sec then
    if b.root == a.to and not b.sec then return 1.3 end
    return -1.6
  end
  local s = 0
  if b.sec then
    s = -0.2 + 0.4 * jazz
  elseif a.fn == "D" then
    if b.fn == "T" then
      if b.root == 0 then s = a.seventh and 1.3 or 1.0 else s = 0.3 end
    elseif b.fn == "S" then s = -0.5
    else s = 0.1 end
  elseif a.fn == "S" then
    if b.fn == "D" then s = 0.7
    elseif b.fn == "T" then s = (b.root == 0) and 0.3 or -0.2
    else s = 0.2 end
  else
    if b.fn == "S" then s = 0.4 elseif b.fn == "D" then s = 0.3 else s = 0.1 end
  end
  if a.id == "vi" and (b.id == "ii" or b.id == "IV") then s = s + 0.2 end
  if a.id == "iii" and b.id == "vi" then s = s + 0.4 end
  if a.id == "V" and b.id == "V7" then s = 0.5 end
  if a.id == "V7" and b.id == "V" then s = -0.8 end
  if a.id == "VII" and b.id == "III" then s = 0.8 end
  if a.id == "VII" and b.id == "i" then s = 0.4 end
  if a.id == "VI" and (b.id == "VII" or b.id == "ii°") then s = s + 0.3 end
  return s
end
H.trans = trans

-- the slots: half bars in 4/4, bars in 3/4
function H.slots(bpb, bars)
  local st = (bpb == 4) and 8 or (bpb * 4)
  return math.floor(bars * bpb * 4 / st), st
end

-- emissions: E[s][c], the melody's fit to chord c in slot s
function H.emissions(mel, mode, n, st)
  local V = H.VOCAB[mode]
  local E = {}
  for s = 1, n do
    E[s] = {}
    for c = 1, #V do E[s][c] = 0 end
  end
  for _, nt in ipairs(mel.notes) do
    local a, b = nt.tick, nt.tick + nt.len
    for s = math.floor(a / st) + 1, math.min(n, math.floor((b - 1) / st) + 1) do
      local s0, s1 = (s - 1) * st, s * st
      local ov = (math.min(b, s1) - math.max(a, s0)) / 4
      if ov > 0 then
        local w = ov
        if a == s0 then w = w * 1.6
        elseif a > s0 and a % 4 == 0 then w = w * 1.2
        elseif a < s0 then w = w * 0.7 end
        for c = 1, #V do
          E[s][c] = E[s][c] + w * fit(V[c], (nt.note - mel.tonic - V[c].root) % 12)
        end
      end
    end
  end
  return E
end

local function prior_of(c, jazz)
  local p = c.prior
  if c.sec then p = p * (0.3 + 1.6 * jazz) end
  if c.seventh and not c.sec then p = p * (0.6 + 0.8 * jazz) end
  return math.log(math.max(p, 1e-3)) * 0.8
end

-- the best chords. o: { bpb, bars, per_bar = "auto" | 1 | 2, jazz (0-1),
-- pins = { [slot] = chord } }
function H.harmonize(mel, o)
  local mode = mel.mode
  local V = H.VOCAB[mode]
  local n, st = H.slots(o.bpb, o.bars)
  local per = (o.bpb == 4) and 2 or 1
  local E = H.emissions(mel, mode, n, st)
  local jazz = o.jazz or 0.3
  local P = {}
  for c = 1, #V do P[c] = prior_of(V[c], jazz) end
  local tonic = 1
  -- the last bar comes home: strongly if the tune ends on a note of the
  -- tonic chord, gently if not (a half cadence is the tune's own wish)
  local last = mel.notes[#mel.notes]
  local home = 2.5
  if last and fit(V[tonic], (last.note - mel.tonic) % 12) < 0.5 then home = 0.8 end
  -- (the last chord, not the whole last bar: in 4/4 a V on the bar's
  -- first half, I on its second, is the commonest ending of all)
  local function bonus(s, c)
    local b = 0
    if s == 1 and c == tonic then b = b + 0.8 end
    if s == n and c == tonic then b = b + home end
    if s == n - 1 and V[c].fn == "D" then b = b + 0.5 end
    return b
  end
  local NEG = -1e9
  local score, back = {}, {}
  for s = 1, n do
    score[s], back[s] = {}, {}
    local pin = o.pins and o.pins[s]
    local mid = (per == 2) and (s % 2 == 0)
    for c = 1, #V do
      local here = E[s][c] + P[c] + bonus(s, c)
      if pin and pin ~= c then here = NEG end
      if s == 1 then
        score[s][c] = here
      else
        local best, bp = NEG * 2, 1
        for p = 1, #V do
          local t = score[s - 1][p] + trans(V[p], V[c], jazz)
          if mid and p ~= c then
            if o.per_bar == 1 then t = NEG elseif o.per_bar ~= 2 then t = t - 0.9 end
          end
          if t > best then best, bp = t, p end
        end
        score[s][c] = best + here
        back[s][c] = bp
      end
    end
  end
  local bc, bs = 1, NEG * 4
  for c = 1, #V do if score[n][c] > bs then bs, bc = score[n][c], c end end
  local out = {}
  out[n] = bc
  for s = n, 2, -1 do out[s - 1] = back[s][out[s]] end
  return out, E, st, bs
end

-- the chords for slot s, the likeliest first
function H.ranked(E, s, mode, jazz)
  local V = H.VOCAB[mode]
  local list = {}
  for c = 1, #V do list[c] = { c = c, v = E[s][c] + prior_of(V[c], jazz or 0.3) } end
  table.sort(list, function(a, b) return a.v > b.v or (a.v == b.v and a.c < b.c) end)
  local out = {}
  for i, x in ipairs(list) do out[i] = x.c end
  return out
end

return H
