# Train's figures

**In the app since 2 January 2027** (`studio/`): a man and a woman, both from Blender Studio's Human Base Meshes (CC0, nothing to
credit), rendered with Blender's own Python. They stay smooth, covered mannequins: only the head, shoulders and chest are ever drawn,
fading before the waist, and the woman wears a training top. In one folder with the prepared bodies:
- `go.sh <name> "$(python3 spec.py <male|female> <white|black>)"` renders one picture with the agreed light (`r.py`).
- `reel.py <who> <out> 620 <0…47>` renders the turn it arrives with: 0 from above and towards us, 47 in profile.
- `lit.py still`, then `lit.py film` give them the app's tone: the crown eased, softer and smokier lower down.
- `../film/film.py` (with `FILM` set to the folder holding `lit/`) makes the stills and the eight films, as below.
- `muscles-light.py`, `muscles-pack.py`, `muscles-stand.py <0|1>`: the same look for the whole body in Progress, Muscles, which the engine
  draws itself in shorts (and a top). The first measures the three lamps on a ball, the second writes `BodyLight.swift`, the third
  builds the standing body from the front figure's own, whole: arms and legs easy, plain shorts (and a top), the muscles' places. It
  writes `body-stand-*.bin`.
- `stamps.py <figures> <out>` prints the small squares from the engine's own exercise figures; `gear.cjs` draws the bike and the rower.

What follows is how the earlier ones were made.

`native/App/Resources/Body/front-{male,female}-{white,black}.png`: a man and a woman in profile, near black at the head and
going to mist. Both are smooth mannequins on purpose: keep them so.

- Woman: MakeHuman's base body, in the public domain (CC0), as packed in the npm package `ara3d-data` 1.4.0. Unpack it and
  `three` (0.170, linked here as `three/`), set `ARA3D` to the first one's `package/assets`, then `python3 mesh.py`, `node turn.js`.
  `head.py` lights her: face in true profile, head almost black.
- Man, in `bust/`: Blender Studio's Human Base Meshes, sculpted by artists and in the public domain (CC0), so there is nothing
  to credit: `human-base-meshes-bundle-v1.4.1.zip` from download.blender.org/demo/asset-bundles/human-base-meshes.
  1. `out.py <the .blend>` with Blender's Python (`pip install bpy`) takes the body out (`m.npz`).
  2. `prep.py m` keeps what shows and makes the chest a plain mannequin's.
  3. `node ren.js '[["m-prof","m",1.33,1500,1500,1.02,0.56,0.19]]'` draws the surface (three.js 0.170 linked here as `three/`).
     Turned any further to us, the far side of his chest swells out past his shoulder.
  4. `light.py m` lights it: one calm outline down his back and far side, the shoulder and collarbone kept.
- `python3 app-front.py <the man's folder> <the woman's folder> <out>` lights both for both themes, fades the bottom away and
  writes the four pictures.
- `python3 train-tone.py <out>` then gives them the warm tone measured from the owner's reference picture (`w-*.png`). The ones in
  the app now are the calm face below, `face/violet.py`'s for White, and the same in grey for Black.

## The face in the app

`face/`: the eyes shut and the head up (4 degrees), the jaw as it was (`bow.py`'s millimetres make it stronger); brow, nose, lips and ear lit from the
bodies' own shape. `face.py` closes the lids in the picture of the surface (pulling the sculpture's own lids down made him
frown). In one folder with `light.py` and `three/`; `<from>` holds the man's `m.pos`, `m.idx`, `m.json` and the woman's `mesh.json`:
- `python3 bow.py m -4 0 <from>/`, `python3 bow.py f -4 0 <from>/` (the one picked: no change to the jaw)
- `LID=1,0,0,0 node renl.js '[["m-face","m",1.33,3000,3000,1.02,0.56,0.19],["m-prof","m",1.33,1500,1500,1.02,0.56,0.19]]'`
- `node turnl.js` with `f-face` (2600 by 3000, `n`) and `r-f-prof-n`, `r-f-prof-p` (1300 by 1500, `n` and `p`), each
  `[name,[1,0,0,0],"f",1.2566,w,h,1.02,0.56,mode,0,0.2356]`
- `python3 bake.py male`, `python3 bake.py female` (into `o/`), then `train-tone.py o`. `pages.py` draws the three simpler
  first screens for Train; `now.png` there is a screenshot of the app.

## The figure that moves

`native/App/Resources/Body/figure-{male,female}-{white,black}-{in,on}.mp4`: `in` is the camera coming down (4.9 s), `on` one
breath with the camera still (6 s, goes round). Each frame holds the colours over their cover; `LiveFigure.swift` joins them.
The man's 84 angles come from `spin/`, the woman's from `film/woman.sh`. In `film/`, with `FILM` set to their folder:
`lit.py <who> <angle>…` for each (the light: from behind, both themes, into `lit/`), `film.py cover <who> <ink> <out.png>` for the still
it ends on (`front-<who>-<ink>.png`, in place of the ones `train-tone.py` made), `film.py part <who> <ink> <in|on> <k> <n>` for the frames, `film.py enc <who> <ink> <in|on>`.
Look at `film.py still` first. The stills above stay: the app falls back to them.

## The exercise figures

`python3 app-mesh.py` writes the two bodies the app bends itself, `native/App/Resources/Body/body-{male,female}.bin`:
bones, skin, weights and clothes, read by `BodyMesh`. Posing, light and what is held are in the engine
(`native/Engine/Sources/AppCore/Body`). `pose.py`, `poses-run.py`, `pren.js` and `plrun.py` are the first drawings the
look was agreed from; the app does not use them.
