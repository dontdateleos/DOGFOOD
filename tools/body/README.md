# The front page's figures

`native/App/Resources/Body/front-{male,female}-{white,black}.png`. The shape is MakeHuman's base body, which is
in the public domain (CC0), as packed in the npm package `ara3d-data` 1.4.0. The chest is smoothed to a plain
mannequin on purpose: keep it so.

1. Unpack `ara3d-data` and `three` (0.170, linked here as `three/`), and set `ARA3D` to the first one's `package/assets`.
2. `python3 mesh.py` poses the two bodies (`mesh.json`), `node ren.js` draws their surfaces (`r-*.png`).
3. `python3 light.py` lights them and fades them to mist. Copy the four pictures over.

## The exercise figures in this style (drawings only, not in the app)

`pose.py` bends the same bodies to the app's own poses (`spec/figures.json`, the side-on rigs; not yet the
three-dimensional or front-on ones), in fitted shorts and top, with the working muscles marked. `python3 poses-run.py`
writes the poses, `node pren.js` draws them, `python3 plrun.py squat squat.png` lights one.
