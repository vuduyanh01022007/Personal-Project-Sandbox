# Saltpine Cove — Soft Jazz Playlist

The in-game BGM is an 8-track, soft/slow instrumental jazz playlist. Tracks are
shuffled and crossfaded by `MusicController`; `M` mutes/unmutes.

All Roblox asset IDs below were checked as public and playable from the Creator
Store on **3 December 2026**. YouTube Music links point at the matching official
or auto-generated uploads where available.

Machine-readable version: [`JAZZ_PLAYLIST.csv`](JAZZ_PLAYLIST.csv)

---

## Track list

| # | Track | Artist | Album / Library | Length | Roblox ID | Listen |
| - | ----- | ------ | --------------- | ------ | --------- | ------ |
| 1 | **Chill Jazz** | Simon Leonard Thorpe & John Graham Donaldson | *Jazz Club* — APM Music | 2:33 | `1845341094` | [YouTube Music](https://music.youtube.com/watch?v=ZQ9RZXz4cJc) · [YouTube](https://www.youtube.com/watch?v=ZQ9RZXz4cJc) |
| 2 | **Piano Bar Jazz (a)** | Christopher Willis | *Source Music* — KPM / APM Music | 2:30 | `1841979451` | [YouTube Music](https://music.youtube.com/watch?v=VMelAWk30xs) · [YouTube](https://www.youtube.com/watch?v=VMelAWk30xs) |
| 3 | **Palm Beach** | André Charlier & Benoît Sourisse | *Cinematic 60's Pop & Jazz* — Cezame / APM Music | 2:30 | `1837196544` | [YouTube Music](https://music.youtube.com/watch?v=LIi0zxPTIQY) · [YouTube](https://www.youtube.com/watch?v=LIi0zxPTIQY) |
| 4 | **Smooth Nylons** | Kenny Salmon | *Groovy Baby Kitsch* — Soho / APM Music | 2:48 | `1845458027` | [YouTube Music](https://music.youtube.com/watch?v=kFDhzSDUf5k) · [YouTube](https://www.youtube.com/watch?v=kFDhzSDUf5k) |
| 5 | **Deep Blue Jazz** | Gilles Cardoni | *Smooth and Acid Jazz* — AXS / APM Music | 3:01 | `1835520403` | [YouTube Music](https://music.youtube.com/watch?v=5JarilzY6Q8) · [YouTube](https://www.youtube.com/watch?v=5JarilzY6Q8) |
| 6 | **Hotel Lobby** | Serhan Aykac | *Piano* — Muzikotek / APM Music | 2:18 | `1843265221` | [YouTube Music](https://music.youtube.com/watch?v=GFLehkD_nM4) · [YouTube](https://www.youtube.com/watch?v=GFLehkD_nM4) |
| 7 | **Smooth Elevator Operator (b)** | Mark Allaway & Jeffrey Lardner | *Going Up* — KPM / APM Music | 2:28 | `1841999382` | [YouTube Music](https://music.youtube.com/watch?v=QudI14AWLqc) · [YouTube](https://www.youtube.com/watch?v=QudI14AWLqc) |
| 8 | **Smooth Jazz Nights** | Algaradio | *Jazz Club* — DistroKid | 4:00 | `140464228692903` | [YouTube Music](https://music.youtube.com/watch?v=bOZwTh49kCM) · [YouTube](https://www.youtube.com/watch?v=bOZwTh49kCM) |

> An earlier build used Anthony Clark's **“Lonely Night”** (Roblox
> `1842947680`). It has no matching YouTube Music upload, so the set now uses
> Algaradio's **“Smooth Jazz Nights”** for the same late-night feel and a working
> link.

---

## Why these tracks

- **Tempo:** all sit around 56–93 BPM; the fastest is still a relaxed stroll.
- **Loudness:** low RMS and soft transients, with per-track `Gain` trims so the
  quieter piano pieces are not drowned out.
- **Instrumentation:** clarinet, piano, nylon guitar, saxophone, and soft
  brushes. No vocals and no drum-forward tracks.
- **Mood:** late-night café, hotel lobby, and quiet coastal evening.

`Smooth Elevator Operator (b)` is the one lightly bossa-tinged piece, included
for variety. Remove it from `JazzPlaylist` if you want a stricter
straight-ahead-jazz-only set.

---

## In-game source

The playlist lives in
[`src/shared/Config/EnvironmentConfig.luau`](../src/shared/Config/EnvironmentConfig.luau):

```lua
JazzVolume = 0.26,
JazzPlaylist = {
    { Id = "rbxassetid://1845341094", Title = "Chill Jazz",
      Artist = "Simon Leonard Thorpe & John Graham Donaldson", Gain = 1.0 },
    { Id = "rbxassetid://1841979451", Title = "Piano Bar Jazz (a)",
      Artist = "Christopher Willis", Gain = 1.2 },
    { Id = "rbxassetid://1837196544", Title = "Palm Beach",
      Artist = "Andre Charlier & Benoit Sourisse", Gain = 0.95 },
    { Id = "rbxassetid://1845458027", Title = "Smooth Nylons",
      Artist = "Kenny Salmon", Gain = 0.98 },
    { Id = "rbxassetid://1835520403", Title = "Deep Blue Jazz",
      Artist = "Gilles Cardoni", Gain = 1.25 },
    { Id = "rbxassetid://1843265221", Title = "Hotel Lobby",
      Artist = "Serhan Aykac", Gain = 1.0 },
    { Id = "rbxassetid://1841999382", Title = "Smooth Elevator Operator (b)",
      Artist = "Mark Allaway & Jeffrey Lardner", Gain = 0.92 },
    { Id = "rbxassetid://140464228692903", Title = "Smooth Jazz Nights",
      Artist = "Algaradio", Gain = 0.82 },
},
```

To add a track, append a `{ Id, Title, Artist, Gain }` entry. `Artist` appears
under the title in the in-game now-playing chip. Keep `Gain` near `1.0` and
lower it for louder masters.

> Roblox audio permissions can change. If a track ever stops loading, replace it
> with another public Creator Store track and update this list.
