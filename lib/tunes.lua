-- the demo singer's songbook: short tunes in the public domain (traditional,
-- or written before 1900), eight bars each, written in C. Each note:
-- { beat, length in beats, midi note }. The singer sings the first four
-- bars, or all eight, in a key that suits the voice.

local U = {}

local function bars(list, from, n, shift)
  -- the notes of bars from..from+n-1 again, shift beats later
  local out = {}
  for _, x in ipairs(list) do
    if x[1] >= from and x[1] < from + n then out[#out + 1] = { x[1] + shift, x[2], x[3] } end
  end
  return out
end

local function join(...)
  local out = {}
  for _, l in ipairs({ ... }) do
    for _, x in ipairs(l) do out[#out + 1] = x end
  end
  table.sort(out, function(a, b) return a[1] < b[1] end)
  return out
end

local frere = {
  { 0, 1, 60 }, { 1, 1, 62 }, { 2, 1, 64 }, { 3, 1, 60 },
  { 8, 1, 64 }, { 9, 1, 65 }, { 10, 2, 67 },
  { 16, 0.5, 67 }, { 16.5, 0.5, 69 }, { 17, 0.5, 67 }, { 17.5, 0.5, 65 }, { 18, 1, 64 }, { 19, 1, 60 },
  { 24, 1, 60 }, { 25, 1, 55 }, { 26, 2, 60 },
}
frere = join(frere, bars(frere, 0, 4, 4), bars(frere, 8, 4, 4), bars(frere, 16, 4, 4), bars(frere, 24, 4, 4))

-- the same canon in minor, as Mahler heard it (a funeral march, 1888)
local martin = {}
for i, x in ipairs(frere) do
  local m = x[3]
  if m == 64 then m = 63 elseif m == 69 then m = 68 end
  martin[i] = { x[1], x[2], m }
end

local clair = {
  { 0, 1, 60 }, { 1, 1, 60 }, { 2, 1, 60 }, { 3, 1, 62 },
  { 4, 2, 64 }, { 6, 2, 62 },
  { 8, 1, 60 }, { 9, 1, 64 }, { 10, 1, 62 }, { 11, 1, 62 },
  { 12, 4, 60 },
}
clair = join(clair, bars(clair, 0, 16, 16))

local ode = {
  { 0, 1, 64 }, { 1, 1, 64 }, { 2, 1, 65 }, { 3, 1, 67 },
  { 4, 1, 67 }, { 5, 1, 65 }, { 6, 1, 64 }, { 7, 1, 62 },
  { 8, 1, 60 }, { 9, 1, 60 }, { 10, 1, 62 }, { 11, 1, 64 },
  { 12, 1.5, 64 }, { 13.5, 0.5, 62 }, { 14, 2, 62 },
  { 28, 1.5, 62 }, { 29.5, 0.5, 60 }, { 30, 2, 60 },
}
ode = join(ode, bars(ode, 0, 12, 16))

local silent = {
  { 0, 1.5, 67 }, { 1.5, 0.5, 69 }, { 2, 1, 67 }, { 3, 3, 64 },
  { 6, 1.5, 67 }, { 7.5, 0.5, 69 }, { 8, 1, 67 }, { 9, 3, 64 },
  { 12, 2, 74 }, { 14, 1, 74 }, { 15, 3, 71 },
  { 18, 2, 72 }, { 20, 1, 72 }, { 21, 3, 67 },
}

local yankee = {
  { 0, 0.5, 60 }, { 0.5, 0.5, 60 }, { 1, 0.5, 62 }, { 1.5, 0.5, 64 }, { 2, 0.5, 60 }, { 2.5, 0.5, 64 }, { 3, 0.5, 62 }, { 3.5, 0.5, 55 },
  { 4, 0.5, 60 }, { 4.5, 0.5, 60 }, { 5, 0.5, 62 }, { 5.5, 0.5, 64 }, { 6, 1, 60 }, { 7, 1, 59 },
  { 8, 0.5, 60 }, { 8.5, 0.5, 60 }, { 9, 0.5, 62 }, { 9.5, 0.5, 64 }, { 10, 0.5, 65 }, { 10.5, 0.5, 64 }, { 11, 0.5, 62 }, { 11.5, 0.5, 60 },
  { 12, 0.5, 59 }, { 12.5, 0.5, 55 }, { 13, 0.5, 57 }, { 13.5, 0.5, 59 }, { 14, 1, 60 }, { 15, 1, 60 },
}
yankee = join(yankee, bars(yankee, 0, 16, 16))

-- swing: how the singer swings the eighths (0.5 straight)
U.LIST = {
  { id = "frere", name = "frère jacques", meter = 4, swing = 0.64, notes = frere },
  { id = "ode", name = "ode to joy", meter = 4, swing = 0.5, notes = ode },
  { id = "silent", name = "silent night", meter = 3, swing = 0.5, notes = silent },
  { id = "yankee", name = "yankee doodle", meter = 4, swing = 0.62, notes = yankee },
  { id = "clair", name = "au clair de la lune", meter = 4, swing = 0.5, notes = clair },
  { id = "martin", name = "bruder martin (minor)", meter = 4, swing = 0.5, notes = martin },
}
U.BY = {}
for i, t in ipairs(U.LIST) do U.BY[t.id] = t; t.index = i end

-- the notes of the first n bars
function U.take(tune, nbars)
  local out = {}
  local lim = nbars * tune.meter
  for _, x in ipairs(tune.notes) do
    if x[1] < lim - 1e-6 then out[#out + 1] = { x[1], math.min(x[2], lim - x[1]), x[3] } end
  end
  return out
end

-- a voice's performance of a tune: { beat, length, midi (float: as sung,
-- out of tune), vel, scoop (semitones from below) }. rnd: a generator.
-- kind: 0 la-la, 1 humming, 2 whistling
local CENTER = { [0] = 64, [1] = 57, [2] = 81 }
function U.perform(tune, nbars, kind, rnd, o)
  o = o or {}
  local notes = U.take(tune, nbars)
  local ps = {}
  for i, x in ipairs(notes) do ps[i] = x[3] end
  table.sort(ps)
  local med = ps[math.max(1, (#ps + 1) // 2)] or 60
  local shift = math.floor((CENTER[kind] or 64) - med + 0.5) + math.floor(rnd() * 5) - 2
  if o.shift then shift = o.shift end
  local detune = (0.15 + 0.25 * rnd()) * ((rnd() < 0.5) and -1 or 1)
  if o.detune then detune = o.detune end
  local sw = o.swing or tune.swing
  local legato = ({ [0] = 0.86, [1] = 0.93, [2] = 0.84 })[kind] or 0.88
  -- the second eighth of a beat comes late when the tune swings
  local ats = {}
  for i, x in ipairs(notes) do
    local b = x[1]
    local f = b - math.floor(b)
    ats[i] = (math.abs(f - 0.5) < 1e-6) and (math.floor(b) + sw) or b
  end
  local out = {}
  local prev = nil
  for i, x in ipairs(notes) do
    local b, len, m = x[1], x[2], x[3] + shift
    local at = ats[i]
    local nx = notes[i + 1]
    local ioi = nx and (ats[i + 1] - at) or len
    local dur = math.min(len, ioi) * legato
    -- a breath before a new phrase (after a long note)
    if len >= 2 then dur = dur * 0.9 end
    local cents = (rnd() + rnd() - 1) * 0.1
    if not nx or len >= 2 then cents = cents - 0.06 end
    local sc = 0
    local up = prev and (m - prev) or 0
    if up > 2 then sc = 0.7 + 0.4 * rnd() elseif rnd() < 0.4 then sc = 0.3 + 0.5 * rnd() end
    local downbeat = (b % tune.meter) == 0
    out[#out + 1] = { at, dur, m + detune + cents, (downbeat and 0.9 or 0.76) + (rnd() - 0.5) * 0.12, sc }
    prev = m
  end
  return out, shift, detune
end

return U
