# Almanak design direction

Chosen by the owner: quiet native Mac.

- Reading: a personal calendar utility, open all day, for anyone with a Mac, iPhone or iPad. Free, with no account of its own.
- Dial: ENERGY 1 / RHYTHM 1 / MOTION 1
- Type: the system font (San Francisco). It matches every other window on the Mac, and its tabular figures keep times aligned.
- Color: system neutrals plus the user's own macOS accent color, used only for "today", the current time and the default button. Event colors are the user's calendar colors, so they carry meaning.
- Contrast: small gray, blue and red text uses the `quiet`, `today` and `problem` colors in `Support.swift`, which stay at 4.5:1 or better. The system's secondary gray does not.
- Narrow events: under 60 points wide they show one small line cut at the edge, and the full text on hover. A broken word is harder to read than a cut one.
- Small windows: the view switcher becomes a menu, so it never leaves the toolbar.
- Keyboard: events and tasks take Tab focus with an accent ring, whatever the Mac's Keyboard navigation setting. The small month and each list are one Tab stop, and the arrow keys move inside them. Space checks a row.
- Selected rows: calendar dots get a white edge and task circles turn white, so they don't vanish on the accent color.
- Motif: the date numeral. It is the largest, lightest figure on each screen, and tabular everywhere else.
- Theme: follows the system light or dark setting.
- Motion: none beyond standard control feedback.
- Not a copy of Fantastical: no shared layout, artwork or wording.

## iPhone

- Same direction and dial. The numeral moves to the left of each day in the agenda.
- Two views, agenda and day. A week grid on a phone leaves about 50 points per day, too narrow to read a title.
- Color: iPhone has no accent color setting, so buttons use a darker blue than the system's, which is too faint for small text (`link` and `action` in `PhoneApp.swift`).
- Fields keep a visible label next to the text.
- Search is its own tab, so it does not take a row from the calendar.

## iPad

- Same direction and dial as the Mac and iPhone. A wide window has the month and calendars at the side and four views, day, week, month and agenda. A narrow one becomes the iPhone app.
- The numeral heads each day of the week and stands in each cell of the month.
- Everything the Mac does by double-click or hover is touch and hold here, because iPad scrolls with the same finger that would drag.
- Bars in the month and all-day rows are 24 points tall, smaller than the 44 used elsewhere, so that a day can show several. Tapping the day itself opens it with full-size rows.
- The four-part view switcher moves from the bar to a row of its own in a narrow window, so it is never dropped.
- Held upright, the sidebar starts hidden, because it cuts event names to a few letters.

## Widgets

- Dial: ENERGY 2 / RHYTHM 2 / MOTION 1. Higher than the app because the owner asked for more expressive widgets, and a widget has to work at a glance from across a desk.
- Nine kinds, each in small, medium and large: Today, Up Next, Day Card, Busy Days, Month, Week Ahead, Day Line, Countdown, Tasks. Each size shows more, never the same thing stretched.
- Motif: the large thin date numeral, as in the app. Countdown gives the same treatment to the time left.
- Style and color are the owner's choice for each widget: Automatic, Light, Dark or Color, with Clay, Leaf, Ocean, Plum or Graphite. One accent per widget, for the weekday, today and Join. On a Color background, calendar colors get a white edge so they stay visible.
- Busy Days uses one color in five strengths, because it shows an amount. The scale is written next to it in the large size.
- Weather is a detail beside the date, never the main thing. Its symbols say what the day is like.
- The designs are Almanak's own. Fantastical's page was a reference for which kinds are useful, not for how they look.
- Gallery previews use the sample data, whose titles say "Sample".
