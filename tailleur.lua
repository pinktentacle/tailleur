-- tailleur
-- the tailor takes your tune's
-- measurements and makes it
-- a suit
--
-- hum, sing, whistle or play
-- 4 or 8 bars: tailleur writes
-- them down, finds the chords
-- and dresses the tune
--
-- E1 page  K2 play / stop
-- K1+K2 once / loop
--
-- record: K3 sing after a bar
--   of clicks
--   E2 tempo  E3 bars
--   K1+E2 meter  K1+E3 input
-- notes: E2 a chord, E3 another
--   K3 refit around yours
--   K1+K3 forget yours
--   K1+E2 a note, K1+E3 move it
--   hold K1: the measurements
-- dress: E2 style  E3 ensemble
--   K3 play  K1+E2 instrument
--   K1+E3 tempo  K1+K3 keep it
--
-- grid: the tune; bottom row:
--   styles, ensemble, record,
--   play, pages
--   (64 and 256: see README)

engine.name = "Tailleur"

local X = include("lib/transcribe")
local H = include("lib/harmony")
local A = include("lib/styles")
local U = include("lib/tunes")
local View = include("lib/view")
local Splash = include("lib/splash")
local splash_t0 = nil      -- the opening plays until splash_t0 + Splash.DUR, or a key

local function splashing()
  return splash_t0 ~= nil and util.time() < splash_t0 + Splash.DUR
end
local function skip_splash()
  if splashing() then splash_t0 = nil; return true end
  return false
end

local g = grid.connect()
-- the grid's keys across and down: 8 x 8, 16 x 8 or 16 x 16
local function grid_size()
  local c, r = g.cols or 0, g.rows or 0
  return c > 0 and math.min(c, 16) or 16, r > 0 and math.min(r, 16) or 8
end
local m_in

local DATA = _path.data .. "tailleur/"
local LOOK = 0.15          -- notes are planned this long ahead
local MEASURE_ANIM = 1.5   -- the tailor at work, after a take

-- ------------------------------------------------------------------------
-- state

local page = 1
local k1, k1_quiet = false, false
local msg, msg_until = nil, 0

local take = nil           -- the take being recorded
local last_take = nil      -- the last one (its frames: the measurements can be taken again)
local trace = nil          -- the voice as heard, column by column (the record page)
local measuring = nil      -- the tailor at work: { t0, raw, total }
local analysing = false

local song = nil           -- { notes (ticks), bpb, bars, tonic, mode, swing, ... }
local chords, pins = {}, {}
local E, st = nil, 8
local score = nil
local ccur, ncur = 1, 1
local card_until = 0

local play = nil           -- { T_next, next_b, shown_b, shown_T }
local lit = {}             -- lit[part] = when it last sounded
local tune_i = 0

local sync = { buf = {}, i = 0, off = nil }
local level, room, live = 0, 0, nil
local sent_listen, sent_mic = nil, nil

local function say(s, dur)
  msg = s
  msg_until = util.time() + (dur or 1.6)
end

-- a generator per seed (see tchak: the seed is mixed first)
local function rng_new(seed)
  local M = 2147483647
  local s = math.floor(math.abs(seed) * 7919 + 104729) % M
  for _ = 1, 3 do
    s = (s * 16807) % M
    local hi, lo = math.floor(s / 46341), s % 46341
    s = (hi * lo * 7 + s) % M
    if s == 0 then s = 1 end
  end
  return function()
    s = (s * 16807) % M
    return (s - 1) / (M - 1)
  end
end
local jit = rng_new(17)
local take_seed = 1

local function bpm() return params:get("tempo") end
local function meter() return (params:get("meter") == 2) and 3 or 4 end
local function nbars() return (params:get("bars") == 2) and 8 or 4 end
local function input() return ({ "mic", "midi", "demo" })[params:get("input")] end
local function hz(m) return 440 * 2 ^ ((m - 69) / 12) end

-- ------------------------------------------------------------------------
-- the dispatcher: notes wait for their moment on the script's clock

local queue = {}

local function sched(t, f)
  local i = #queue
  while i > 0 and queue[i].t > t do i = i - 1 end
  table.insert(queue, i + 1, { t = t, f = f })
end

local function dispatcher()
  while true do
    local e = queue[1]
    if not e then
      clock.sleep(0.004)
    else
      local w = e.t - util.time()
      if w > 0.0012 then
        clock.sleep(math.min(w - 0.0008, 0.02))
      else
        table.remove(queue, 1)
        local ok, err = pcall(e.f)
        if not ok then print("tailleur: " .. tostring(err)) end
      end
    end
  end
end

-- ------------------------------------------------------------------------
-- the ear

local function update_ear()
  local on = take ~= nil or (page == 1 and input() == "mic" and not play and not analysing and not measuring)
  local l = on and 1 or 0
  local m = (on and input() == "mic") and 1 or 0
  if l ~= sent_listen then sent_listen = l; engine.listen(l) end
  if m ~= sent_mic then sent_mic = m; engine.mic(m) end
end

local function srv_to_lua(t)
  if sync.off then return t + sync.off end
  return util.time() - 0.03
end

local function on_lv(t, a, r)
  local o = util.time() - t
  sync.i = sync.i % 40 + 1
  sync.buf[sync.i] = o
  local m = math.huge
  for _, x in pairs(sync.buf) do if x < m then m = x end end
  if sync.off and o < sync.off - 1 then sync.buf = { o }; sync.i = 1; m = o end
  sync.off = m
  level = a or 0
  room = r or 0
end

-- the voice from a microphone: a level that stands 6 dB out of the room's
-- floor (the engine follows it and sends it with each frame), and not
-- under -74 dBFS, where the ear cannot lift a voice to Pitch's threshold.
-- A fixed level would leave a phone's microphone (no gain control of its
-- own) unheard, or hear a studio's room.
local ROOM_K, MIC_FLOOR = 2, 0.0002
local function stands(amp, rm)
  return amp >= math.max(MIC_FLOOR, ROOM_K * (rm or 0))
end

-- the trace: each column of the record page keeps the pitches heard there
local function trace_new(tk)
  return { cols = {}, hist = {}, nh = 0, center = tk.center or 60, total = tk.bars * tk.bpb * tk.bd, last = nil }
end

local function trace_add(tk, t, m, amp)
  local tr = trace
  if not tr then return end
  local x = math.floor(t / tr.total * 128)
  if x < 0 or x > 127 then return end
  local c = tr.cols[x]
  if not c then c = { sum = 0, n = 0, amp = 0 }; tr.cols[x] = c end
  c.sum = c.sum + m
  c.n = c.n + 1
  c.amp = math.max(c.amp, amp)
  tr.last = { x = x, m = m, at = util.time() }
  -- the middle of the voice, from a histogram of what it sang
  local k = math.floor(m + 0.5)
  tr.hist[k] = (tr.hist[k] or 0) + 1
  tr.nh = tr.nh + 1
  if tr.nh % 20 == 0 then
    local half, acc = tr.nh / 2, 0
    for n = 20, 110 do
      acc = acc + (tr.hist[n] or 0)
      if acc >= half then tr.center = n; break end
    end
  end
end

local function on_pitch(a)
  local t, f, has, amp, rm = a[1], a[2], a[3], a[4], a[5] or 0
  if not (t and f and has and amp) then return end
  local tl = srv_to_lua(t)
  -- (the tuner, from a microphone, names only a voice that stands out)
  live = { f = f, has = (input() ~= "mic" or stands(amp, rm)) and has or 0, amp = amp, at = util.time() }
  local tk = take
  if tk and tk.input ~= "midi" and tl >= tk.T0 - 0.5 * tk.bd and tl <= tk.T_end + 0.2 then
    local fr = { t = tl - tk.T0, f = f, has = has, amp = amp, room = rm }
    tk.frames[#tk.frames + 1] = fr
    local loud = amp > 0.004
    if tk.input == "mic" then loud = stands(amp, rm) end
    if has > 0.5 and f > 60 and loud then trace_add(tk, fr.t, X.to_midi(f), amp) end
  end
end

local function osc_in(path, args)
  if path == "/tailleur/pitch" then on_pitch(args)
  elseif path == "/tailleur/lv" then on_lv(args[1], args[2], args[3]) end
end

-- ------------------------------------------------------------------------
-- the song: chords, the arrangement

local function jazz() return params:get("jazz") / 100 end
local function per_bar() return ({ "auto", 1, 2 })[params:get("per_bar")] end

local function mel_obj() return { notes = song.notes, tonic = song.tonic, mode = song.mode } end

local function harmonize()
  if not song then return end
  local n
  n, st = H.slots(song.bpb, song.bars)
  local clean = {}
  for s, c in pairs(pins) do if s >= 1 and s <= n then clean[s] = c end end
  pins = clean
  chords, E, st = H.harmonize(mel_obj(), { bpb = song.bpb, bars = song.bars, per_bar = per_bar(), jazz = jazz(), pins = pins })
  ccur = util.clamp(ccur, 1, #chords)
end

local function chord_objs()
  local out = {}
  for s, c in ipairs(chords) do out[s] = H.chord(song.tonic, song.mode, c) end
  return out
end

local function rebuild()
  if not song or #chords == 0 then score = nil; return end
  score = A.arrange({
    mel = song.notes, chords = chord_objs(), st = st, bpb = song.bpb, bars = song.bars,
    tonic = song.tonic, mode = song.mode, style = params:get("style"), level = params:get("level"),
    inst = A.melody_inst(params:get("style"), params:get("melody")), home = H.chord(song.tonic, song.mode, 1),
  })
end

-- ------------------------------------------------------------------------
-- sounding

local PART_GAIN = { mel = 1.0, core = 0.8, bass = 0.85, drums = 0.7, pad = 0.55, counter = 0.6, timp = 0.7 }
local PART_MIX = { mel = "mix_mel", core = "mix_core", bass = "mix_bass", drums = "mix_drums", pad = "mix_pad",
  counter = "mix_counter", timp = "mix_drums" }
local SEND = { guitar = 0.18, harp = 0.3, piano = 0.22, organ = 0.4, accordion = 0.15, flute = 0.25, clarinet = 0.22,
  vibes = 0.3, violin = 0.3, strings = 0.45, upright = 0.08, brush = 0.12, rim = 0.1, kick = 0.04, timp = 0.35 }

-- the instruments brought to one loudness: a line at velocity 0.8 measured
-- alone (RMS, held notes for the bowed and blown ones, quarters for the
-- struck and plucked ones, which are set a little under)
local INST_GAIN = { flute = 0.66, clarinet = 0.58, violin = 2.8, accordion = 2.7, organ = 0.75, strings = 2.0,
  vibes = 0.65, guitar = 1.6, piano = 0.9, harp = 2.0, upright = 1.4, timp = 0.7 }
-- and each style to one level (measured on the four ensembles: bossa, chorale,
-- waltz, ballad, small orchestra), RMS 0.065 to 0.11 with the default mix
local STYLE_TRIM = { 1.2, 0.63, 0.82, 1.3, 1.15 }
-- and the tune a little over its accompaniment where the style's texture is
-- thick (the organ's four voices, the ballad's piano and strings)
local MEL_LIFT = { 1, 1.4, 1, 1.25, 1.2 }

local function note_now(inst, m, vel, dur, part, x, pan)
  local db = params:get(PART_MIX[part] or "mix_core")
  if db <= -30 then return end
  local st = params:get("style")
  local amp = (PART_GAIN[part] or 0.8) * (INST_GAIN[inst] or 1) * (STYLE_TRIM[st] or 1) * 10 ^ (db / 20)
  if part == "mel" then amp = amp * (MEL_LIFT[st] or 1) end
  if inst == "vibes" then x = 0.35 end
  local w = params:get("width") / 100
  engine.note(A.INST[inst], hz(m), util.clamp(vel, 0.05, 1.3), math.max(0.02, dur), amp,
    util.clamp((pan or 0) * w, -1, 1), SEND[inst] or 0.2, x or 0)
  lit[part] = util.time()
end

local function click_now(vel, accent)
  engine.click(vel, accent)
end

local function bar_secs() return (song and song.bpb or meter()) * 60 / bpm() end

local function swing_r()
  local m = params:get("swing")
  if m == 1 then return song and song.swing or 0.5 end
  return ({ 0.5, 0.5, 0.58, 0.667 })[m]
end

-- a tick (four a beat) to beats, the off-beat eighths swung
local function tick_beats(t)
  local r = swing_r()
  local b = math.floor(t / 4)
  local q = t - b * 4
  if q <= 2 then return b + q / 2 * r end
  return b + r + (q - 2) / 2 * (1 - r)
end

local function plan_bar(b, T)
  local bd = 60 / bpm()
  local hum = params:get("human") / 100
  for _, e in ipairs(score.bars[b] or {}) do
    local t = T + tick_beats(e.t) * bd
    if e.p ~= "mel" then t = t + (jit() - 0.5) * 0.014 * hum end
    local vel = e.v * (1 + (jit() - 0.5) * 0.16 * hum)
    sched(t, function() note_now(e.i, e.n, vel, e.d * bd, e.p, e.x, e.pan) end)
  end
  sched(T, function()
    if play then play.shown_b, play.shown_T = b, T end
  end)
end

local function next_bar(b)
  local N = song.bars
  if b == 0 then return 1 end
  if b < N then return b + 1 end
  if b == N then return (params:get("repeat") == 2) and 1 or (N + 1) end
  return nil
end

local function start_play()
  if not score or take or analysing then return end
  queue = {}
  play = { T_next = util.time() + 0.08, next_b = (params:get("intro") == 2) and 0 or 1 }
  update_ear()
end

local function stop_play()
  if not play then return end
  play = nil
  queue = {}
  engine.hush()
  update_ear()
end

local function conductor()
  while true do
    if play and score and song then
      local now = util.time()
      while play and play.T_next and play.T_next < now + LOOK do
        local b = play.next_b
        if not b then
          -- the last chord rings, then the end
          local p = play
          local t_end = play.T_next + 1.6
          play.T_next = nil
          sched(t_end, function() if play == p then play = nil; update_ear() end end)
          break
        end
        plan_bar(b, play.T_next)
        play.T_next = play.T_next + bar_secs()
        play.next_b = next_bar(b)
      end
    end
    clock.sleep(0.01)
  end
end

-- where the playing is: the tick in the tune (nil in the intro or the end)
local function play_tick()
  if not (play and play.shown_b and song) then return nil, nil end
  local b = play.shown_b
  local f = util.clamp((util.time() - play.shown_T) / bar_secs(), 0, 0.999)
  if b < 1 or b > song.bars then return nil, b end
  return ((b - 1) + f) * song.bpb * 4, b
end

-- ------------------------------------------------------------------------
-- listening to a note or a chord, stopped

local last_aud = 0
local function audition_chord(s)
  if play or take or not song then return end
  local now = util.time()
  if now - last_aud < 0.1 then return end
  last_aud = now
  local ch = H.chord(song.tonic, song.mode, chords[s])
  local core = A.STYLES[params:get("style")].core
  local inst = (core == "harp" or core == "guitar") and core or "piano"
  note_now(inst, A.near(ch.root, 43, 36, 50), 0.6, 1.2, "core", 0, -0.1)
  for k, m in ipairs(A.voicing(ch, 3, 60, 72, nil)) do
    sched(now + 0.02 * k, function() note_now(inst, m, 0.5, 1.2, "core", 0, -0.1) end)
  end
end

local function audition_note(nt)
  if play or take or not song then return end
  local now = util.time()
  if now - last_aud < 0.06 then return end
  last_aud = now
  local inst = A.melody_inst(params:get("style"), params:get("melody"))
  local m = nt.note + ((score and score.mshift) or 0)
  note_now(inst, m, 0.75, 0.45, "mel", (inst == "accordion") and 2 or 0, 0)
end

-- ------------------------------------------------------------------------
-- the measurements: frames (or MIDI notes) to a melody

local function latency() return (take and take.input == "mic" or (last_take and last_take.input == "mic")) and params:get("latency") / 1000 or 0 end

local function analyse(tk, quiet)
  analysing = true
  local yield = function() clock.sleep(0) end
  local raw, tuning = {}, 0
  if tk.input == "midi" then
    for _, x in ipairs(tk.midi) do
      raw[#raw + 1] = { on = x.on, off = x.off, pitch = x.note, note = x.note, amp = x.amp }
    end
    table.sort(raw, function(a, b) return a.on < b.on end)
  else
    -- the network may swap two frames
    table.sort(tk.frames, function(a, b) return a.t < b.t end)
    yield()
    if tk.input == "mic" then
      raw = X.segment(tk.frames, { yield = yield, floor = MIC_FLOOR, room = ROOM_K })
    else
      raw = X.segment(tk.frames, { yield = yield })
    end
    yield()
    tuning = X.tuning(raw)
    for _, nt in ipairs(raw) do nt.pitch = nt.pitch - tuning / 100 end
  end
  if #raw < 2 then
    analysing = false
    -- nothing pitched stood out of the room: the microphone heard no voice
    local heard = 0
    if tk.input == "mic" then
      for _, fr in ipairs(tk.frames) do
        if fr.has > 0.5 and stands(fr.amp, fr.room) then heard = heard + 1 end
      end
    end
    say((tk.input == "mic" and heard < 5) and "heard nothing: is the mic on?" or "too few notes heard", 2.5)
    update_ear()
    return
  end
  -- each note weighs its length, more on a bar's first beat, less off the beat
  local kin = {}
  local lat0 = (tk.input == "mic") and (params:get("latency") / 1000) or 0
  for i, nt in ipairs(raw) do
    local b = (nt.on - lat0) / tk.bd
    local rb = math.floor(b + 0.5)
    local m = 0.85
    if math.abs(b - rb) < 0.15 then m = (rb % tk.bpb == 0) and 1.6 or 1.15 end
    kin[i] = { note = math.floor(nt.pitch + 0.5), w = (nt.off - nt.on) * m }
  end
  local key = X.key(kin)
  local tonic, mode = key.tonic, key.mode
  local fk = (params:get("key") > 1) and (params:get("key") - 2) or nil
  local fm = (params:get("mode") > 1) and ((params:get("mode") == 2) and "major" or "minor") or nil
  if fk then tonic = fk end
  if fm then mode = fm end
  local cands = {}
  for _, c in ipairs(key.all) do
    if c.r >= key.all[1].r - 0.2 and (not fk or c.tonic == fk) and (not fm or c.mode == fm) then cands[#cands + 1] = c end
  end
  yield()
  local nchrom = 0
  if tk.input == "midi" then
    for _, nt in ipairs(raw) do nt.note = math.floor(nt.pitch + 0.5) end
  else
    nchrom = X.snap(raw, tonic, mode, params:get("snap"))
  end
  local lat = (tk.input == "mic") and (params:get("latency") / 1000) or 0
  local qo = { bd = tk.bd, bpb = tk.bpb, bars = tk.bars, grid = ({ "auto", "8", "16" })[params:get("grid")], lat = lat }
  local q = X.quantize(raw, qo)
  yield()
  -- a short tune often leaves its key in doubt (Silent Night's first bars
  -- never sing the tonic): of the likeliest keys, the one under which the
  -- tune's best chords fit best, major a little favoured
  if #cands > 1 and #q.notes >= 2 then
    local bt, bm, bv = tonic, mode, -math.huge
    for _, c in ipairs(cands) do
      local ch, _, _, vit = H.harmonize({ notes = q.notes, tonic = c.tonic, mode = c.mode },
        { bpb = tk.bpb, bars = tk.bars, per_bar = per_bar(), jazz = jazz() })
      local v = vit / #ch + 2 * c.r + ((c.mode == "major") and 0.2 or 0)
      if v > bv then bt, bm, bv = c.tonic, c.mode, v end
    end
    yield()
    if bt ~= tonic or bm ~= mode then
      tonic, mode = bt, bm
      if tk.input ~= "midi" then nchrom = X.snap(raw, tonic, mode, params:get("snap")) end
      q = X.quantize(raw, qo)
      yield()
    end
  end
  if #q.notes < 2 then
    analysing = false
    say("too few notes heard", 2)
    update_ear()
    return
  end
  -- a pinned chord means nothing in another mode
  if not quiet or (song and song.mode ~= mode) then pins = {} end
  song = { notes = q.notes, bpb = tk.bpb, bars = tk.bars, tonic = tonic, mode = mode, swing = q.swing,
    measured = q.measured, pairs = q.pairs, tuning = tuning, nchrom = nchrom, input = tk.input,
    keyr = key.r, late = q.late, demo = tk.demo }
  if not quiet then ccur, ncur = 1, 1 end
  ncur = util.clamp(ncur, 1, #song.notes)
  harmonize()
  rebuild()
  analysing = false
  if quiet then
    say("measured again", 1)
  else
    local total = tk.bars * tk.bpb * tk.bd
    measuring = { t0 = util.time(), raw = raw, total = total }
  end
  update_ear()
end

local function reanalyse()
  if last_take and not take and not analysing then
    local was = play ~= nil
    if was then stop_play() end
    clock.run(function()
      analyse(last_take, true)
      if was and song then start_play() end
    end)
  end
end

-- ------------------------------------------------------------------------
-- recording a take

local function choose_tune()
  local c = params:get("tune")
  if c > 1 then return U.LIST[c - 1] end
  tune_i = tune_i % #U.LIST + 1
  return U.LIST[tune_i]
end

local function finish_take()
  if not take then return end
  local tk = take
  -- the notes still held on the keyboard end with the take
  for nt, h in pairs(tk.held) do
    tk.midi[#tk.midi + 1] = { on = h.on, off = tk.T_end - tk.T0, note = nt, amp = h.amp }
  end
  tk.held = {}
  take = nil
  last_take = tk
  update_ear()
  clock.run(function() analyse(tk, false) end)
end

local function start_take()
  if take or analysing then return end
  if play then stop_play() end
  measuring = nil
  msg = nil
  local src = input()
  local tune = nil
  if src == "demo" then
    tune = choose_tune()
    if tune.meter ~= meter() then
      params:set("meter", (tune.meter == 4) and 1 or 2)
      say(tune.name .. ": " .. tune.meter .. "/4", 1.5)
    end
  end
  local bpb, bars, bd = meter(), nbars(), 60 / bpm()
  local now = util.time()
  local tk = { state = "countin", bpb = bpb, bars = bars, bd = bd, input = src, frames = {}, midi = {}, held = {} }
  tk.T_c = now + 0.15
  tk.T0 = tk.T_c + bpb * bd
  tk.T_end = tk.T0 + bars * bpb * bd
  take = tk
  page = 1
  local cl = params:get("click")
  for k = 0, bpb - 1 do
    sched(tk.T_c + k * bd, function()
      if take ~= tk then return end
      if cl < 3 then click_now((k == 0) and 0.9 or 0.65, (k == 0) and 1 or 0) end
    end)
  end
  if cl == 2 then
    for b = 0, bars - 1 do
      for k = 0, bpb - 1 do
        sched(tk.T0 + (b * bpb + k) * bd, function()
          if take == tk then click_now((k == 0) and 0.4 or 0.26, (k == 0) and 1 or 0) end
        end)
      end
    end
  end
  sched(tk.T0, function() if take == tk then tk.state = "record" end end)
  if tune then
    take_seed = take_seed + 1
    local rnd = rng_new(take_seed * 131 + 7)
    local kind = params:get("voice") - 1
    local perf, shift, detune = U.perform(tune, bars, kind, rnd)
    tk.demo = { tune = tune, shift = shift, detune = detune, kind = kind }
    local med = {}
    for i, p in ipairs(perf) do med[i] = p[3] end
    tk.center = X.median(med)
    local vib = ({ [0] = 0.28, [1] = 0.16, [2] = 0.1 })[kind]
    for _, p in ipairs(perf) do
      local t = tk.T0 + p[1] * bd + 0.012 + (rnd() - 0.5) * 0.02
      local f, dur, vel, sc = hz(p[3]), p[2] * bd, p[4], p[5]
      sched(t, function()
        if take == tk then engine.sing(f, dur, util.clamp(vel, 0.1, 1.2), kind, sc, vib) end
      end)
    end
  end
  trace = trace_new(tk)
  sched(tk.T_end + 0.25, function() if take == tk then finish_take() end end)
  update_ear()
end

local function cancel_take()
  if not take then return end
  take = nil
  queue = {}
  engine.hush()
  trace = nil
  say("cut", 0.8)
  update_ear()
end

-- ------------------------------------------------------------------------
-- MIDI in

local function midi_event(data)
  local m = midi.to_msg(data)
  if m.type == "note_on" and m.vel > 0 then
    if input() ~= "midi" then return end
    if params:get("midi_hear") == 2 and not play then
      note_now("piano", m.note, util.clamp(m.vel / 110, 0.1, 1.1), 1.2, "mel", 0, 0)
    end
    local tk = take
    if tk then
      local t = util.time() - tk.T0
      tk.held[m.note] = { on = t, amp = m.vel / 127 }
      if trace then trace_add(tk, t, m.note, m.vel / 127) end
    end
    live = { f = hz(m.note), has = 1, amp = m.vel / 127, at = util.time() }
  elseif m.type == "note_off" or (m.type == "note_on" and m.vel == 0) then
    local tk = take
    if tk and tk.held[m.note] then
      local h = tk.held[m.note]
      tk.held[m.note] = nil
      local off = util.time() - tk.T0
      tk.midi[#tk.midi + 1] = { on = h.on, off = off, note = m.note, amp = h.amp }
      if trace then
        local t = h.on + 0.02
        while t < off do trace_add(tk, t, m.note, h.amp); t = t + 0.03 end
      end
    end
  end
end

-- ------------------------------------------------------------------------
-- editing: the chords and the notes

local function slot_group(s)
  if song and song.bpb == 4 and params:get("per_bar") == 2 then
    local a = s - ((s - 1) % 2)
    return a, math.min(a + 1, #chords)
  end
  return s, s
end

local function window_of_tick(t)
  if not song then return 0 end
  return math.floor(t / (4 * song.bpb * 4))
end

local function change_chord(d)
  if not (song and E) then return end
  local a, b = slot_group(ccur)
  local list = H.ranked(E, a, song.mode, jazz())
  local at = 1
  for i, c in ipairs(list) do if c == chords[a] then at = i end end
  at = (at - 1 + d) % #list + 1
  for s = a, b do chords[s] = list[at]; pins[s] = list[at] end
  rebuild()
  audition_chord(a)
end

local function move_chord_cursor(d)
  if not song then return end
  local step = (song.bpb == 4 and params:get("per_bar") == 2) and 2 or 1
  local a = slot_group(ccur)
  ccur = util.clamp(a + d * step, 1, #chords)
end

local function move_note(d)
  if not song then return end
  local nt = song.notes[ncur]
  if not nt then return end
  nt.note = X.step(nt.note, (d > 0) and 1 or -1, song.tonic, song.mode)
  nt.chromatic = false
  E = H.emissions(mel_obj(), song.mode, #chords, st)
  rebuild()
  audition_note(nt)
end

local function refit(forget)
  if not song then return end
  if forget then pins = {} end
  harmonize()
  rebuild()
  say(forget and "the tailor's own chords" or "refitted around yours", 1.4)
end

-- ------------------------------------------------------------------------
-- songs on disk: the tune and its chords, on request

local function ser(v, ind)
  ind = ind or ""
  local t = type(v)
  if t == "number" then return string.format("%.6g", v) end
  if t == "boolean" then return tostring(v) end
  if t == "string" then return string.format("%q", v) end
  if t ~= "table" then return "nil" end
  local keys = {}
  for k in pairs(v) do keys[#keys + 1] = k end
  table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
  local out = { "{" }
  for _, k in ipairs(keys) do
    local ks = (type(k) == "string" and k:match("^[%a_][%w_]*$")) and k or ("[" .. ser(k) .. "]")
    out[#out + 1] = ind .. "  " .. ks .. " = " .. ser(v[k], ind .. "  ") .. ","
  end
  out[#out + 1] = ind .. "}"
  return table.concat(out, "\n")
end

local function song_path(n) return DATA .. "song" .. n .. ".lua" end

local function save_song(n)
  if not song then say("nothing to keep yet", 1.5); return end
  util.make_dir(DATA)
  local V = H.VOCAB[song.mode]
  local notes, ch, pn = {}, {}, {}
  for i, nt in ipairs(song.notes) do notes[i] = { nt.tick, nt.len, nt.note, math.floor(nt.vel * 1000 + 0.5) / 1000 } end
  for s, c in ipairs(chords) do ch[s] = V[c].id end
  for s, c in pairs(pins) do pn[s] = V[c].id end
  local data = { version = 1, tempo = bpm(), bpb = song.bpb, bars = song.bars, tonic = song.tonic, mode = song.mode,
    swing = song.swing, tuning = song.tuning, notes = notes, chords = ch, pins = pn,
    style = A.STYLES[params:get("style")].id, level = params:get("level"), melody = A.MELODY[params:get("melody")] }
  local f = io.open(song_path(n), "w")
  if f then
    f:write("-- tailleur: a tune and its chords\nreturn " .. ser(data) .. "\n")
    f:close()
    say("kept as song " .. n, 1.5)
  end
end

local function load_song(n)
  local f = io.open(song_path(n), "r")
  if not f then say("song " .. n .. " is empty", 1.5); return end
  local src = f:read("*a")
  f:close()
  local ok, d = pcall(function() return load(src, "song", "t", {})() end)
  if not (ok and type(d) == "table" and d.version == 1 and type(d.notes) == "table") then
    say("song " .. n .. ": unreadable", 1.5)
    return
  end
  local bpb = (d.bpb == 3) and 3 or 4
  local bars = (d.bars == 8) and 8 or 4
  local mode = (d.mode == "minor") and "minor" or "major"
  local notes = {}
  for _, x in ipairs(d.notes) do
    if type(x) == "table" and tonumber(x[1]) and tonumber(x[3]) then
      notes[#notes + 1] = { tick = math.floor(tonumber(x[1])), len = math.max(1, math.floor(tonumber(x[2]) or 4)),
        note = util.clamp(math.floor(tonumber(x[3])), 24, 108), vel = util.clamp(tonumber(x[4]) or 0.8, 0.1, 1.2) }
    end
  end
  if #notes < 2 then say("song " .. n .. ": unreadable", 1.5); return end
  if play then stop_play() end
  last_take = nil          -- nothing to measure again: the song is as it was kept
  song = { notes = notes, bpb = bpb, bars = bars, tonic = util.clamp(math.floor(tonumber(d.tonic) or 0), 0, 11),
    mode = mode, swing = util.clamp(tonumber(d.swing) or 0.5, 0.5, 0.75), measured = tonumber(d.swing) or 0.5,
    pairs = 0, tuning = tonumber(d.tuning) or 0, nchrom = 0, input = "song" }
  -- the chords first (the parameters below rebuild the suit)
  local by = H.BY_ID[mode]
  pins = {}
  if type(d.pins) == "table" then
    for s, id in pairs(d.pins) do if tonumber(s) and by[id] then pins[math.floor(tonumber(s))] = by[id] end end
  end
  harmonize()
  if type(d.chords) == "table" then
    for s = 1, #chords do if by[d.chords[s]] then chords[s] = by[d.chords[s]] end end
  end
  params:set("meter", (bpb == 4) and 1 or 2)
  params:set("bars", (bars == 8) and 2 or 1)
  if tonumber(d.tempo) then params:set("tempo", d.tempo) end
  for i, s in ipairs(A.STYLES) do if s.id == d.style then params:set("style", i) end end
  if tonumber(d.level) then params:set("level", util.clamp(math.floor(d.level), 1, 4)) end
  for i, m in ipairs(A.MELODY) do if m == d.melody then params:set("melody", i) end end
  rebuild()
  ccur, ncur = 1, 1
  page = 2
  update_ear()
  say("song " .. n, 1.2)
end

-- ------------------------------------------------------------------------
-- the screen

local INPUT_LABEL = { mic = "your voice", midi = "midi keyboard", demo = "the demo singer" }
local VOICES = { "la-la", "humming", "whistling" }
local NOTE_NAMES = { "c", "c#", "d", "d#", "e", "f", "f#", "g", "g#", "a", "a#", "b" }

local function record_view(now)
  local r = {
    input = input(), label = INPUT_LABEL[input()], bpm = bpm(), bpb = meter(), bars = nbars(),
    level = level, state = "idle",
  }
  -- the microphone's meter: how far the level stands out of the room (dB),
  -- which is what the ear goes by, whatever the microphone's own gain
  if room > 0 and level > 0 then r.over = 20 * math.log(level / room, 10) end
  local tk = take
  if tk then
    r.bpb, r.bars = tk.bpb, tk.bars
    if now < tk.T0 then
      r.state = "countin"
      local bf = math.max(0, (now - tk.T_c) / tk.bd)
      r.beat = math.min(tk.bpb, math.floor(bf) + 1)
      r.frac = bf - math.floor(bf)
      r.elapsed = bf
    else
      r.state = "record"
      r.pos = util.clamp((now - tk.T0) / (tk.T_end - tk.T0), 0, 1)
      r.bar = util.clamp(math.floor((now - tk.T0) / (tk.bpb * tk.bd)) + 1, 1, tk.bars)
    end
    if tk.demo then r.tune = tk.demo.tune.name end
  elseif measuring then
    r.state = "measure"
    r.t = now - measuring.t0
    r.raw, r.total = measuring.raw, measuring.total
    if song then r.bpb, r.bars = song.bpb, song.bars end
  elseif analysing then
    r.state = "analyse"
  end
  if r.state == "idle" then
    if input() == "demo" then
      local c = params:get("tune")
      r.tune = (c > 1) and U.LIST[c - 1].name or U.LIST[tune_i % #U.LIST + 1].name
      r.voice = VOICES[params:get("voice")]
    end
    if live and now - live.at < 0.25 and live.has > 0.5 and live.f > 60 then
      local m = X.to_midi(live.f)
      local n = math.floor(m + 0.5)
      r.live = { name = NOTE_NAMES[(n % 12) + 1] .. tostring(n // 12 - 1), cents = math.floor((m - n) * 100 + 0.5) }
    end
  end
  r.trace = trace
  return r
end

local function roll_view(now)
  if not song then return nil end
  local tpbar = song.bpb * 4
  local R = { notes = song.notes, bpb = song.bpb, bars = song.bars, st = st, k1 = k1, ccur = ccur, ncur = ncur }
  R.names, R.pinned = {}, {}
  for s, c in ipairs(chords) do
    R.names[s] = H.chord(song.tonic, song.mode, c).name
    R.pinned[s] = pins[s] ~= nil
  end
  R.ca, R.cb = slot_group(ccur)
  local tick = play_tick()
  R.play = tick
  if tick then
    R.window = window_of_tick(tick)
  elseif k1 and song.notes[ncur] then
    R.window = window_of_tick(song.notes[ncur].tick)
  else
    R.window = window_of_tick((ccur - 1) * st)
  end
  R.window = util.clamp(R.window, 0, math.max(0, song.bars // 4 - 1))
  if now < card_until or (k1 and k1_quiet) then
    R.card = {
      key = H.key_name(song.tonic, song.mode),
      swing = (song.swing > 0.55) and string.format("swing %d%%", math.floor(song.swing * 100 + 0.5)) or "straight",
      tuning = (song.input == "midi" or song.input == "song") and "" or
        ((math.abs(song.tuning) < 6) and "in tune" or string.format("%+d cents", math.floor(song.tuning + 0.5))),
      notes = #song.notes .. " notes" .. ((song.nchrom > 0) and (", " .. song.nchrom .. " chromatic") or ""),
      tempo = bpm() .. " bpm, " .. song.bpb .. "/4",
    }
  end
  return R
end

local LEVEL_NAMES = { "solo", "duo", "band", "orchestra" }

local function dress_view(now)
  local si = params:get("style")
  local D = {
    style = A.STYLES[si].id, name = A.style_name(si, song and song.bpb or meter()), level = params:get("level"),
    level_name = LEVEL_NAMES[params:get("level")], playing = play ~= nil, has = song ~= nil,
  }
  if params:get("level") == 1 then D.level_name = "solo " .. A.STYLES[si].core end
  if score then
    D.parts = {}
    for _, p in ipairs(score.parts) do
      local inst = score.parts[p]
      local age = lit[p] and (now - lit[p]) or 9
      local label = A.SHORT[inst] or inst
      if p == "bass" and inst == "organ" then label = "ped" end
      D.parts[#D.parts + 1] = { label = label, age = age }
    end
    D.mel = A.SHORT[score.mel_inst]
  end
  if song then
    local tick, b = play_tick()
    local s = tick and (math.floor(tick / st) + 1) or nil
    if b and b > song.bars then s = nil; D.fin = true end
    if b == 0 then D.intro = true; s = 1 end
    if not play then s = ccur end
    if s and chords[s] then
      D.chord = H.chord(song.tonic, song.mode, chords[s]).name
      local nx = chords[s + 1] or ((params:get("repeat") == 2) and chords[1] or nil)
      if nx and nx ~= chords[s] then D.next = H.chord(song.tonic, song.mode, nx).name end
    elseif D.fin then
      D.chord = H.chord(song.tonic, song.mode, 1).name
    end
    if tick then D.progress = tick / (song.bars * song.bpb * 4) end
    if D.fin then D.progress = 1 end
    D.bars = song.bars
    D.mel_age = lit.mel and (now - lit.mel) or 9
  end
  return D
end

function redraw()
  if splashing() then
    Splash.draw(util.time() - splash_t0)
    return
  end
  local now = util.time()
  if msg and now > msg_until then msg = nil end
  local d = { page = page, msg = msg, k1 = k1 }
  if page == 1 then d.rec = record_view(now)
  elseif page == 2 then d.roll = roll_view(now)
  else d.dress = dress_view(now) end
  View.draw(d, now)
end

-- ------------------------------------------------------------------------
-- the grid: the tune, a column a beat, high notes on top; then the styles,
-- the ensemble, record, play, the pages. Two bars on 64 keys, four on 128,
-- two lines of four on 256.

-- by the number of keys: the bars a line, the lines (their last rows), the
-- rows a line has, where the rest is
local LAYOUT = {
  [64] = { bars = 2, lines = { 6 }, high = 6, style = { 1, 7 }, back = { 7, 7 }, on = { 8, 7 },
    level = { 1, 8 }, rec = { 6, 8 }, play = { 8, 8 } },
  [128] = { bars = 4, lines = { 7 }, high = 7, style = { 1, 8 }, level = { 7, 8 },
    rec = { 12, 8 }, play = { 13, 8 }, back = { 15, 8 }, on = { 16, 8 } },
  [256] = { bars = 4, lines = { 7, 15 }, high = 7, style = { 1, 16 }, level = { 7, 16 },
    rec = { 12, 16 }, play = { 13, 16 }, back = { 15, 16 }, on = { 16, 16 } },
}

local function grid_layout()
  local cols, rows = grid_size()
  return LAYOUT[cols < 16 and 64 or (rows > 8 and 256 or 128)]
end

-- the first bar shown (from 0), around a moment of the tune
local function grid_bar(L, tick)
  local n = L.bars * #L.lines
  return util.clamp(tick // (n * song.bpb * 4), 0, math.max(0, (song.bars - 1) // n)) * n
end

local function grid_redraw()
  if not g then return end
  g:all(0)
  local now = util.time()
  local cols, rows = grid_size()
  if splashing() then
    Splash.grid(g, now - splash_t0, cols, rows)
    g:refresh()
    return
  end
  local L = grid_layout()
  -- the tune
  if song then
    local tpbar = song.bpb * 4
    local tick = play_tick()
    local bar0 = grid_bar(L, tick or (ccur - 1) * st)
    local lo, hi = 999, -999
    for _, nt in ipairs(song.notes) do lo = math.min(lo, nt.note); hi = math.max(hi, nt.note) end
    local span = math.max(1, hi - lo)
    local n = math.min(cols, L.bars * song.bpb)
    for i, y1 in ipairs(L.lines) do
      local t0 = (bar0 + (i - 1) * L.bars) * tpbar
      local y0 = y1 - L.high + 1
      for _, nt in ipairs(song.notes) do
        local c0 = math.floor((nt.tick - t0) / 4) + 1
        local c1 = math.floor((nt.tick + nt.len - 1 - t0) / 4) + 1
        local y = y1 - math.floor((nt.note - lo) / span * (L.high - 1) + 0.5)
        for c = math.max(1, c0), math.min(n, c1) do
          local l = (c == c0) and 10 or 4
          if tick and tick >= nt.tick and tick < nt.tick + nt.len then l = 15 end
          g:led(c, util.clamp(y, y0, y1), l)
        end
      end
      if tick then
        local c = math.floor((tick - t0) / 4) + 1
        if c >= 1 and c <= n then
          for y = y0, y1 do if (y - y0 + 1 + c) % 3 == 0 then g:led(c, y, 2) end end
        end
      end
    end
  end
  -- the rest
  local function led(k, dx, l) g:led(L[k][1] + dx, L[k][2], l) end
  local si, lvl = params:get("style"), params:get("level")
  for x = 1, 5 do led("style", x - 1, (x == si) and 12 or 3) end
  for x = 1, 4 do led("level", x - 1, (x <= lvl) and 10 or 2) end
  local blink = math.floor(now * 4) % 2 == 0
  led("rec", 0, take and (blink and 15 or 6) or 5)
  led("play", 0, play and 12 or (song and 5 or 1))
  led("back", 0, (page > 1) and 4 or 1)
  led("on", 0, (page < 3) and 4 or 1)
  g:refresh()
end

local function grid_key(x, y, z)
  if z == 1 and skip_splash() then return end
  if z ~= 1 then return end
  local L = grid_layout()
  -- the nth key of a group of n
  local function nth(k, n)
    local i = x - L[k][1] + 1
    if y == L[k][2] and i >= 1 and i <= (n or 1) then return i end
  end
  if nth("style", 5) then params:set("style", nth("style", 5))
  elseif nth("level", 4) then params:set("level", nth("level", 4))
  elseif nth("rec") then if take then cancel_take() else start_take() end
  elseif nth("play") then if play then stop_play() elseif song then start_play() end
  elseif nth("back") then page = math.max(1, page - 1); update_ear()
  elseif nth("on") then page = math.min(3, page + 1); update_ear()
  elseif song then
    -- a column of the tune: the chord cursor goes there
    for i, y1 in ipairs(L.lines) do
      if y <= y1 and y > y1 - L.high then
        local tpbar = song.bpb * 4
        local t = (grid_bar(L, (ccur - 1) * st) + (i - 1) * L.bars) * tpbar + (x - 1) * 4
        if t < song.bars * tpbar then
          ccur = util.clamp(math.floor(t / st) + 1, 1, #chords)
          if page == 1 then page = 2; update_ear() end
          audition_chord(ccur)
        end
        return
      end
    end
  end
end

-- ------------------------------------------------------------------------
-- keys and encoders

function key(n, z)
  if z == 1 and n > 1 and skip_splash() then return end
  if n == 1 then
    k1 = (z == 1)
    k1_quiet = k1
    return
  end
  if z ~= 1 then return end
  k1_quiet = false
  card_until = 0
  if n == 2 then
    if k1 then
      params:set("repeat", (params:get("repeat") == 1) and 2 or 1)
      say((params:get("repeat") == 2) and "loop" or "once, with an ending", 1.2)
    elseif take then cancel_take()
    elseif play then stop_play()
    elseif song then start_play()
    else say("K3 on the first page: a tune", 1.6) end
    return
  end
  -- K3: the page's action
  if page == 1 then
    if take then cancel_take() else start_take() end
  elseif page == 2 then
    if not song then say("no tune yet", 1.2); return end
    refit(k1)
  else
    if k1 then save_song(params:get("slot"))
    elseif play then stop_play()
    elseif song then start_play()
    else say("no tune yet: E1 to record", 1.6) end
  end
end

function enc(n, d)
  if skip_splash() then return end
  k1_quiet = false
  card_until = 0
  if n == 1 then
    page = util.clamp(page + d, 1, 3)
    update_ear()
    return
  end
  if page == 1 then
    if take then return end
    if k1 then
      if n == 2 then params:delta("meter", d) else params:delta("input", d) end
    else
      if n == 2 then params:delta("tempo", d) else params:delta("bars", d) end
    end
  elseif page == 2 then
    if not song then return end
    if k1 then
      if n == 2 then ncur = util.clamp(ncur + d, 1, #song.notes); audition_note(song.notes[ncur])
      else move_note(d) end
    else
      if n == 2 then move_chord_cursor(d); audition_chord(ccur) else change_chord(d) end
    end
  else
    if k1 then
      if n == 2 then params:delta("melody", d) else params:delta("tempo", d); say(bpm() .. " bpm", 0.8) end
    else
      if n == 2 then params:delta("style", d) else params:delta("level", d) end
    end
  end
end

-- ------------------------------------------------------------------------
-- parameters

local function add_params()
  params:add_separator("tailleur", "tailleur")
  params:add_number("tempo", "tempo", 50, 180, 92)
  params:add_option("meter", "meter", { "4/4", "3/4" }, 1)
  params:add_option("bars", "bars", { "4", "8" }, 1)
  params:add_option("repeat", "play", { "once, with an ending", "in a loop" }, 1)
  params:add_option("intro", "a bar of intro", { "no", "yes" }, 2)
  params:add_option("auto_play", "play after a take", { "no", "yes" }, 2)

  params:add_separator("tailleur_in", "the take")
  params:add_option("input", "input", { "your voice (mic)", "midi keyboard", "the demo singer" }, 3)
  params:set_action("input", function() update_ear() end)
  local tunes = { "a different one each time" }
  for _, t in ipairs(U.LIST) do tunes[#tunes + 1] = t.name end
  params:add_option("tune", "demo tune", tunes, 1)
  params:add_option("voice", "demo voice", VOICES, 1)
  params:add_control("demo_level", "demo voice level", controlspec.new(0, 1.5, "lin", 0.01, 0.6))
  params:set_action("demo_level", function(v) engine.demo_level(v) end)
  params:add_option("click", "clicks", { "count-in only", "count-in and bars", "none (watch)" }, 2)
  params:add_control("micgain", "mic gain", controlspec.new(0.25, 8, "exp", 0, 1, "x"))
  params:set_action("micgain", function(v) engine.micgain(v) end)
  params:add_number("latency", "mic latency (ms)", -100, 300, 0)
  params:set_action("latency", function() reanalyse() end)
  params:add_number("midi_in", "midi in device", 1, 16, 1)
  params:set_action("midi_in", function(v)
    m_in = midi.connect(v)
    m_in.event = midi_event
  end)
  params:add_option("midi_hear", "hear the keyboard", { "no", "yes" }, 2)

  params:add_separator("tailleur_measure", "the measurements")
  local keys = { "auto" }
  for _, k in ipairs({ "C", "C#/Db", "D", "Eb", "E", "F", "F#/Gb", "G", "Ab", "A", "Bb", "B" }) do keys[#keys + 1] = k end
  params:add_option("key", "key", keys, 1)
  params:set_action("key", function() reanalyse() end)
  params:add_option("mode", "mode", { "auto", "major", "minor" }, 1)
  params:set_action("mode", function() reanalyse() end)
  params:add_option("snap", "notes", { "to the scale, clear chromatics kept", "all to the scale", "as sung" }, 1)
  params:set_action("snap", function() reanalyse() end)
  params:add_option("grid", "rhythm grid", { "auto", "eighths", "sixteenths" }, 1)
  params:set_action("grid", function() reanalyse() end)
  params:add_option("swing", "swing", { "as sung", "straight", "light", "triplet" }, 1)
  params:add_option("per_bar", "chords", { "auto", "one a bar", "two a bar (4/4)" }, 1)
  params:set_action("per_bar", function() if song then harmonize(); rebuild() end end)
  params:add_control("jazz", "colour (sevenths, secondary)", controlspec.new(0, 100, "lin", 1, 30, "%"))
  params:set_action("jazz", function() if song then harmonize(); rebuild() end end)

  params:add_separator("tailleur_dress", "the suit")
  local names = {}
  for i, s in ipairs(A.STYLES) do names[i] = s.name end
  params:add_option("style", "style", names, 1)
  params:set_action("style", function() rebuild() end)
  params:add_option("level", "ensemble", LEVEL_NAMES, 3)
  params:set_action("level", function() rebuild() end)
  params:add_option("melody", "tune played by", A.MELODY, 1)
  params:set_action("melody", function() rebuild() end)
  params:add_control("human", "human", controlspec.new(0, 100, "lin", 1, 50, "%"))

  params:add_separator("tailleur_mix", "mix")
  local function mixp(id, name, def)
    params:add_control(id, name, controlspec.new(-30, 6, "lin", 0.5, def or 0, "dB"), function(p)
      local v = p:get()
      return (v <= -30) and "off" or string.format("%+.1f dB", v)
    end)
  end
  mixp("mix_mel", "the tune")
  mixp("mix_core", "accompaniment")
  mixp("mix_bass", "bass")
  mixp("mix_drums", "drums, timpani")
  mixp("mix_pad", "strings")
  mixp("mix_counter", "countermelody")
  params:add_control("width", "stereo width", controlspec.new(0, 150, "lin", 1, 100, "%"))
  params:add_control("space", "reverb", controlspec.new(0, 1.5, "lin", 0.01, 0.6))
  params:set_action("space", function(v) engine.space(v) end)
  params:add_control("room", "reverb size", controlspec.new(0, 100, "lin", 1, 70, "%"))
  params:set_action("room", function(v) engine.fx("room", v / 100) end)
  params:add_control("bass_eq", "bass eq", controlspec.new(-12, 12, "lin", 0.5, 0, "dB"))
  params:set_action("bass_eq", function(v) engine.fx("bass", v) end)
  params:add_control("treble", "treble eq", controlspec.new(-12, 12, "lin", 0.5, 0, "dB"))
  params:set_action("treble", function(v) engine.fx("treble", v) end)
  params:add_control("comp", "compression", controlspec.new(0, 100, "lin", 1, 30, "%"))
  params:set_action("comp", function(v) engine.fx("comp", v / 100) end)
  params:add_control("out_level", "level", controlspec.new(0, 1.5, "lin", 0.01, 1))
  params:set_action("out_level", function(v) engine.level(v) end)

  params:add_separator("tailleur_songs", "songs")
  params:add_number("slot", "song", 1, 8, 1)
  params:add_trigger("song_save", "keep this song")
  params:set_action("song_save", function() save_song(params:get("slot")) end)
  params:add_trigger("song_load", "load the song")
  params:set_action("song_load", function() load_song(params:get("slot")) end)
end

-- ------------------------------------------------------------------------

function init()
  splash_t0 = util.time()
  add_params()
  if util.file_exists(DATA .. "params.pset") then params:read(DATA .. "params.pset") end
  params:bang()
  update_ear()
  g.key = grid_key
  osc.event = osc_in
  clock.run(conductor)
  clock.run(dispatcher)
  clock.run(function()
    while true do
      clock.sleep(1 / 30)
      local ok, err = pcall(function()
        local now = util.time()
        -- the tailor has finished: the notes and their chords
        if measuring and now - measuring.t0 > MEASURE_ANIM then
          measuring = nil
          page = 2
          card_until = now + 4
          if params:get("auto_play") == 2 and song then start_play() end
          update_ear()
        end
        redraw()
        grid_redraw()
      end)
      if not ok then print("tailleur: " .. tostring(err)) end
    end
  end)
end

function cleanup()
  util.make_dir(DATA)
  params:write(DATA .. "params.pset")
  osc.event = nil
end
