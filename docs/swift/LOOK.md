# The look ("Studio"), the name and the logo

The owner picked all of this from mock-ups. Show a picture before changing any of it.

## Colours

Each tab has one of the owner's poster pairs, the same strength in both themes, White and Studio Black
(`Tab.band` and `Tab.pop` in `native/App/Theme.swift`).

| Tab | Band | Second colour |
|---|---|---|
| Train | violet 7D17F5 | yellow FAFE55 |
| Fuel | orange FF5A1F, the studio's | lime ABFA4F |
| Recover | blue 3F8CF6 | yellow FAFE55 |
| Plan | lime A9FC4F | blue 102DE1 |
| Progress | magenta D739EE | mint 76F6CD |

- Words on a band are white, ink on Plan's lime and Fuel's orange (`theme.on(tab)`, `Tab.darkWords`).
- The second colour goes on the main buttons and on things that are already filled, never on empty space.
- Outlined buttons on a band are white, ink on lime and orange. Buttons on the paper are black pills.
- The band fades out slowly; a short fade was tried and turned down.
- Settings has no colour. The paywall takes Train's.
- The loud screens (New best, Fuel, Sleep, Session done, share card) are the poster itself: white words, the
  picture and the main button in the second colour, the same in both themes (`Theme.moment`). The share
  card's corner stays lime.

## Layout

- Inter at thin weights, a 22 pt side gutter, short labels, no icons on the cards.
- Every tab's label, number, line and buttons sit at the same heights: use `BandHero` and `tabTop`
  (`BandTop.swift`), never a one-off layout.
- Train's sessions are cards, on Today and on Week (`PlanCard.swift`). The one you are on is lit in Train's
  second colour and has its own filled button. A card shows the workout's name; a tap turns it over
  (`PlanCardBack.swift`). Today's lifts are changed there, on either page; a done session's back is what you
  logged and how it compares with last time. The session is never listed again under the card.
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
