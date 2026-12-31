# DeckPort

[Русская инструкция](README.ru.md) · [Contributing](CONTRIBUTING.md) · [GPL-3.0-only](LICENSE)

DeckPort is a two-deck DJ app for the Pioneer DJ DDJ-400 on macOS and Windows. Mix local audio files, preview a channel in headphones and control playback from the hardware. Experimental web tabs can also keep a service player running while you switch views.

![DeckPort with two decks, a three-band mixer and the DDJ-400 connected](docs/deckport.png)

## Download DeckPort 1.2

| Platform | Installer | Requirements |
| --- | --- | --- |
| macOS | [Universal PKG](https://github.com/ilya-120/DeckPort/releases/download/v1.2/DeckPort-1.2-macOS-universal.pkg) | macOS 12+, Intel or Apple silicon |
| Windows preview | [x64 Setup](https://github.com/ilya-120/DeckPort/releases/download/v1.2/DeckPort-1.2-Windows-x64-Setup.exe) | Windows 10 22H2 or 11 x64, .NET Framework 4.8 and [WebView2 Runtime](https://developer.microsoft.com/microsoft-edge/webview2/) |

Close DeckPort before installing. The Mac package installs into Applications. Windows Setup installs for the current user, adds a Start menu shortcut and registers an uninstaller. User profiles stay on the computer after uninstalling. Sign out of service pages before sharing the computer.

These are community builds without publisher signatures or Apple notarization. Your OS may warn or block installation. Compare the download with the [SHA-256 checksums](https://github.com/ilya-120/DeckPort/releases/download/v1.2/SHA256SUMS.txt). If you prefer to build from source, see the instructions below.

**Windows preview** has automated tests for installation, startup, simulated MIDI controls, local audio mixing and uninstallation. Playback with the physical DDJ-400 and sign-in on service pages still need verification on a Windows PC. See the [Windows checklist](docs/Windows.md).

## What works in 1.2

| Control | Local files | Web players |
| --- | --- | --- |
| Source | Two independent files | One player per service, assigned to A or B |
| PLAY/PAUSE | Yes | When supported by the site |
| Channel faders and crossfader | Local mixer | Relative to the site's volume at assignment |
| Headphone CUE | Pre-fader, outputs 3–4 when available | Unavailable |
| Deck CUE | Return to a saved position and pause | Pause only |
| Trim, EQ, tempo, jog, waveform | Yes | Unavailable |
| Output | MASTER on channels 1–2 | Default system output |

The interface is in Russian. Hardware testing was done on an Intel Mac with macOS Ventura 13.7.8 and a DDJ-400 at 44.1 kHz. On Windows, shared WASAPI must expose four channels for independent headphone monitoring. Stereo mode disables CUE to keep headphone audio out of the master output. The local mixer requires a DDJ-400 for audio output.

## Build from source

**Windows** build instructions are in [docs/Windows.md](docs/Windows.md).

**macOS** requires the **Xcode Command Line Tools**. Install them with `xcode-select --install` if needed. Run these commands in Terminal.

```sh
git clone https://github.com/ilya-120/DeckPort.git
cd DeckPort
./build.sh
open dist/DeckPort.app
```

The build produces a locally signed (ad hoc) app. You can move it to Applications. The Mac app uses AppKit, WebKit, Core Audio and Core MIDI. It runs without a local server, Node.js or a separate controller driver.

## First mix

1. Turn down **MASTER LEVEL** and **HEADPHONES LEVEL**. Connect the controller via USB, powered speakers to MASTER (RCA) and headphones to PHONES. Look for the DDJ-400 and MIDI indicators.
2. Select **Проверить звук** to test each output pair with a short tone. Turn HEADPHONES MIXING towards CUE and raise the levels gradually.
3. Choose **Добавить файлы**. Use **BROWSE** to select a track, then press the left or right **LOAD** button. Pause a deck before replacing its track.
4. Start with the crossfader on A. Press PLAY on A and raise its channel fader. Press the channel CUE button above B's fader to preview B in your headphones. Start B, raise its fader and move the crossfader to transition.

Use unprotected local files. macOS reads formats supported by Core Audio, such as WAV, AIFF, MP3, FLAC and M4A. Windows uses a WAV reader and Media Foundation for compressed files such as MP3, M4A and FLAC. Codec support varies. The limit is 30 minutes per track, with an additional 96 million frame cap on Windows. The track list lasts until you quit.

**SHIFT + CUE** saves a cue point. **CUE** on the deck returns to it and pauses. The jog wheel and waveform seek within a track. TEMPO changes speed and pitch together. TRIM and HI/MID/LOW adjust gain and EQ. Pads, sync, loops, effects and scratching are outside the current feature set.

## Web tabs (experimental)

DeckPort opens the official Apple Music, Yandex Music and SoundCloud websites in separate WebKit (macOS) or WebView2 (Windows) views. Sign in on the service page after checking the host. Availability depends on your region, subscription, browser engine and the provider's current player. Use these features only where permitted by the service and your rights to the music.

- On Windows, **Звук Windows** opens Sound settings. Choose DDJ-400 for web playback. The selection persists after you quit.
- On macOS, choose **Оставить выход Mac** to keep the current audio device. **Через DDJ-400** switches the **whole Mac's default output** to the controller, including sound from other apps.
- Set a nonzero volume on the website. Select **LOAD A** or **LOAD B**, then start playback on the site. Assigned players keep running when hidden. Unassigned players pause when you switch tabs.
- A service can occupy only one deck. The other can hold a local file or a different service. The faders adjust each supported player's volume. If you see **Громкость на сайте**, control volume on the website and do not rely on the fader to mute it.
- On **Деки**, use **Открыть** to return to the service. **Снять** pauses the player, attempts to restore its original volume and frees the deck. A previously loaded local file stays in place. A page reload or restarting DeckPort may reset the queue and position.
- On macOS, **Вернуть выход** restores the previous audio device. DeckPort also attempts this on normal quit or on returning to the deck view with no assigned players, provided the old device is available and the output has not been changed manually. After a forced quit, check macOS Sound settings.

Playback stays inside the service player. DeckPort does not download tracks, capture streams or route web audio through the local mixer. The external browser and Music app are outside DeckPort's controls. The embedded browser may retain cookies and sign-in state locally. Sign out on each site before sharing a computer.

## Development

On macOS, run `./tests/run.sh offline` with Node.js 18+ to check JavaScript, simulated web player levels, WAV decoding and four-channel mixing without using audio hardware. See [Contributing](CONTRIBUTING.md) for hardware and WebKit tests.

## License and credits

DeckPort was developed with assistance from OpenAI Codex. The project is distributed under the [GNU GPL version 3 only](LICENSE), without warranty. The [third-party notices](THIRD_PARTY_NOTICES.md) credit the Mixxx DDJ-400 mapping and describe service and trademark boundaries. DeckPort is independent of the hardware and streaming providers. No music, subscription access or public performance rights are included.
