# Third-party notices

## Mixxx controller mapping

DeckPort has its own Objective-C mixer, MIDI handler and user interface. The DDJ-400 control assignments, LED messages and initial 12-byte SysEx request for control positions were informed by the Mixxx mapping. The request is used in `Sources/MIDI.h` and the controls are implemented in `Sources/main.m`. The Mixxx engine, mapping scripts and binaries are not bundled.

- [Mixxx 2.6.1 DDJ-400 script](https://github.com/mixxxdj/mixxx/blob/2.6.1/res/controllers/Pioneer-DDJ-400-script.js) by Warker, nschloe, dj3730, jusko and tiesjan. Reviewed by Be-ing and Holzhaus.
- [Mixxx 2.6.1 MIDI assignments](https://github.com/mixxxdj/mixxx/blob/2.6.1/res/controllers/Pioneer-DDJ-400.midi.xml) and [controller manual](https://manual.mixxx.org/2.5/en/hardware/controllers/pioneer_ddj_400.html).
- Copyright (C) 2001-2026 Mixxx Development Team. The [upstream license](https://github.com/mixxxdj/mixxx/blob/2.6.1/LICENSE) is GPL-2.0-or-later. DeckPort uses version 3 of the GNU GPL for its distribution. See [LICENSE](LICENSE).

The manufacturer's [DDJ-400 MIDI message list](https://downloads.support.alphatheta.com/software_info/dj-controllers/DDJ-400/DDJ-400_MIDI_Message_List_E1.pdf) documents the controller protocol.

## Platforms and services

DeckPort uses macOS system frameworks or the Windows APIs. The web tabs access third-party sites through WebKit or WebView2. Their pages, catalogs, accounts and playback services remain subject to the providers' own terms. Check the terms applicable in your region before using playback controls or combining sources, especially for public or commercial use.

- [Apple Media Services](https://www.apple.com/legal/internet-services/itunes/) and [Apple developer terms](https://developer.apple.com/support/terms/apple-developer-program-license-agreement/)
- [Yandex Music](https://yandex.ru/legal/music_termsofuse/ru/)
- [SoundCloud](https://soundcloud.com/terms-of-use)

The DeckPort license covers the software. It grants no rights to third-party music, branding or service access. Product names and marks belong to their respective owners and identify compatible devices or websites. DeckPort is independent and has no affiliation with or endorsement from AlphaTheta, Pioneer DJ, Apple, Yandex, SoundCloud or Mixxx.

## Windows build

- [NAudio 2.2.1](https://github.com/naudio/NAudio/tree/v2.2.1) supplies the Core, Midi and Wasapi libraries. See the [MIT license](Windows/NAudio-LICENSE.txt).
- The [Microsoft.Web.WebView2 SDK](https://www.nuget.org/packages/Microsoft.Web.WebView2/1.0.4443.33) provides the WinForms control, managed bindings and native loader. The Windows installer places the package license and notices in the application's `Notices` directory. The [Evergreen Runtime](https://developer.microsoft.com/microsoft-edge/webview2/) is installed separately and managed by Microsoft.
- The [NSIS](https://nsis.sourceforge.io/) installer is built from [Setup.nsi](Windows/Setup.nsi). See the [NSIS license](https://nsis.sourceforge.io/License).
- The controller protocol references above also apply to [Hardware.cs](Windows/Hardware.cs) and [MainWindow.cs](Windows/MainWindow.cs).
