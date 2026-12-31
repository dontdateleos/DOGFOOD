# The front page's figures

`native/App/Resources/Body/front-{male,female}-{white,black}.png`. The shape is MakeHuman's base body, which is
in the public domain (CC0), as packed in the npm package `ara3d-data` 1.4.0. The chest is smoothed to a plain
mannequin on purpose: keep it so.

1. Unpack `ara3d-data` and `three` (0.170, linked here as `three/`), and set `ARA3D` to the first one's `package/assets`.
2. `python3 mesh.py` poses the two bodies (`mesh.json`), `node ren.js` draws their surfaces (`r-*.png`).
3. `python3 light.py` lights them and fades them to mist. Copy the four pictures over.

A newer light on the head, shown to the owner and not in the app yet: `node turn.js` draws the bodies with the face in
true profile (`r-*-prof-n.png`), then `python3 head.py m` and `python3 head.py f` light them (`head-m.png`, `head-f.png`).
The body is lit as `light.py` has it; the head is almost black, with polish just inside the edge of the skull, one long
sweep down the nape, a curve for the ear and one catch of light at the eye. A version with the whole body as fog was turned down.

`strong.py` and `strong.js` do the same for a more muscular man at three builds (a as he is, b stronger, c biggest), for the
owner to pick from: `head.py`'s light, with each build's head a little smaller (its strokes scale with it, 5.5% a step).
The chest stays flat: a bigger one reads wrong from the side.

## The exercise figures

`python3 app-mesh.py` writes the two bodies the app bends itself, `native/App/Resources/Body/body-{male,female}.bin`:
bones, skin, weights and clothes, read by `BodyMesh`. Posing, light and what is held are in the engine
(`native/Engine/Sources/AppCore/Body`). `pose.py`, `poses-run.py`, `pren.js` and `plrun.py` are the first drawings the
look was agreed from; the app does not use them.
