# P1 sprite-bake evidence

**Status: original P1 is merged in PR #298; the focused provenance follow-up passes the full shared check and independent source recheck.** [#279](https://github.com/RonildoBraga/lauder/issues/279) tracks the resumed bounded exporter pilot. The [recipe and reproduction instructions](../../sprites/README.md) define its scope. The active game still uses 3D mannequins; no sprite presenter, production art, adoption, phone measurement or new release is established here.

## Failed packing gate and bounded refinement

The actual assembled sword reaches 1.8 m from the actor. Unioning every heading into one canvas per clip made idle/slash 314 × 189 px and run 314 × 200 px at the 128 reference tier. All 208 frames require 50,702,208 raw cell bytes and **51,214,656 allocated RGBA8 page bytes**, exceeding the 32 MiB gate. Export stopped before rendering or publication. The failed recipe/pose/packing evidence remains private.

The [recorded disposition](https://github.com/RonildoBraga/lauder/issues/279#issuecomment-7254507745) retains all samples and resolution, using one pose-union canvas per clip and heading. Its 24 fixed groups share world scale and ground origin, with explicit pivots and no per-frame fitting. The actual published 128-tier set has two pages, **2024 × 1928** and **1992 × 1432**, totalling **27,019,264 RGBA8 bytes (25.77 MiB)**. A potential decoded CPU copy costs another 27,019,264 bytes. Neither figure measures GPU allocation or residency.

## Actual full capture

A fresh headless Blender 5.3.0 process (build `02f0899d78e3`) rendered all **208 frames** against the integrated gameplay source at `25ad66a`: eight idle stills, 96 run samples and 104 slash samples. The generated [manifest](../../apple/sources/content/sprites/mannequin-atlas.json) binds the exact 23 source/tool inputs, dependency hashes, Swift 6.4.2 toolchain, actual render settings and output hashes. The two PNGs contain 823,497 and 610,631 encoded bytes. Their compressed file sizes are separate from texture memory.

Numeric camera/landmark projection differs by at most **0.000174 px** from the independent world-basis calculation. Every frame is nonempty and has at least three pixels of alpha-free canvas border. The maximum right-grip residual is below 0.000001 m, horizontal ROOT displacement is zero and the lowest proxy corner is within 0.000001 m of the ground. These are sampler/capture checks, not an actual Runtime Stage/card parity measurement.

Saved source SHA-256 remains `3d66ed6b160f748edd7093667f219970151354f40c7b8a64662b5620c37830b8` before and after capture; the actual relative original library remains `7abc47d922621f1685522083afee445927f3625f86b2c19eb7077f437703a4b8`. Read-only snapshots of the separate artist session before and after both full captures match: its unnamed file, clean state, frame and object count are unchanged. No authoring file was saved.

The 256-tier offline comparison also rendered all 208 frames. It needs seven pages and **101,513,344 RGBA8 bytes (96.81 MiB)** and was not published. Matching alpha bounds through the exact 2× scale and fixed pivots differs by at most one 128-tier pixel. This comparison preserves sampling and world scale; it is not a second runtime tier or a residency result.

## Visual inspection

The implementer inspected all eight headings and all 208 poses on pivot-aligned white-background sheets, plus black/white composites. The coordinator independently inspected the 24-pose calibration composites. The current rigid proxy geometry and attached equipment appear as expected, without obvious axis reversal, canvas clipping or background halos in the inspected images. Dark shield backfaces follow the declared fixed lights. This is technical review of the current mannequin, not artistic approval or measured colour calibration against RealityKit.

The following final-capture composites show all eight headings. Columns are idle 0, run cycle 0.25 and slash active 0.5; they are review images rather than another runtime atlas:

![P1 mannequin captures over white](p1-sprite-bake/preview-white.png)

![P1 mannequin captures over black](p1-sprite-bake/preview-black.png)

## Validation and packaging

The offline validator passes all 208 frames, both canonical pages and their provenance. **19 image/metadata tests** cover all PNG row filters, signature/CRC/bounded full decoding, missing/LFS payloads, SHA/source drift, linked inputs, rectangles/overlap, headings, per-heading pivots, independently projected landmarks, ROOT motion, nonfinite values, authored phase times and shared phase-boundary aliases. **18 Apple contract tests** cover existing registrations plus PNG payloads, atlas page declarations and packaging settings. These checks use the existing Python tooling, without Blender/GPU or package installation.

An actual unsigned Debug app build exposed Xcode's default PNG rewrite: both bundled pages had different encoded bytes and SHA-256 values, while the manifest was unchanged. Setting `COMPRESS_PNG_FILES = NO` alone did not stop the rewrite in a fresh second build. The resolved CopyPNG command still stripped PNG text; inspection of Xcode's installed copy tool confirmed that this path also enables PNG conversion. Both app configurations now explicitly set `COMPRESS_PNG_FILES = NO` and `STRIP_PNG_TEXT = NO`. Mutations independently reject an enabled or omitted flag in either configuration. A subsequent actual unsigned Debug app build, read back at 11:03:45 UTC on 29 November 2026, preserves both canonical PNGs and the manifest byte-for-byte. An independent unsigned Release Simulator app build verifies the same invariant at 11:11:19 UTC. Both earlier negative-build receipts remain preserved privately. This verifies standard encoded payload preservation in the built app, not decoded pixels, material sampling or loaded texture residency. The native Bundle test retains strict manifest/header/dimension/SHA checks; it is not weakened to accept transformed images.

The full shared check passes on clean **743ba6f7cc3aba6503370c889bb422073fd791ea**, including the hosted bundle test and all ten native input routes (**119.733 seconds native**). Source/file hashes match after checking. Independent source/asset review verifies all 208 packed cells against the original nontransparent rendered pixels, all input hashes, unchanged Blender sources, projected landmarks, alpha borders and final-atlas public previews. Later status documentation changes no non-document source or payload. Exact-head CI, requested Claude review and integration remain separate gates in the current [plan](../history/prototype-plan-through-build-57.md#resumed-p1-bake--captured-and-validated).

## Provenance and semantic follow-up

Claude's follow-up review identified that fingerprinting entire navigation/presentation files would require a new Blender render for unrelated app edits. The validator now separates eleven strict pixel inputs from twelve historical code-provenance entries. Both sets remain frozen during capture; semantic changes to poses, proxies, materials and equipment are independently checked against the actual 3D Stage in hosted `BakeAssemblyTests`.

The current manifest comes from a **new full 208-frame headless capture**, started at 11:45:10 UTC and completed successfully at 11:45:41 UTC on 29 November 2026, from clean source `2dfd5fb35c552d6460ad46d95973de5b443d450c`. This is distinct from the original `25ad66a` capture above. Its two page payloads and frame metadata are byte-identical to the original P1 set; the manifest truthfully records the later capture's input/tool hashes and explicit assembly declaration. The saved Blender/library hashes, render settings and projection bound are unchanged. No artist scene was touched or saved. Original capture evidence remains preserved in its historical commit and private receipts.

The follow-up uses a minimal test-only manifest decoder and a Debug Stage leaf that presents an ordinary fighter snapshot through the existing pose function. Tests reset motion, drive actual displacement-owned run phases and supply authoritative slash phases without changing gameplay encapsulation. All 208 samples compare actual root/foot/hand/grip/hilt/tip landmarks, every bone/socket and proxy transform, mesh dimensions, material properties and separate sword/shield geometry. Negative mutations cover bone/proxy transforms, dimensions, material colour, equipment and declared assembly. Offline validation and 21 image/metadata tests pass; SDK typechecking passes. Full hosted execution remains a separate gate until recorded in the current plan.

## Remaining gates

P2 separately owns within-2-px **actual selected-frame card registration** against reference ground/camera geometry, heading-transition pivot continuity, colour calibration, composed-state/occlusion/contact behaviour and loaded texture evidence. The hosted P1 semantic checks do not establish those raster gates. Sparse sprite samples can differ from continuous live poses; measure that phase/weapon difference separately from spatial registration. Actual allocation/residency remains unmeasured until suitable instrumentation exists. Unsupported states stay explicit; this idle/run/slash sample is not full combat coverage. No gameplay rule, camera, input or active presentation changes in P1. P3 physical acceptance and adoption remain separately authorised.

The focused follow-up passes the full shared check on clean `2e63c2e` (**118.822 seconds native**). It also rejects hidden/extra/duplicate renderables, nonopaque ancestors, material fill/depth/culling changes and translated meshes with unchanged dimensions; independent source recheck has no remaining actionable finding. Arbitrary mesh topology is deliberately not certified. Exact-head CI, requested Claude review and integration remain separate gates. The [P2 result](p2-sprite-presenter.md) is recorded independently and does not adopt a renderer.
