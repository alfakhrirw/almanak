# Almanak

A free calendar for the Mac, iPhone and iPad. It shows the calendars already on your device, such as iCloud, Google and Exchange, together with your tasks from Reminders.

- Type an event or task in English or Indonesian: "Lunch with Rani Thursday 12.30" or "Futsal setiap Kamis jam 8 malam"
- Day, week, month and agenda views, calendar sets, and search
- Offer Times: pick free times and send them as a message
- Nine widgets in small, medium and large

Almanak has no server and no account of its own. It contacts one outside service itself, and only if you set up the weather, as described below.

It is an early version. It has been tested in simulators and on one Mac. It opens on a real iPhone, but its features haven't been tested there yet, and it hasn't run on a real iPad.

## Download for the Mac

1. Get the zip from the [latest release](https://github.com/alfakhrirw/almanak/releases/latest) and open it
2. Move Almanak to your Applications folder and open it. macOS says it can't check the app, because Almanak isn't registered with Apple, which costs money every year. Close that message
3. Open System Settings, then Privacy & Security, scroll down and choose Open Anyway. [Apple explains this step](https://support.apple.com/guide/mac-help/open-a-mac-app-from-an-unidentified-developer-mh40616/mac). Do it only if you trust this page. You can also build the app yourself, as described below

macOS may ask for calendar access again after you install a newer version.

## What you need

- To run it: macOS 15, iOS 18 or iPadOS 18, or later
- To build it: a Mac with Xcode. It was built with Xcode 27.3
- For an iPhone or iPad, a free Apple ID in Xcode is enough to install it, but Apple lets such an app open for only 7 days. After that, install it again from Xcode

## Mac

- Build the app with its widgets: `scripts/make-app.sh`, which creates `build/Almanak.app`
- Build the zip for a release, for Apple and Intel chips: `scripts/make-app.sh download`
- Sample data: `open -n build/Almanak.app --args --demo`
- Interface check, with the screen unlocked and the Mac left alone for two minutes: `scripts/make-app.sh debug`, then `build/Almanak.app/Contents/MacOS/Almanak --demo --self-check <folder>`. Add `--more` for the second half

## iPhone and iPad

- Open `Almanak.xcodeproj` and run the `AlmanakPhone` scheme. For your own device, choose your team under Signing & Capabilities for both `AlmanakPhone` and `AlmanakWidgets`. Do this in the Xcode window at least once, because `xcodebuild` alone doesn't register the app group the widgets need. If Xcode says an identifier is taken, change `id.almanak` to a name of your own. The app and its widgets share settings through an app group, whose name includes your team, so it is always your own
- Interface tests in a simulator: `scripts/test-phone.sh`. It waits if another test run is using the same simulator
- `testRealCalendar` and `testWidgets` use the simulator's own calendar and are skipped until access is allowed there. `testWidgets` also removes every Almanak widget from that simulator
- Sample data: the `--demo` launch argument

## Code

- `Sources/AlmanakCore`: parser, layout and free-time logic. Tests: `scripts/swift.sh test`
- `Sources/Shared`: calendars, tasks, settings and text formats, used by both apps and the widgets
- `Sources/AppShared`: the model, editors and Offer Times, used by both apps
- `Sources/Almanak` (Mac), `Sources/iPhone` (iPhone and iPad, whose own views start with `Pad`), `Sources/Widgets`
- `DESIGN.md` records the design direction
- `scripts/draw-icon.swift` draws the app icon

The Mac app is built by `Package.swift`. Xcode builds the iPhone and iPad app and all widgets. The Mac widgets have a target of their own, `AlmanakMacWidgets`, with the same code.

## Widgets and new invitations

- On the Mac, Almanak asks every account for news about once a minute while it runs, also with its window closed, and updates the widgets when something they show changes (`Sources/Shared/WidgetNews.swift`)
- Each widget also looks for itself: every 15 minutes from 8 to 20, every 30 minutes for two hours on either side, and hourly at night (`WidgetSchedule.swift`). The system allows about 40 to 70 updates a day for each widget and decides the exact moment
- The iPhone app also asks iOS for a background check. iOS decides whether and when
- Instant updates on a closed iPhone need a server that Google or Microsoft notifies, which then notifies the phone. There is none

## Weather

- From [Open-Meteo.com](https://open-meteo.com/), under CC BY 4.0. It is free without a key for apps without ads or subscriptions, up to 10,000 requests a day
- Only the name typed in the search and the chosen city's coordinates are sent. A forecast is kept for three hours

## Licence

Almanak is free software under the [GNU General Public License, version 3](LICENSE). You may use, change and share it. If you share a version of your own, share its source under the same licence. It comes without any warranty.
