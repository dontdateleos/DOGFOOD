# The look ("Studio"), the name and the logo

The owner picked all of this from mock-ups. Show a picture before changing any of it.

## Colours

Each tab has one of the owner's poster colours as its band, the same strength in both themes, White and
Studio Black (`Tab.band` in `native/App/Theme.swift`): Train violet 7D17F5 (not on Train's own page, which is white to black: see Layout), Fuel orange FF5A1F (the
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
- In White the five tabs have no band but a wash (`Wash.swift`; owner, 31 December 2026): one gradient from edge to edge, a deep
  shade of the tab's colour, the colour itself, then a pale tint the rest of the page stands on. Small dots on it have a thin
  white ring, and Plan's main button is black. Studio Black still has the bands: draw its washes and show them first.
- Settings has no colour. The paywall takes Train's.
- The loud screens (New best, Fuel, Sleep, Session done, share card) are the poster itself: white words, the
  picture and the main button in the accent, the same in both themes (`Theme.moment`). The share
  card's corner stays lime.

## Layout

- Inter at thin weights, a 22 pt side gutter, short labels, no icons on the cards.
- Fuel, Recover, Plan and Progress open on one first screen, the same on each (owner, 31 December 2026): use `TabFirst`
  (`TabFront.swift`, words in AppCore's `TabFront`), never a one-off layout. The tab's wash (in Black
  its band, solid for the top third and gone by the numbers), a headline in two rows, one line, one picture in white (Fuel's three tanks, Charge's week, the
  block's tiles, a measure's 28 readings), up to four thin numbers and one action with an acid button. No cards there: a
  number opens in the picture's place, or its page. The cards are under the first screen.
- On a chart the last value's dot is plain green, yellow or red (`Standing`), with its word in the number under it. Where there is
  nothing to judge it by (weight, too few days) there is no dot.
- Train is the neutral tab (owner, 31 December 2026): in White it goes from white, behind the figure, to black, from the row of
  numbers down, and everything on the black is Studio Black's own (`theme.low`). The first screen shows everything at a glance
  (`TrainFront.swift`): a headline, a figure warm black at the head and fading to mist, Charge, sleep, sessions and resting
  beside it, each level with its yellow dot, then calories, protein, water and weight in a smaller row, the day's session with
  Start in acid, and the seven days. The contour lines are behind the figure only, clear of every word (`TrainLines`).
- The dots on the body are all one small flat yellow, FFD60A, with no glow (`BodyDot`; a glow went muddy on the dark body): they say where, never how well. Beside a number a
  plain dot in green, yellow or red always has its word (`Standing`, `StandingWord`).
- The exercise figures are the same bodies (`BodyReel.swift`, AppCore `Body/`): near black, the far side going to mist, only the
  working muscle in acid. A smooth mannequin in shorts, always.
- Train has no Today or Week and nothing to swipe through. A tap on a day puts its session on the first screen
  (`TrainDays.swift`): Start in acid today, Open, Swap or Change outlined on other days. A tap on the session's name goes down to
  what is in it, under the days: the smaller buttons (Quick log, Change, Remove), then the lifts, changed there, or what you
  logged and how it compares (`PlanCardBack.swift`). A session missed, a spell off, a few days without a gym or a hot
  run comes first there (`EaseViews.swift`, `HeatReader.swift`). Swap asks which day on the days themselves. The week's numbers and
  History are a page on Progress, behind "This week and history" (`WeekPage.swift`): the week said once ("3 of 4
  sessions"), its minutes a day on one lit card (solid done, outline planned), then a row for each thing kept.
- No tab has a Today / Week switch. On Fuel and Recover the week is one lit card under today (`WeekCard.swift`):
  closed, its sentence; a tap opens it in place to a bar a day. In white, a bar is acid where the day reached its
  target, an outline where a night was short.
- Plan › Block is a card a week (`BlockPageView`, words in `BlockWeeks.swift`): the logo tiles say what is done,
  this week is open and lit with each session named, and a tap on another opens that one instead.
- The contour lines drift slowly behind the page. They are faint behind the tabs, and stop at the cards
  and filled buttons (`aboveLines`, `LineHoles.swift`).

## Name and logo

- Uptempo in text, UPTEMPO as the wordmark: Archivo ExtraBold, narrow and upright (the same lettering as the website), kept as outlines
  (`tools/uptempo-word.py`). Cream on the launch screen, white beside the mark on the first screen of set-up.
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
