# Desert Sanctum

The Buried Gate is a Blender study of a sandstone guardian carved into a cliff.
The traveller shows the scale of the gate from the isometric camera. The playable
[desert material demo](../../../README.md#desert-materials-and-lighting) uses the
one-room route.

![Isometric view of the guardian and desert gate](renders/scene.png)

[Full statue](renders/detail.png) · [Portrait](renders/portrait.png) · [Asset credits](PROVENANCE.md)

## Open the study

From the repository root, fetch the scene and previews with Git LFS.

```sh
git lfs pull --include="blender/studies/desert-sanctum/**"
blender blender/studies/desert-sanctum/desert-sanctum-rugged-guardian.blend
```

The [editable scene](desert-sanctum-rugged-guardian.blend) was saved in Blender
5.3.0 with packed textures. It opens on the portrait. In **The Buried Gate**,
select a camera in the Outliner and press **Ctrl+Numpad 0** to make it active.
Set the output dimensions to match the view before rendering with **F12**.

| View | Camera | Width × height |
| --- | --- | --- |
| Isometric scene | `DR_RefinedIsometricCamera` | 2000 × 1125 |
| Full statue | `RP_Rugged_DetailCamera` | 1150 × 1500 |
| Portrait | `RP_Rugged_PortraitCamera` | 1250 × 1500 |

The file retains the anatomical guide, earlier hidden meshes and sculpting
scripts in Blender's Text Editor. The saved scene renders without running those
scripts or downloading the original head mesh.
