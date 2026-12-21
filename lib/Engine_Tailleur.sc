// Engine_Tailleur -- an ear for a sung tune, a demo singer, and the
// instruments that dress the tune.
//
// THE EAR. The microphone (or the demo singer, who sings into the same
// ear) goes to Pitch.kr (autocorrelation, 70 Hz to 2.4 kHz: a low voice to
// a whistle) and to an amplitude follower. While the script asks for it
// (listen 1) the ear sends a frame about a hundred times a second: the
// time on the server's clock (Sweep), the frequency, whether a pitch was
// found, the level, the room's floor. Fifteen times a second it sends the
// level alone (and the floor), by which the script lines the server's
// clock up with its own.
//
// A QUIET MICROPHONE. A phone's microphone in a browser has no gain
// control of its own: a voice can come in under Pitch's own threshold
// (-40 dBFS). The ear follows the room's floor (the level's low) and lifts
// what Pitch hears of the microphone until that floor is at -48 dBFS, by
// 30 dB at most: a voice is then pitched once it stands about 8 dB out of
// the room. The script counts a frame as voice only where its level stands
// out of the floor sent with it: lifted, the room's own noise would
// otherwise be heard as notes. The level sent is the voice as it arrives
// (after the mic gain), not lifted; the demo singer is never lifted.
//
// THE DEMO SINGER. A voice made of formants (Formant.ar, the FOF way: a
// burst of the formant's frequency at each period of the voice): "la" (the
// first formant opening from the l to the a), a hum (a strong fundamental,
// a nasal murmur under 300 Hz) or a whistle (a sine and its breath). Each
// note scoops up from below, gets its vibrato late, wanders a little.
//
// THE INSTRUMENTS, each note its own synth, freed when it is over:
//    0 guitar     nylon: Karplus-Strong (Pluck), plucked near the bridge
//                 (a comb on the excitation), the body's two lowest modes
//    1 harp       Karplus-Strong, plucked near the middle, long
//    2 piano      ten modes (Klank) of a stiff string, two pairs detuned
//                 as a piano's unisons, struck by a lowpassed impulse
//                 whose brightness is the velocity
//    3 organ      a principal 8' and 4', a quint, a 2', the pipe's chiff;
//                 x 1: the pedal's 16'
//    4 accordion  saw reeds through the box; x 0 two reeds (chords), x 1
//                 the bass reeds an octave down, x 2 three reeds tuned
//                 apart: the musette
//    5 flute      a sine and two harmonics, breath, chiff, late vibrato
//    6 clarinet   a square (odd harmonics) and its fundamental, a reed's
//                 lowpass that opens with the velocity
//    7 vibes      three modes of a tuned bar (1 : 4 : 10), the motor's
//                 tremolo (x its depth)
//    8 violin     a bowed saw through the body's resonances, vibrato
//    9 strings    a section: three saws a note, each its own vibrato
//   10 upright    a double bass, Karplus-Strong; x 1 the orchestra's
//                 pizzicato (shorter)
//   11 brush      x 0 a sweep (filtered noise that turns), x 1 a tap
//   12 rim        a cross-stick
//   13 kick       a soft felt beater
//   14 timp       timpani: six modes of a kettle drum; x 1 a roll
//
//   note(inst, freq, vel, dur, amp, pan, send, x)
//   hush()                         every note let go
//   click(vel, accent)             the count-in
//   sing(freq, dur, vel, kind, scoop, vib)   the demo singer (kind 0 la,
//                                  1 hum, 2 whistle; scoop: semitones from
//                                  below; vib: semitones)
//   listen(on), mic(on), micgain(x), demo_level(x)
//   fx(name, x)                    room damp (the reverb), bass treble
//                                  (shelves, dB), comp
//   space(x), level(x)
//
//   to the script (OSC, port 10111):
//   /tailleur/pitch t freq hasfreq amp room   (while listening; room: the
//                                  room's floor, on the scale of amp)
//   /tailleur/lv t amp room

Engine_Tailleur : CroneEngine {
	var grpS, grpI, ear, master, bus, sendBus, demoBus, lua, osc, instDefs, demoLevel = 0.6;

	*new { arg context, doneCallback;
		^super.new(context, doneCallback);
	}

	*defs {
		// every instrument: its own envelope ends it; hush lets it go at once
		var out = { arg sig;
			var g = EnvGen.kr(Env.asr(0, 1, 0.08), \gate.kr(1), doneAction: 2);
			sig = Pan2.ar(sig * \amp.ir(1) * g, \pan.ir(0));
			Out.ar(\out.ir(0), sig);
			Out.ar(\fx.ir(0), sig * \send.ir(0.2));
		};
		// a plucked string; the delay shortened by the loop filter's own delay
		var ks = { arg exc, f, t60, c;
			var dt = (f.reciprocal - (c / (1 - c) / SampleRate.ir)).max(0.00005);
			Pluck.ar(exc, Impulse.kr(0), 0.05, dt, t60, c)
		};
		^[
			// ------------------------------------------------------------ the ear
			SynthDef(\tailleur_ear, {
				var mic = HPF.ar(SoundIn.ar(0) * \micgain.kr(1).lag(0.1) * \mic.kr(0).lag(0.05), 60);
				var demo = HPF.ar(In.ar(\demo.ir(0)), 60);
				// (Amplitude.kr on an audio input runs its times 64 times too fast)
				var amp = A2K.kr(Amplitude.ar(mic + demo, 0.005, 0.06));
				// the room's floor: the level's low. It falls at once; it rises 6
				// dB a second, 0.3 while a pitch is heard (a held note, a hum
				// without a breath, must not lift the floor up to itself); for
				// half a second after the microphone opens it follows the level,
				// so the room is known before the first note. (The pitch heard
				// comes back from the block before.)
				var heard = LocalIn.kr(1);
				var rise = (6 - (5.7 * heard)) + ((Sweep.kr(\mic.kr(0), 1) < 0.5) * 200);
				var room = Slew.kr(Lag.kr(amp, 0.1).max(1e-5).ampdb, rise, 400).dbamp;
				// what Pitch hears of the microphone is lifted until that floor is
				// at -48 dBFS, by 30 dB at most and never down: a voice is pitched
				// once it stands about 8 dB out of the room (Pitch's own threshold
				// is -40 dBFS), however quiet the microphone. The demo singer is
				// not lifted.
				var lift = (0.004 / room).clip(1, 31.6).lag(0.5);
				var in = (mic * lift) + demo;
				// (32 bins an octave: with 16 the search can stop a semitone off on
				// low voices with strong second harmonics -- measured on the hum)
				var p = Pitch.kr(in, 220, 70, 2400, 100, 32, 3, 0.01, 0.5, 1, 0);
				var now = Sweep.kr(0, 1);
				LocalOut.kr(p[1]);
				SendReply.kr(Impulse.kr(100) * \on.kr(0), '/tailleur/pitch', [now, p[0], p[1], amp, room]);
				SendReply.kr(Impulse.kr(15), '/tailleur/lv', [now, amp, room]);
			}),

			// ---------------------------------------------------- the demo singer
			SynthDef(\tailleur_hum, {
				var f = \freq.ir(220), dur = \dur.ir(0.5), v = \vel.ir(0.8), kind = \kind.ir(0), scoop = \scoop.ir(0);
				var bend = EnvGen.kr(Env([0 - scoop, 0], [0.075], [-3]));
				var vd = EnvGen.kr(Env([0, 0, 1], [0.16, 0.3])) * \vib.ir(0.3);
				var fr = f * ((bend + (SinOsc.kr(Rand(5.0, 5.8), Rand(0, 6.28)) * vd)) + (LFNoise1.kr(3) * 0.05)).midiratio;
				var bw = fr.max(90);
				var lf1 = EnvGen.kr(Env([0.5, 1], [0.06], [2]));
				var la = Formant.ar(fr, 750 * lf1, bw) + (Formant.ar(fr, 1150, bw) * 0.45) + (Formant.ar(fr, 2600, bw * 1.2) * 0.12);
				var hum = LPF.ar((SinOsc.ar(fr) * 0.7) + (Formant.ar(fr, 280, bw) * 0.5) + (Formant.ar(fr, 2300, bw) * 0.04), 1400);
				var whistle = SinOsc.ar(fr) + (BPF.ar(WhiteNoise.ar, fr, 0.2) * 0.25);
				var sig = Select.ar(kind.round.clip(0, 2), [la, hum, whistle]);
				var env = EnvGen.ar(Env([0, 1, 0.82, 0], [0.035, (dur - 0.1).max(0.02), 0.065], [2, 0, -3]), doneAction: 2);
				sig = sig * env * v * 0.25;
				Out.ar(\out.ir(0), sig);
				Out.ar(\room.ir(0), (sig * \hear.ir(0.6)).dup);
			}),

			SynthDef(\tailleur_click, {
				var a = \accent.ir(0);
				var exc = LPF.ar(Impulse.ar(0), 8000);
				var sig = Mix(Ringz.ar(exc, [1900, 2950] * (1 + (0.26 * a)), [0.025, 0.015], [1, 0.5]));
				Line.kr(0, 0, 0.12, doneAction: 2);
				Out.ar(\out.ir(0), (sig * \vel.ir(0.5) * 0.3).dup);
			}),

			// ------------------------------------------------------ instruments
			SynthDef(\tailleur_guitar, {
				var f = \freq.ir(196), v = \vel.ir(0.7), dur = \dur.ir(1), x = \x.ir(0);
				var bright = ((0.3 + (0.5 * v)) + (0.2 * x)).clip(0, 1);
				var noise = LPF.ar(WhiteNoise.ar, 700 + (3800 * bright));
				var exc = noise - (DelayN.ar(noise, 0.02, (0.13 / f).min(0.02)) * 0.8);
				var t60 = (3.4 * ((110 / f) ** 0.4)).clip(0.8, 5);
				var str = ks.(exc, f, t60, (0.6 - (0.25 * bright)).clip(0.2, 0.8));
				var body = BPeakEQ.ar(BPeakEQ.ar(str, 105, 0.7, 6), 220, 1, 3);
				var damp = EnvGen.ar(Env([1, 1, 0], [dur, 0.12], [0, -3]), doneAction: 2);
				out.(LPF.ar(body, 2800 + (3500 * bright)) * damp * (v ** 0.8) * 0.45);
			}),
			SynthDef(\tailleur_harp, {
				var f = \freq.ir(330), v = \vel.ir(0.7), dur = \dur.ir(2);
				var noise = LPF.ar(WhiteNoise.ar, 1200 + (3500 * v));
				var exc = noise - (DelayN.ar(noise, 0.02, (0.5 / f).min(0.02)) * 0.6);
				var t60 = (5 * ((196 / f) ** 0.5)).clip(1.2, 8);
				var str = ks.(exc, f, t60, 0.32);
				var damp = EnvGen.ar(Env([1, 1, 0], [dur.max(0.5), 0.4], [0, -3]), doneAction: 2);
				out.(LPF.ar(BPeakEQ.ar(str, 180, 1, 3), 5000) * damp * (v ** 0.8) * 0.35);
			}),
			SynthDef(\tailleur_piano, {
				var f = \freq.ir(261.6), v = \vel.ir(0.7), dur = \dur.ir(1);
				var det = [1, 1.0012, 1, 1.0009, 1, 1, 1, 1, 1, 1];
				var ratios = [1, 1, 2, 2, 3, 4, 5, 6, 7, 8].collect({ arg n, i; n * (1 + (0.0004 * n * n)).sqrt * det[i] });
				var amps = [0.55, 0.55, 0.35, 0.35, 0.4, 0.3, 0.22, 0.15, 0.1, 0.07];
				var rings = [1, 1, 0.7, 0.7, 0.55, 0.42, 0.33, 0.26, 0.2, 0.16];
				var dec = (4 * ((261.6 / f) ** 0.6)).clip(0.5, 10);
				var hard = 0.3 + (0.7 * v);
				var exc = LPF.ar(Impulse.ar(0), 900 + (5000 * hard));
				var sig = Klank.ar(`[ratios, amps, rings], exc, f, 0, dec);
				var damp = EnvGen.ar(Env([1, 1, 0], [dur, 0.3], [0, -4]), doneAction: 2);
				out.(LPF.ar(sig, 1500 + (6000 * hard)) * damp * (v ** 1.1) * 0.16);
			}),
			SynthDef(\tailleur_organ, {
				var f = \freq.ir(261.6), v = \vel.ir(0.7), dur = \dur.ir(1), x = \x.ir(0);
				var env = EnvGen.ar(Env([0, 1, 1, 0], [0.04, dur, 0.15], [2, 0, -3]), doneAction: 2);
				var pipes = (SinOsc.ar(f) * 0.6) + (SinOsc.ar(f * 2.0013) * 0.32) + (SinOsc.ar(f * 3) * 0.08) + (SinOsc.ar(f * 4.002) * 0.12);
				var pedal = SinOsc.ar(f * 0.5) * 0.7 * x;
				var chiff = BPF.ar(WhiteNoise.ar, (f * 6).min(8000), 0.3) * EnvGen.ar(Env.perc(0.005, 0.05)) * 0.12;
				var wind = LPF.ar(PinkNoise.ar, 3000) * 0.004;
				out.((pipes + pedal + chiff + wind) * env * (0.6 + (0.4 * v)) * 0.3);
			}),
			SynthDef(\tailleur_accordion, {
				var f = \freq.ir(261.6), v = \vel.ir(0.7), dur = \dur.ir(0.5), x = \x.ir(0);
				var env = EnvGen.ar(Env([0, 1, 0.9, 0], [0.025, dur, 0.06], [1, 0, -3]), doneAction: 2);
				var bellows = 1 + (LFNoise2.kr(2.5) * 0.06);
				var mus = x > 1.5;
				var low = (x > 0.5) * (x < 1.5);
				var reeds = Saw.ar(f) + (Saw.ar(f * 1.0085) * (0.5 + (0.4 * mus))) + (Saw.ar(f * 0.9915) * 0.8 * mus);
				var sig = LPF.ar(reeds + (Saw.ar(f * 0.5) * low * 0.8), (1400 + (2200 * v)) * (1 - (0.5 * low)));
				sig = BPeakEQ.ar(sig, 1100, 1.2, 4);
				out.(sig * env * bellows * (0.5 + (0.5 * v)) * 0.12);
			}),
			SynthDef(\tailleur_flute, {
				var f = \freq.ir(523), v = \vel.ir(0.7), dur = \dur.ir(0.5);
				var env = EnvGen.ar(Env([0, 1, 0.92, 0], [0.06, dur, 0.09], [2, 0, -3]), doneAction: 2);
				var vd = EnvGen.kr(Env([0, 0, 1], [0.2, 0.3])) * 0.12;
				var settle = EnvGen.kr(Env([-0.15, 0], [0.05]));
				var fr = f * ((SinOsc.kr(Rand(4.8, 5.4), Rand(0, 6.28)) * vd) + settle).midiratio;
				var b = 0.25 + (0.5 * v);
				var tone = SinOsc.ar(fr) + (SinOsc.ar(fr * 2) * 0.25 * b) + (SinOsc.ar(fr * 3) * 0.08 * b);
				var breath = (BPF.ar(WhiteNoise.ar, fr * 2, 0.6) * 0.09) + (HPF.ar(WhiteNoise.ar, 3000) * 0.015);
				var chiff = BPF.ar(WhiteNoise.ar, (fr * 3).min(9000), 0.4) * EnvGen.ar(Env.perc(0.005, 0.05)) * 0.25 * v;
				var amod = 1 + (SinOsc.kr(5.1) * vd * 0.6);
				out.(((tone * amod) + breath + chiff) * env * (0.5 + (0.5 * v)) * 0.22);
			}),
			SynthDef(\tailleur_clarinet, {
				var f = \freq.ir(392), v = \vel.ir(0.7), dur = \dur.ir(0.5);
				var env = EnvGen.ar(Env([0, 1, 0.95, 0], [0.035, dur, 0.07], [2, 0, -3]), doneAction: 2);
				var fr = f * (LFNoise1.kr(2) * 0.02).midiratio;
				var reed = Pulse.ar(fr, 0.5) + (SinOsc.ar(fr) * 0.6);
				var sig = LPF.ar(reed, (fr * (2.5 + (3 * v))).clip(400, 7000));
				sig = BPeakEQ.ar(sig, 1500, 1, 2) + (BPF.ar(WhiteNoise.ar, 2500, 0.8) * 0.02);
				out.(sig * env * (0.5 + (0.5 * v)) * 0.25);
			}),
			SynthDef(\tailleur_vibes, {
				var f = \freq.ir(523), v = \vel.ir(0.7), dur = \dur.ir(1), x = \x.ir(0.3);
				var exc = LPF.ar(Impulse.ar(0), 1500 + (5000 * v));
				var dec = (2.8 * ((523 / f) ** 0.5)).clip(0.8, 5);
				var sig = Klank.ar(`[[1, 3.98, 9.9], [1, 0.22, 0.06], [1, 0.3, 0.1]], exc, f, 0, dec);
				var trem = 1 - ((SinOsc.kr(5.5, 1.5pi) + 1) * 0.3 * x);
				var damp = EnvGen.ar(Env([1, 1, 0], [dur + 0.5, 0.35], [0, -4]), doneAction: 2);
				out.(sig * trem * damp * (v ** 1.1) * 0.3);
			}),
			SynthDef(\tailleur_violin, {
				var f = \freq.ir(440), v = \vel.ir(0.7), dur = \dur.ir(0.5);
				var env = EnvGen.ar(Env([0, 1, 0.88, 0], [0.08, dur, 0.16], [2, 0, -3]), doneAction: 2);
				var vd = EnvGen.kr(Env([0, 0, 1], [0.15, 0.25])) * 0.22;
				var fr = f * ((SinOsc.kr(Rand(5.4, 6.0)) * vd) + (LFNoise1.kr(3) * 0.03)).midiratio;
				var sig = Saw.ar(fr) + (Saw.ar(fr * 1.002) * 0.3);
				sig = BPeakEQ.ar(sig, 290, 1, 5);
				sig = BPeakEQ.ar(sig, 2800, 0.8, 5);
				sig = BPeakEQ.ar(sig, 1200, 1, -4);
				sig = LPF.ar(sig, 3500 + (3500 * v)) + (HPF.ar(WhiteNoise.ar, 4000) * 0.01);
				out.(sig * env * (0.45 + (0.55 * v)) * 0.12);
			}),
			SynthDef(\tailleur_strings, {
				var f = \freq.ir(330), v = \vel.ir(0.5), dur = \dur.ir(2);
				var env = EnvGen.ar(Env([0, 1, 0.9, 0], [0.3, dur, 0.6], [1.5, 0, -3]), doneAction: 2);
				var sig = Mix.fill(3, { arg i;
					Saw.ar(f * [1, 1.004, 0.9963][i] * (SinOsc.kr(Rand(4.5, 5.8), Rand(0, 6.28)) * 0.06).midiratio)
				});
				sig = LPF.ar(sig, (1600 + (2400 * v)).min((f * 10) + 600));
				sig = BPeakEQ.ar(sig, 400, 1, 3);
				out.(sig * env * (0.45 + (0.9 * v)) * 0.07);
			}),
			SynthDef(\tailleur_upright, {
				var f = \freq.ir(55), v = \vel.ir(0.8), dur = \dur.ir(0.5), x = \x.ir(0);
				var noise = LPF.ar(WhiteNoise.ar, 500 + (900 * v));
				var str = ks.(noise, f, (2.2 - (1.3 * x)).max(0.6), 0.55);
				var thump = LPF.ar(WhiteNoise.ar, 250) * EnvGen.ar(Env.perc(0.001, 0.02)) * 0.4;
				var sig = BPeakEQ.ar(str + thump, 95, 0.8, 5);
				var damp = EnvGen.ar(Env([1, 1, 0], [dur, 0.1], [0, -3]), doneAction: 2);
				out.(LPF.ar(sig, 1800) * damp * (v ** 0.8) * 0.6);
			}),
			SynthDef(\tailleur_brush, {
				var v = \vel.ir(0.5), x = \x.ir(0), dur = \dur.ir(0.3);
				var swish = BPF.ar(WhiteNoise.ar, LFNoise2.kr(4).range(2500, 6000), 0.9)
					* EnvGen.ar(Env([0, 1, 0], [0.05, dur.max(0.12)], [2, -3])) * (1 + (LFNoise2.kr(18) * 0.4)) * (1 - x);
				var tap = ((HPF.ar(WhiteNoise.ar, 1800) * EnvGen.ar(Env.perc(0.001, 0.06, 1, -4)))
					+ (Ringz.ar(LPF.ar(Impulse.ar(0), 3000), 185, 0.06) * 0.4)) * x;
				Line.kr(0, 0, dur.max(0.15) + 0.1, doneAction: 2);
				out.(((swish * 0.35) + (tap * 0.6)) * v);
			}),
			SynthDef(\tailleur_rim, {
				var v = \vel.ir(0.6);
				var exc = LPF.ar(Impulse.ar(0), 9000);
				var sig = Mix(Ringz.ar(exc, [1650, 2580, 3900], [0.045, 0.03, 0.02], [1, 0.6, 0.35])) + (Ringz.ar(exc, 430, 0.035) * 0.6);
				Line.kr(0, 0, 0.2, doneAction: 2);
				out.(sig * v * 0.4);
			}),
			SynthDef(\tailleur_kick, {
				var v = \vel.ir(0.5);
				var fr = 52 * EnvGen.kr(Env([1.6, 1], [0.05], -4));
				var body = SinOsc.ar(fr, 0.5pi) * EnvGen.ar(Env.perc(0.003, 0.32, 1, -5));
				var felt = LPF.ar(WhiteNoise.ar, 600) * EnvGen.ar(Env.perc(0.001, 0.015)) * 0.25;
				Line.kr(0, 0, 0.45, doneAction: 2);
				out.((body + felt) * v * 0.7);
			}),
			SynthDef(\tailleur_timp, {
				var f = \freq.ir(98), v = \vel.ir(0.7), dur = \dur.ir(1), x = \x.ir(0);
				var hit = LPF.ar(Impulse.ar(0), 1200 + (2500 * v));
				var roll = LPF.ar(Impulse.ar(15 + LFNoise1.kr(3)), 1500) * EnvGen.ar(Env([0.15, 1, 0], [dur * 0.9, 0.05], [2, 0]));
				var exc = (hit * (1 - x)) + (roll * x * 0.3);
				var sig = Klank.ar(`[[1, 1.504, 1.742, 2.0, 2.245, 2.494], [1, 0.5, 0.35, 0.3, 0.2, 0.12], [1, 0.75, 0.6, 0.5, 0.4, 0.3]], exc, f, 0, 2.2);
				var thud = LPF.ar(WhiteNoise.ar, 300) * EnvGen.ar(Env.perc(0.002, 0.05)) * 0.3 * (1 - x);
				Line.kr(0, 0, dur + 2.5, doneAction: 2);
				out.(((sig * 0.25) + thud) * v);
			}),

			// ------------------------------------------------------- the master
			SynthDef(\tailleur_master, {
				var sig = In.ar(\in.kr(0), 2);
				var snd = In.ar(\sendIn.kr(0), 2);
				var comp = \comp.kr(0.3).lag(0.1).clip(0, 1);
				var verb, thresh, slope, makeup;
				verb = FreeVerb2.ar(snd[0], snd[1], 1, \room.kr(0.7).clip(0, 1), \damp.kr(0.45).clip(0, 1));
				sig = sig + (verb * \space.kr(0.6).lag(0.1));
				sig = BLowShelf.ar(sig, 120, 1, \bass.kr(0).lag(0.1).clip(-15, 15));
				sig = BHiShelf.ar(sig, 6000, 1, \treble.kr(0).lag(0.1).clip(-15, 15));
				sig = BPeakEQ.ar(sig, 350, 1, -1.5);
				thresh = (-28 * comp).dbamp;
				slope = 1 / (1 + (4 * comp));
				makeup = thresh.pow((slope - 1) * 0.5);
				sig = Compander.ar(sig, sig[0].abs.max(sig[1].abs), thresh, 1, slope, 0.01, 0.15) * makeup;
				// the trim (the levels are set in Lua, by instrument and by style)
				sig = Limiter.ar(LeakDC.ar(sig) * \level.kr(1).lag(0.1) * 0.7, 0.95, 0.01);
				Out.ar(\out.kr(0), sig);
			})
		]
	}

	alloc {
		var s = context.server;
		Engine_Tailleur.defs.do(_.add);
		s.sync;
		bus = Bus.audio(s, 2);
		sendBus = Bus.audio(s, 2);
		demoBus = Bus.audio(s, 1);
		grpS = Group.head(context.xg);
		ear = Synth.after(grpS, \tailleur_ear, [\demo, demoBus]);
		grpI = Group.after(ear);
		master = Synth.tail(context.xg, \tailleur_master, [\in, bus, \sendIn, sendBus, \out, context.out_b]);
		instDefs = [\tailleur_guitar, \tailleur_harp, \tailleur_piano, \tailleur_organ, \tailleur_accordion,
			\tailleur_flute, \tailleur_clarinet, \tailleur_vibes, \tailleur_violin, \tailleur_strings,
			\tailleur_upright, \tailleur_brush, \tailleur_rim, \tailleur_kick, \tailleur_timp];
		lua = NetAddr("127.0.0.1", 10111);
		osc = [
			OSCFunc({ arg msg; lua.sendMsg('/tailleur/pitch', *msg[3..]) }, '/tailleur/pitch'),
			OSCFunc({ arg msg; lua.sendMsg('/tailleur/lv', *msg[3..]) }, '/tailleur/lv')
		];

		this.addCommand("note", "ifffffff", { arg msg;
			var k = msg[1].asInteger;
			var def = ((k >= 0) and: { k < instDefs.size }).if({ instDefs[k] }, { nil });
			if (def.notNil) {
				Synth.tail(grpI, def, [\freq, msg[2].clip(20, 12000), \vel, msg[3].clip(0, 1.5), \dur, msg[4].clip(0.01, 30),
					\amp, msg[5].clip(0, 4), \pan, msg[6].clip(-1, 1), \send, msg[7].clip(0, 1), \x, msg[8].clip(0, 4),
					\out, bus, \fx, sendBus]);
			};
		});
		this.addCommand("hush", "", { grpI.set(\gate, 0) });
		this.addCommand("click", "ff", { arg msg;
			Synth.tail(grpI, \tailleur_click, [\out, bus, \vel, msg[1].clip(0, 1.5), \accent, msg[2].clip(0, 1)]);
		});
		this.addCommand("sing", "ffffff", { arg msg;
			Synth.tail(grpS, \tailleur_hum, [\out, demoBus, \room, bus, \hear, demoLevel,
				\freq, msg[1].clip(50, 3000), \dur, msg[2].clip(0.05, 8), \vel, msg[3].clip(0, 1.5),
				\kind, msg[4].clip(0, 2), \scoop, msg[5].clip(0, 3), \vib, msg[6].clip(0, 1)]);
		});
		this.addCommand("listen", "i", { arg msg; ear.set(\on, msg[1].clip(0, 1)) });
		this.addCommand("mic", "i", { arg msg; ear.set(\mic, msg[1].clip(0, 1)) });
		this.addCommand("micgain", "f", { arg msg; ear.set(\micgain, msg[1].clip(0, 16)) });
		this.addCommand("demo_level", "f", { arg msg; demoLevel = msg[1].clip(0, 2) });
		this.addCommand("fx", "sf", { arg msg;
			var k = msg[1].asSymbol;
			if ([\room, \damp, \bass, \treble, \comp].includes(k)) { master.set(k, msg[2]) };
		});
		this.addCommand("space", "f", { arg msg; master.set(\space, msg[1].clip(0, 1.5)) });
		this.addCommand("level", "f", { arg msg; master.set(\level, msg[1].clip(0, 2)) });
	}

	free {
		if (osc.notNil) { osc.do(_.free); osc = nil };
		if (master.notNil) { master.free; master = nil };
		if (ear.notNil) { ear.free; ear = nil };
		if (grpI.notNil) { grpI.free; grpI = nil };
		if (grpS.notNil) { grpS.free; grpS = nil };
		[bus, sendBus, demoBus].do({ arg b; if (b.notNil) { b.free } });
	}
}
