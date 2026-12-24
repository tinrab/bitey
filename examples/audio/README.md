# Audio

Run one with `just example audio NAME`; without a name, the program lists them.
A name alone opens a window and plays aloud.
`NAME listen` plays nothing: it mixes the same sound without a device, and prints how loud each side is every half second.
`NAME listen FILE.wav` also writes what it mixed to a file.
`NAME picture` draws one picture without a window.
Every sound is made in code; the four files in `assets/` hold one jingle that was made in code and encoded with `ffmpeg`.

| Example             | What it shows                                                                                                                  |
| ------------------- | ------------------------------------------------------------------------------------------------------------------------------ |
| `audio`             | Loading a sound file and playing it as soon as it has arrived.                                                                 |
| `audio_control`     | Pausing, muting, and changing the volume and speed of one voice.                                                               |
| `decodable`         | Strings that a function of the game computes block by block while they sound, and that answer to a hand laid on them.          |
| `formats`           | One jingle from Ogg Vorbis, MP3, AAC in MP4, and FLAC, decoded as a whole or while it plays.                                   |
| `long_song`         | A song that is decoded while it plays, with an intro, a part that repeats, seeking, and an end.                                |
| `microphone`        | Recording what a microphone hears, with its waves, and playing it back; without a window, a tune stands in for the microphone. |
| `passing`           | A car whose pitch falls as it passes the listener.                                                                             |
| `pitch`             | A tone from one looped wave, played at any pitch.                                                                              |
| `play_sound_effect` | Events of the world that make sounds, louder for harder hits.                                                                  |
| `rhythm`            | Drums that start at an exact sample, and key presses judged by what the ear hears.                                             |
| `rooms`             | Reverb, echo, and filters on one bus, while the music steps back for the sounds.                                               |
| `soundtrack`        | Music that fades over to another song when the state changes.                                                                  |
| `spatial_audio_2d`  | A sound that circles a listener who can move.                                                                                  |
| `spatial_audio_3d`  | Three sounds at fixed places, heard by a camera that walks around them.                                                        |
