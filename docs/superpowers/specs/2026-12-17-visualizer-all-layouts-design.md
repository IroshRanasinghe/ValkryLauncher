# Visualizer in every layout

**Why:** only Neon's home screen has the wave that moves with the music. It should be there whichever layout the driver picks.

**Design (approved 2026-12-17):** reuse Neon's `_SoundWave`, with fewer bars where space is tight.

| Layout | Where |
|---|---|
| Neon | no change |
| Classic | between the song and the buttons |
| Cockpit | beside the song name (its card is too low for a wave below) |
| Skyline, Side dock | replaces the still grey icon, above the buttons |
| Dashboard | between the song name and the buttons |
| Halo | small, in the dock's player |
| Minimal | small, beside the song, only while music is active |

- Progress line, times and LIVE badge stay.
- Tapping a still wave asks for the microphone permission, as in Neon.
- Without enough room the song name wins and the wave is hidden.
- Not included: the 13 hidden layouts.

**Approaches considered:** replacing the progress line as Neon does (needs more height than most cards have); one wave across the whole screen (covers the car and map); a small wave in each card (chosen).

**Added the same day, on request:**

- A tap on the music card opens what is playing: the other app (its own "now playing" screen if it names one), or the launcher's radio or music page for its own player.
- The look is the Equaliser's rising bars, low notes on the left, in every layout including Neon (this replaced the centred wave).
- Halo's player in the dock is a little wider, to fit the wave on 1024x600.
- The progress line is a seek bar: a drag or tap jumps there. Players that don't offer seeking keep a plain line, live radio its LIVE badge. Neon has the line too, below the bars.
