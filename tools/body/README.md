# The front page's figures

`native/App/Resources/Body/front-{male,female}-{white,black}.png`. The shape is MakeHuman's base body, which is
in the public domain (CC0), as packed in the npm package `ara3d-data` 1.4.0. The chest is smoothed to a plain
mannequin on purpose: keep it so.

1. Unpack `ara3d-data` and `three` (0.170, linked here as `three/`), and set `ARA3D` to the first one's `package/assets`.
2. `python3 mesh.py` poses the two bodies (`mesh.json`), `node ren.js` draws their surfaces (`r-*.png`).
3. `python3 light.py` lights them and fades them to mist. Copy the four pictures over.

## The new figures (shown to the owner, not in the app yet)

The owner chose the real model for the man and kept our own body for the woman.

- Woman: `node turn.js`, then `head.py`. The body above with its face in true profile and the head lit almost black.
- Man, in `bust/`: Blender Studio's Human Base Meshes, sculpted by artists and in the public domain (CC0), so there is nothing
  to credit: `human-base-meshes-bundle-v1.4.1.zip` from download.blender.org/demo/asset-bundles/human-base-meshes.
  1. `out.py <the .blend>` with Blender's Python (`pip install bpy`) takes the body out (`m.npz`).
  2. `prep.py m` keeps what shows and makes the chest a plain mannequin's: keep it so.
  3. `node ren.js '[["m-prof","m",1.18,1500,1500,1.02,0.56,0.34]]'` draws the surface (three.js 0.170 linked here as `three/`).
     Turned any further to us, the far side of his chest swells out past his shoulder.
  4. `light.py m` lights it (`head-m.png`): one calm outline down his back and far side, the shoulder and collarbone kept.

## The exercise figures

`python3 app-mesh.py` writes the two bodies the app bends itself, `native/App/Resources/Body/body-{male,female}.bin`:
bones, skin, weights and clothes, read by `BodyMesh`. Posing, light and what is held are in the engine
(`native/Engine/Sources/AppCore/Body`). `pose.py`, `poses-run.py`, `pren.js` and `plrun.py` are the first drawings the
look was agreed from; the app does not use them.
