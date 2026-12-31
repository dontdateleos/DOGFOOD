# The front page's figures

`native/App/Resources/Body/front-{male,female}-{white,black}.png`. The shape is MakeHuman's base body, which is
in the public domain (CC0), as packed in the npm package `ara3d-data` 1.4.0. The chest is smoothed to a plain
mannequin on purpose: keep it so.

1. Unpack `ara3d-data` and `three` (0.170, linked here as `three/`), and set `ARA3D` to the first one's `package/assets`.
2. `python3 mesh.py` poses the two bodies (`mesh.json`), `node ren.js` draws their surfaces (`r-*.png`).
3. `python3 light.py` lights them and fades them to mist. Copy the four pictures over.

## The exercise figures

`python3 app-mesh.py` writes the two bodies the app bends itself, `native/App/Resources/Body/body-{male,female}.bin`:
bones, skin, weights and clothes, read by `BodyMesh`. Posing, light and what is held are in the engine
(`native/Engine/Sources/AppCore/Body`). `pose.py`, `poses-run.py`, `pren.js` and `plrun.py` are the first drawings the
look was agreed from; the app does not use them.
