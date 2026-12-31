# The look ("Studio"), the name and the logo

The owner picked all of this from mock-ups. Show a picture before changing any of it.

## Colours

Each tab has one of the owner's poster colours as its band, the same strength in both themes, White and
Studio Black (`Tab.band` in `native/App/Theme.swift`): Train violet 7D17F5, Fuel orange FF5A1F (the
studio's), Recover blue 3F8CF6, Plan lime A9FC4F, Progress magenta D739EE. A page keeps the colour of the tab it was opened from
(everything in Trends is magenta, Charge too).

Everything on top is black, white or one acid accent, C8FF00, the same on every tab (`Theme.acid`). The
owner chose this over a second colour per tab (yellow, lime, blue, mint), which never sat together.

- A lit card (the session you are on, a card opened in place, a chart) is black with white words
  (`theme.lit`). In Studio Black it is the other way round: a light card with a black button.
- The accent marks the button on a lit card, how full something is, and today. Never empty space.
- A main button on a band is acid with black words. On Plan's lime, where acid would not show, it is black.
- Words on a band are white, ink on Plan's lime and Fuel's orange (`theme.on(tab)`, `Tab.darkWords`).
- Outlined buttons on a band are white, ink on lime and orange. Buttons on the paper are black pills.
- The band fades out slowly; a short fade was tried and turned down.
- Settings has no colour. The paywall takes Train's.
- The loud screens (New best, Fuel, Sleep, Session done, share card) are the poster itself: white words, the
  picture and the main button in the accent, the same in both themes (`Theme.moment`). The share
  card's corner stays lime.

## Layout

- Inter at thin weights, a 22 pt side gutter, short labels, no icons on the cards.
- Every tab's label, number, line and buttons sit at the same heights: use `BandHero` and `tabTop`
  (`BandTop.swift`), never a one-off layout.
- The front page (`FrontPageView.swift`) is the one page with no band and no contour lines: paper, a figure near black at the
  head and fading to mist, a few thin numbers each with an acid dot where it belongs on the body, and one lit card. Keep the
  space round the figure empty.
- The exercise figures are the same bodies (`BodyReel.swift`, AppCore `Body/`): near black, the far side going to mist, only the
  working muscle in acid. A smooth mannequin in shorts, always.
- Train is one page, with no Today or Week and nothing to swipe through. The seven days sit under the logo, each
  with its session's short name; the day you are on is a black tile and its card is under it (`TrainDays.swift`).
  A card has its own buttons (`PlanCard.swift`): Start in acid, then Quick log and Change outlined; a day ahead has Swap,
  Remove and Change. Under today's: a session missed and the day it fits on, a spell off, a few days without a gym, or a hot run (`EaseViews.swift`, `HeatReader.swift`). A tap opens it
  where it sits (`PlanCardBack.swift`): today's lifts are changed there, a done session shows what you
  logged and how it compares with last time. Swap asks which day on the days themselves. The week's numbers and
  History are a page on Progress, behind "This week and history" (`WeekPage.swift`): the week said once ("3 of 4
  sessions"), its minutes a day on one lit card (solid done, outline planned), then a row for each thing kept.
- No tab has a Today / Week switch. On Fuel and Recover the week is one lit card under today (`WeekCard.swift`):
  closed, its sentence; a tap opens it in place to a bar a day. In white, a bar is acid where the day reached its
  target, an outline where a night was short.
- Plan › Block is a card a week (`BlockPageView`, words in `BlockWeeks.swift`): the logo tiles say what is done,
  this week is open and lit with each session named, and a tap on another opens that one instead.
- The contour lines drift slowly behind the page. They stop at the cards and filled buttons, and never run
  through UPTEMPO or a tab's big figure (`aboveLines`, `LineHoles.swift`).

## Name and logo

- Uptempo in text, UPTEMPO as the wordmark: Archivo ExtraBold, narrow and upright (the same lettering as the website), kept as outlines
  (`tools/uptempo-word.py`). Cream on the launch screen, white beside the mark at the top of Train.
- The mark is the app icon's four tiles, two squares and two quarter-rounds, for training blocks: one drawing,
  `tools/art/uptempo-icon.svg`, and one shape for the headers, share card, widgets and curtain (`native/Shared/TileMarkShape.swift`).
  The opening animation brings the four tiles in, one a beat, sliding round (`LaunchCurtain.swift`).
- The contour lines were the mark until 24 December 2026. They are a pattern now, behind the pages and on the plan card (inner ring, middle ring, outer arc, top arc), drawn once in
  `tools/art/uptempo-contours.json`. `tools/contour-mark.py` writes the apps' copies and
  `tools/uptempo-mark.mjs` reads it.
- Cream #F3F0E8 on ink #0A0A0A for the icon and launch. Volt #D8FA36 is only for the widgets and the Live
  Activity.
- Icon and launch art come from `tools/build-icon.mjs` and `tools/build-launch.mjs`, into
  `ios/App/App/Assets.xcassets`, which the Swift project uses.
