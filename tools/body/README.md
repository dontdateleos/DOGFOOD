# The front page's figures

`native/App/Resources/Body/front-{male,female}-{white,black}.png`. The shape is MakeHuman's base body, which is
in the public domain (CC0), as packed in the npm package `ara3d-data` 1.4.0. The chest is smoothed to a plain
mannequin on purpose: keep it so.

1. Unpack `ara3d-data` and `three` (0.170, linked here as `three/`), and set `ARA3D` to the first one's `package/assets`.
2. `python3 mesh.py` poses the two bodies (`mesh.json`), `node ren.js` draws their surfaces (`r-*.png`).
3. `python3 light.py` lights them and fades them to mist. Copy the four pictures over.

## The new bust (shown to the owner, not in the app yet)

`bust/` draws it from Blender Studio's Human Base Meshes, sculpted by artists and in the public domain (CC0), so there is
nothing to credit: `human-base-meshes-bundle-v1.4.1.zip` from download.blender.org/demo/asset-bundles/human-base-meshes.

1. `out.py <the .blend>` with Blender's Python (`pip install bpy`) takes the realistic man and woman out (`m.npz`, `f.npz`).
2. `prep.py m` and `prep.py f` keep what shows and make the chest a plain mannequin's: keep it so.
3. `node ren.js '[["m-prof","m",1.10,1500,1500,1.02,0.56,0.42],["f-prof","f",1.10,1500,1500,1.02,0.56,0.42]]'` draws the
   surface (three.js 0.170 linked here as `three/`), face in profile and shoulders turned a little to us.
4. `light.py m` and `light.py f` light it (`head-m.png`, `head-f.png`): the head almost black, polish just inside the edge of
   the skull, a sweep down the nape, a curve for the ear, one catch at the eye; the body softer and paler as it falls.

## The exercise figures

`python3 app-mesh.py` writes the two bodies the app bends itself, `native/App/Resources/Body/body-{male,female}.bin`:
bones, skin, weights and clothes, read by `BodyMesh`. Posing, light and what is held are in the engine
(`native/Engine/Sources/AppCore/Body`). `pose.py`, `poses-run.py`, `pren.js` and `plrun.py` are the first drawings the
look was agreed from; the app does not use them.
