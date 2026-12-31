# Train's figures

`native/App/Resources/Body/front-{male,female}-{white,black}.png`: a man and a woman in profile, near black at the head and
going to mist. Both are smooth mannequins on purpose: keep them so.

- Woman: MakeHuman's base body, in the public domain (CC0), as packed in the npm package `ara3d-data` 1.4.0. Unpack it and
  `three` (0.170, linked here as `three/`), set `ARA3D` to the first one's `package/assets`, then `python3 mesh.py`, `node turn.js`.
  `head.py` lights her: face in true profile, head almost black.
- Man, in `bust/`: Blender Studio's Human Base Meshes, sculpted by artists and in the public domain (CC0), so there is nothing
  to credit: `human-base-meshes-bundle-v1.4.1.zip` from download.blender.org/demo/asset-bundles/human-base-meshes.
  1. `out.py <the .blend>` with Blender's Python (`pip install bpy`) takes the body out (`m.npz`).
  2. `prep.py m` keeps what shows and makes the chest a plain mannequin's.
  3. `node ren.js '[["m-prof","m",1.18,1500,1500,1.02,0.56,0.34]]'` draws the surface (three.js 0.170 linked here as `three/`).
     Turned any further to us, the far side of his chest swells out past his shoulder.
  4. `light.py m` lights it: one calm outline down his back and far side, the shoulder and collarbone kept.
- `python3 app-front.py <the man's folder> <the woman's folder> <out>` lights both for both themes, fades the bottom away and
  writes the four pictures.
- `python3 train-tone.py <out>` then gives them the warm tone measured from the owner's reference picture (`w-*.png`). The two
  white ones in the app are these; the black ones are still `app-front.py`'s.

## The new face (drawn, not in the app yet)

`face/`: closed eyelids, brow, nose, lips and ear, lit from the bodies' own shape. In one folder with the man's `m.*` and
`m-prof.png`, the woman's `mesh.json` and `r-f-prof-*.png`, `light.py` and `three/`:
- `LID=1.22,.0008,0,0 node renl.js '[["m-face","m",1.18,3000,3000,1.02,0.56,0.34]]'`
- `node turnl.js '[["f-face",[1.25,0.0025,0.0012,0],"f",1.2566,2600,3000,1.02,0.56,"n",0,0.2356]]'`
- `python3 bake.py male`, `python3 bake.py female` (into `o/`), then `train-tone.py o`. `pages.py` draws the three simpler
  first screens for Train; `now.png` there is a screenshot of the app.

## The exercise figures

`python3 app-mesh.py` writes the two bodies the app bends itself, `native/App/Resources/Body/body-{male,female}.bin`:
bones, skin, weights and clothes, read by `BodyMesh`. Posing, light and what is held are in the engine
(`native/Engine/Sources/AppCore/Body`). `pose.py`, `poses-run.py`, `pren.js` and `plrun.py` are the first drawings the
look was agreed from; the app does not use them.
