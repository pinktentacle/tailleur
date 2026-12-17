# tailleur

![the opening: a hummed tune is measured, pinned, and the title stitched](screenshots/opening.png)

The tailor takes your tune's measurements and makes it a suit. Hum, sing,
whistle or play four or eight bars after a bar of clicks: tailleur writes
them down as notes (keeping your swing, forgiving your tuning), finds the
chords under them, and dresses the tune in a style: bossa nova, a
four-part chorale, a waltz, a ballad, a small orchestra. From a lone
guitar to the whole orchestra, one turn of E3. No microphone at hand? The
demo singer hums the tunes everyone knows (frère Jacques, the Ode to Joy,
Silent Night...), a little out of tune, as we all do.

## Install

- **norns-js**: open the scripts store (the bag button, top right), find it on the *made for
  norns-js* shelf, press **get**, then **restart** when the page asks.
- **norns**: in maiden, `;install https://github.com/pinktentacle/tailleur`,
  then SYSTEM > RESTART once so its engine is loaded.

To sing into it in a browser, the page asks to use the microphone (PARAMS
> the take > input > your voice). The demo singer needs nothing.

## Play

| | |
|---|---|
| E1 | page: the take, the notes, the suit |
| K3 | the page's action: a take, refit the chords, play the suit |
| K2 | play / stop (during a take: cut it) |
| K1 + K2 | play once, with an ending / in a loop |
| hold K1 | on the notes: the measurements |

**The take** — K3: a bar of clicks, then sing (or the demo singer sings)
for four or eight bars; K3 again cuts it. E2 tempo, E3 four or eight
bars, K1 + E2 the meter (4/4, 3/4), K1 + E3 the input: your voice, a
MIDI keyboard, the demo singer. With your voice, the page is a tuner
while you wait. When the take is over the tailor measures it, the notes
page opens with the measurements on a ticket, and the suit plays.

On the take page, the tempo, the meter and the number of bars are at the top.
In the middle is the source (here the demo singer and the tune it will sing),
and the tape measure at the bottom has a mark for each bar.

![the take: the source, the tempo, the bars; K3 starts it](screenshots/take.png)

Press K3 and a bar of clicks comes first. The metronome swings once a beat,
the big figure is the beat being counted, and the dashes are the beats of
the bar.

![a bar of clicks: the metronome swings, the count goes down](screenshots/count-in.png)

Then you sing. Your voice is drawn as you go, higher on the screen for a higher
note, over the tape measure. At the top left are the bar you are in, and a
light that blinks while it records. The thin line is where the take is now.

![the voice drawn as it sings, over the tape measure](screenshots/recording.png)

Then the tailor measures it: a chalk mark on the tape where each note starts,
and a pin in each note.

![the tailor measures: a chalk mark on the tape where each note starts, a pin in each note](screenshots/measuring.png)

**The notes** — the tune as notes, a pin in each, under its chords. E2
moves along the chords, E3 tries another (the likeliest first; you hear
it) and pins it. K3 refits the other chords around the ones you pinned,
K1 + K3 forgets your pins. K1 + E2 picks a note, K1 + E3 moves it a step
of the scale. Hold K1 alone: the measurements.

On the notes page, each pale bar is a note, higher on the screen when it is
higher, with a pin in it. The dotted lines are the bar lines, and the solid
line is where it plays, the note playing being the white one. The chords are
along the top: the one you chose with E2 is the lit box, a dash means the
chord goes on, and a small square marks a chord you pinned.

![the notes under their chords, playing](screenshots/notes.png)

The measurements are on the ticket that shows when the take is over, or when
you hold K1. It gives the key, the tempo, the meter and the swing, how many
notes were heard, and how far off the voice was, in cents (*sung +30 cents*).

![the measurements: the key, the tempo, the swing, how far off the voice was](screenshots/measurements.png)

**The suit** — E2 the style, E3 the ensemble: *solo* (the style's own
instrument plays the tune and the chords), *duo* (the tune on its own
instrument), *band* (a bass, drums or brushes, strings), *orchestra*
(strings, a countermelody, timpani). K3 play / stop, K1 + E2 the
instrument of the tune, K1 + E3 tempo, K1 + K3 keep the song.

On the suit page, the dress form wears the jacket the tailor makes, and the
bigger the ensemble, the more of it is made. The style's name is at the top
left, then the ensemble, with four squares to show how far it goes. The big
letter is the chord that plays. Under it are the players, each lit when it
sounds. The line at the bottom is how far through the tune it has played. The
style adds a touch: a hat for the bossa nova.

![the suit: bossa nova by a band, the chord and who plays](screenshots/suit-bossa.png)

With the small orchestra the jacket is finished, with buttons, tails and a bow
tie, and its edges are stitched.

![the small orchestra: sleeves, buttons, tails, a bow tie, the edges stitched](screenshots/suit-orchestra.png)

With a solo, the jacket is only chalk and white basting stitches, as here for
a ballad on a solo piano.

![a ballad on a solo piano: the jacket still basted on the chalk](screenshots/suit-ballad-solo.png)

| style | solo | band and orchestra |
|---|---|---|
| bossa nova | nylon guitar: the thumb on one and three, the fingers on the bossa clave | double bass, brushes, cross-stick, soft kick; strings, a clarinet |
| chorale | organ: four voices, the tune on top | the pedal, strings doubling the inner voices; a descant, timpani |
| waltz (musette in 4/4) | accordion: oom-pah-pah | a guitar on the pah, a bass; strings, a clarinet, brushes |
| ballad | piano: arpeggios in the left hand, chords in the right | a bass, soft strings; a clarinet, brushes |
| small orchestra | harp arpeggios | pizzicato bass, strings; a clarinet, timpani |

**The grid**: the shown four bars of the tune, a column a beat, high
notes on top (a press puts the chord cursor there); on the bottom row,
the five styles (1-5), the ensemble (7-10), record (12), play (13), the
pages (15, 16). A grid of 64 shows two bars, then the styles (1-5) and the
pages (7, 8) on row 7, the ensemble (1-4), record (6) and play (8) on row 8.
A grid of 256 shows eight bars, four on the upper half and four on the
lower one.

**Singing for the tailor.** Sing on a syllable with a clear start ("la",
"da", "doo"), or whistle, or hum ("mm" works, softer); hold the long
notes. Any key, any octave: the tailor finds them. With speakers, the
clicks during the take can be set to the count-in only; with
headphones, keep them.

## How it works

**Hearing.** The voice goes to SuperCollider's `Pitch` (an
autocorrelation pitch tracker, 70 Hz to 2.4 kHz, a median over three)
and an amplitude follower; a hundred times a second the engine sends the
pitch, whether one was found, and the level, stamped on the server's
clock, which the script lines up with its own. Nothing else of the voice
leaves the engine, and only during a take (or for the tuner). A quiet
microphone (a phone's has no gain control of its own) is heard as a loud
one: what the tracker hears is lifted from the room's own floor, by 30
dB at most, so that a voice is pitched once it stands about 8 dB out of
the room, however quiet the microphone.

**The notes.** A note starts where the level rises again after a dip or
the pitch moves and stays somewhere else (a breath between two notes of
the same pitch makes two notes, not one); octave slips (a tracker's
classic mistake at an attack) are folded back, and so are whole notes
heard an octave off: the line that moves least wins, as a tune moves by
steps and a tracker by octaves; each note's pitch is the
median of its steady part (the scoop at the start and the fall at the
end left out). The singer's own tuning — the voice's weighted median
offset from the piano, in cents — is taken out before the notes are
named. The key is found by the Krumhansl–Schmuckler method: the time
spent on each pitch class (more on a bar's first beat) correlated with
the major and minor key profiles, those of Krumhansl & Kessler (1982)
and those Aarden counted in the Essen folksong collection (2003),
averaged. A short tune often leaves its key in doubt (Silent Night's
first bars never sing the tonic): among the likeliest keys, the one
under which the tune's chords fit best is kept, major a little
favoured. Notes are then put on the scale; a chromatic note stays only
if it was sung clearly (in tune and long enough). The rhythm is set on a
grid of eighths (or sixteenths where the tune needs them); the swing is
measured from the pairs of eighths (the second one late) and kept: the
suit swings as you did.

**The chords**, as MySong finds them (Simon, Morris & Basu, *MySong:
automatic accompaniment generation for vocal melodies*, CHI 2008): a
hidden Markov model whose hidden states are chords (one a bar, or a half
bar in 4/4) and whose observations are the tune's notes in that time,
weighed by their length and by where they fall; the best chord sequence
by Viterbi. The chords are the key's own, the dominant seventh and
secondary dominants (minor keys too); the transitions favour the usual
progressions (dominant to tonic, predominant to dominant, a secondary
dominant to its chord); the tune starts at home and ends there (unless
it stops on a note the tonic does not hold: then it ends on a half
cadence and the suit's last bar comes home). *Colour*, like MySong's
"jazz factor", opens the door to sevenths and secondary dominants. The
chords you pin are kept and the others refitted around them.

**The suit.** Each style is written from the notes and chords: the
accompaniment's chords voiced close and moving as little as possible,
always under the tune; the chorale's alto, tenor and bass found by
voice-leading (smooth motion, parallel fifths and octaves avoided, the third
kept, a passing note in the bass across a third); the bass
going root, fifth, and a semitone into the next chord; the
countermelody on the chords' guide tones (thirds and sevenths), moving
where the tune holds. A bar of introduction, a last chord held. Every
instrument is synthesized: plucked strings (Karplus–Strong), a piano and
vibraphone from tuned modes, an organ's pipes, an accordion's reeds,
breath for the flute, a reed for the clarinet, bowed strings, brushes.
The demo singer is a formant voice ("la", a hum, a whistle) that scoops
into its notes and wobbles a little: no recording of anyone.

## Measured

In the browser build of norns, with the real engine:

- **The demo singer, heard by the tailor**: the six tunes, each sung on
  "la", hummed and whistled (18 takes). Every take came back with the
  right number of notes (14, 15, 8, 28, 11 and 14), the right melody,
  and the tune's key. The chords found for Ode to Joy are I, V7, V7, I,
  I, I, I, V; Yankee Doodle and Au clair de la lune end on V–I.
- **Levels**: each style with each ensemble (20 suits), RMS 0.064 to
  0.112, peaks at most 0.72; a take with the demo singer and the clicks
  about 0.07.
- **CPU**: 2.7 to 3.0 % on average with an orchestra, 5.2 % at most.
- **A quiet microphone**: a synthetic voice (19 note starts) at -40, -50
  and -55 dBFS in a -65 dBFS room gave the same 17 notes each time
  (without the lift: 17 at -40, nothing at -50); at -20 dBFS in a -45
  dBFS room 17, as without; the room alone, nothing.

Not yet tried: a real voice into a microphone, a MIDI keyboard, a grid.

## Parameters

- **tailleur**: tempo, meter, bars, play (once, with an ending / in a
  loop), a bar of intro, play after a take
- **the take**: input (your voice, a MIDI keyboard, the demo singer),
  demo tune (a different one each time, or one of six), demo voice
  (la-la, humming, whistling), demo voice level, clicks (count-in only,
  count-in and bars, none), mic gain, mic latency (ms: if your notes are
  written late), MIDI in device, hear the keyboard
- **the measurements**: key (auto or fixed), mode, notes (to the scale
  with clear chromatics kept, all to the scale, as sung), rhythm grid
  (auto, eighths, sixteenths), swing (as sung, straight, light,
  triplet), chords (auto, one a bar, two a bar), colour; changing the
  key, the mode, the notes or the grid measures the last take again
- **the suit**: style, ensemble, tune played by (auto, flute, clarinet,
  vibes, violin, accordion, guitar, piano), human
- **mix**: the tune, accompaniment, bass, drums, strings,
  countermelody, stereo width, reverb, reverb size, bass, treble,
  compression, level
- **songs**: song 1-8, keep this song, load the song

## Privacy

Your voice is never recorded. While a take runs (and on the take page,
for the tuner) the engine sends the script only its pitch and level, a
hundred numbers a second, kept in memory until the next take. A song is
written only when you ask (**keep this song**, or K1 + K3 on the suit):
the notes and the chords as text, in `dust/data/tailleur/song1.lua` (to
`song8.lua`); the settings are kept in `dust/data/tailleur/`. Nothing is
sent anywhere.

## Licence

MIT.
