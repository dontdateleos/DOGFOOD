# The look ("Studio"), the name and the logo

The owner picked all of this from mock-ups. Show a picture before changing any of it.

## Colours

Each tab has one of the owner's poster colours as its band, the same strength in both themes, White and
Studio Black, where it is a glow (`Tab.band` in `native/App/Theme.swift`): Train violet 7D17F5 (its page in White is a violet wash: see Layout), Fuel orange FF5A1F (the
studio's), Recover blue 3F8CF6, Plan lime A9FC4F, Progress magenta D739EE. A page keeps the colour of the tab it was opened from
(everything in Trends is magenta, Charge too).

Everything on top is black, white or one acid accent, C8FF00, the same on every tab (`Theme.acid`). The
owner chose this over a second colour per tab (yellow, lime, blue, mint), which never sat together.

- A lit card (the session you are on, a card opened in place, a chart) is black with white words
  (`theme.lit`). In Studio Black it is the other way round: a light card with a black button.
- The accent marks the button on a lit card, how full something is, and today. Never empty space.
- A main button on a band is acid with black words. On Plan's lime, where acid would not show, it is black.
- In White, words on a band are white, ink on Plan's lime and Fuel's orange (`theme.on(tab)`, `Tab.darkWords`). White words on those two
  do not read: asked and turned down.
- Outlined buttons on a band are white, ink on lime and orange. Buttons on the paper are black pills.
- The band fades out slowly; a short fade was tried and turned down.
- In White the five tabs have no band but a wash (`Wash.swift`; owner, 31 December 2026): one gradient from edge to edge, a deep
  shade of the tab's colour, the colour itself, then a pale tint the rest of the page stands on. Small dots on it have a thin
  white ring, and Plan's main button is black.
- In Studio Black (owner, 1 January 2027, "I like 3") no page has a solid top: the page is black and the tab's colour is a soft glow
  behind the first screen or the page's title (`Glow` in `BandTop.swift`). Words on it are white on all five tabs, buttons acid,
  and Plan's done tiles lime.
- Settings has no colour. The paywall takes Train's.
- Settings opens on five rows, each with one line saying what is inside (You, Phone and watch, Look, Your data, Account), and two
  quiet links. A goal's page and a skill's page stand on Plan's wash (`WashPage.swift`): the name large, the figure, one line,
  one button, and the rest behind a row that opens in place.
- The loud screens (New best, Fuel, Sleep, Session done, share card) are the poster itself: white words, the
  picture and the main button in the accent, the same in both themes (`Theme.moment`). The share
  card's corner stays lime.

## Layout

- Urbanist for headlines and big numbers, Inter for small words and for anything that ticks (Urbanist's digits are not one width); `Theme.swift` picks by size. A 22 pt side gutter, short labels, no icons on the cards, no coloured boxes behind numbers.
- Fuel, Recover, Plan and Progress open on one first screen, the same on each (owner, 31 December 2026): use `TabFirst`
  (`TabFront.swift`, words in AppCore's `TabFront`), never a one-off layout. The tab's wash (in Black
  its glow), a headline in two rows, one line, one picture in white (Fuel's three tanks, Charge's week, the
  block's tiles, a measure's 28 readings), up to four thin numbers and one action with an acid button. No cards there: a
  number opens in the picture's place, or its page. The cards are under the first screen.
- A chart has one soft band for the good range and a plain white dot on its last value. Green, yellow and red (`Standing`) are only the
  small dots beside the words under it.
- Progress, Muscles (`MusclesPage.swift`; owner, 1 January 2027) is the whole body: each muscle dark at no sets and lime by how near it
  is to its range, three named beside it, the one most behind under them. It turns under a finger (`BodyTurner.swift`, AppCore
  `BodyStand`); a muscle tapped opens in the picture's place, and "All muscles" opens the list under it.
  It is Train's figure head to foot: the same three lamps behind it (`BodyLight`), its front dark, eyes shut, always in
  plain shorts (and a top). It is that figure's own body, never the exercise one with parts laid on it. The light is the tab's colour, pale; it runs over a lit muscle, never stops at it.
- Train's first screen (`TrainFront.swift`, `TrainView.swift`; owner, 1 January 2027, "keep A") is one violet ground in White, the
  black one in Studio Black: a headline, a large figure with eyes shut and head up, and sleep, Charge and resting heart rate beside it,
  each level with its soft orange dot: the number, its name with a small striped symbol, one quiet word, no coloured dot. Under it the
  day's session beside its printed square, with Start in acid and a round plus, the next two sessions as a list with smaller squares, and the week's count with "See the week", which opens the seven days in place.
  No food there. The contour lines are very light and behind everything, the whole way down (`TrainLines`).
  The symbols (`FrontMarks.swift`; 2 January 2027) are solid shapes cut by lines that thicken downwards: sleep a sun going down and the
  heart in ink, Charge a sun in orange that fills from the foot to the real number. The squares are orange print with our figure cut
  out, so the page shows through; the figure does what the session is (`Stamp`), the woman when she is picked, and a session with no true
  picture has none. No dithered symbols or dots, no outlines, no icons anywhere else: asked and turned down.
  The figure is lit from behind, its front dark. It does not turn: it breathes, and the lines swell a little with each breath.
- The app opens on its own curtain only, no studio opening. Each tab's contour lines draw themselves in once, the first time that tab is
  seen after the app opens; after that they are simply there (`ContourLayer`).
- The lifts can be logged two ways, and the last one used is kept: the cards (`LogSheetView.swift`), or one set at a time
  (`LogOneView.swift`): white words on Train's ground (dark violet in White, black in Studio Black). The lift's name, the lift acted
  out large (a tap opens How to), and its sets on a wheel: the one you are on large in the middle, done ones rolled up above it, the
  rest fainter below, a circle on each to log it or take it back. A spin never changes a number; the two you can tap are underlined,
  and a lift with no weight yet says "Add kg". One acid button, the rest as one small line under it, and everything else behind the
  three dots. With Reduce Motion it does not roll. One sheet and one way of logging under both.
- The plus opens the one Add sheet (`AddSheet`): a session on any day, a quick log, then Not feeling 100%? and No gym?. Nothing
  else on the page changes the week. A tap on the session's name opens what is in it, in place.
- Someone new (`OnboardingView.swift`, `TourView.swift`): the first run is white words on dark violet in both themes, answers as plain
  rows. Once the first week is built, three steps light up part of the real Train page (session, plus, numbers), then each other tab says
  one line the first time it is opened. Settings, How it works, plays it again. Keep it at three.
- The dots on the body are all one soft orange light (`BodyDot`; FF6214, FF8228 in Studio Black): they say where, never how well. Beside a number a
  plain dot in green, yellow or red always has its word (`Standing`, `StandingWord`).
- The exercise figures are the same bodies (`BodyReel.swift`, AppCore `Body/`): near black, the far side going to mist, only the
  working muscle in acid. A smooth mannequin in shorts, always.
- Train has no Today or Week and nothing to swipe through. In the open week a tap on a day puts its session on the first screen
  (`TrainDays.swift`): Start in acid today, Open, Swap or Change outlined on other days. With the session open come the smaller
  buttons (Quick log, Change, Remove), then the lifts, changed there, or what you logged and how it compares (`PlanCardBack.swift`). A session missed, a spell off, a few days without a gym or a hot
  run comes first there (`EaseViews.swift`, `HeatReader.swift`). Swap asks which day on the days themselves. The week's numbers and
  History are a page on Progress, behind "This week and history" (`WeekPage.swift`): the week said once ("3 of 4
  sessions"), its minutes a day on one lit card (solid done, outline planned), then a row for each thing kept.
- No tab has a Today / Week switch. Under the first screen of Fuel and Recover there are no cards, only plain rows
  (`OpenRow.swift`, words in AppCore `PageRows.swift`): a name, one quiet line, a value, a chevron and a thin rule. A tap
  opens a row where it is, one at a time; a row with nothing to say is not there. The week's bars are in ink on the page:
  full where a day reached its target, fainter where not, an outline where a night was short (`DayBars.swift`).
- Today's Charge is a page: the number and its word, one sentence (`ChargeStory.swift`), one bar split the same way, three rows.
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
