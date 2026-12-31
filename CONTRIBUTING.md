# Contributing to DeckPort

Bug reports and pull requests in English or Russian are welcome. For a reproducible report, include the macOS version, CPU architecture, controller, audio output, steps, expected result and actual result. For a web issue, mention the service and whether the deck was assigned. Use a short local file you have the right to use when reproducing audio problems.

Keep private information out of public issues and commits. Remove account names, cookies, tokens, file paths, device identifiers, playback history and artwork from logs and screenshots. Do not upload tracks or recordings.

## Project layout

- `Sources/Engine.h` decodes local files and mixes four Core Audio output channels.
- `Sources/MIDI.h` connects the controller. `Sources/main.m` handles AppKit, routing, MIDI actions and the local UI bridge.
- `Sources/Players.h` manages WebKit views and their deck assignments. `UI/level.js` and `UI/transport.js` run on supported player pages.
- `UI/index.html`, `app.js` and `style.css` implement the local interface.

Keep the local UI bridge isolated from service pages. Keep network calls, memory allocation and blocking work out of the audio render callback.

## Build and test

On macOS, install Xcode Command Line Tools and Node.js 18 or later. No npm packages are required. Start with the two commands below.

```sh
./build.sh
./tests/run.sh offline
```

The offline checks generate silent WAV data in `.build/`, mix sample values in memory and use simulated web controls. They do not open audio hardware or contact streaming services.

For the following optional checks, quit DeckPort and stop other audio first. Lower the controller's master and headphones levels.

| Command | Requirements and side effects |
| --- | --- |
| `ruby scripts/probe.rb` | Lists local MIDI and audio devices. Requires Ruby with Fiddle. |
| `./tests/run.sh` | Opens the DDJ-400 for silent output and requests MIDI control positions. |
| `./tests/run.sh background` | Plays two silent local WAV fixtures in hidden WebKit views. Requires a graphical session. |
| `./tests/run.sh ui` | Requires a DDJ-400, a graphical session and internet access. Visits two service pages using temporary website data stores and exercises the volume controls. Saves test snapshots under `.build/`. |

The separate routing check below **temporarily changes the system output**. Run it only with an idle output device other than the controller selected. Verify the output afterwards in macOS Sound settings.

```sh
scripts/cc.sh -Wl,-headerpad,0x1000 tests/routing.m -o .build/route
.build/route
```

In a pull request, describe the change, list the checks you ran and identify any hardware or service behavior you could not verify. Include attribution and license details for third-party material. Contributions are distributed under [GPL-3.0-only](LICENSE).

## Installers

Run `./scripts/package-mac.sh` in a clean macOS checkout with Xcode Command Line Tools to build a universal package for Intel and Apple silicon. The script checks both architectures, extracts the package, verifies the application signature and compares the payload to the staged bundle. The local `native` option builds for the current machine.

For Windows x64, see [build and installer checks](docs/Windows.md#build-on-windows). Run both workflows when changing `UI/`. Automated checks use local fixtures and cannot confirm account access, the hardware headphone path or provider-specific playback.
