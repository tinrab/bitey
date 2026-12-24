# glTF

The files come from the package `models`, which writes them into the system's folder for temporary files.

Run one with `just example gltf NAME`; without a name, the program lists them.
Add `picture 60 out.png` to draw 60 frames without a window and keep the last one.

| Example                        | What it shows                                                                                                |
| ------------------------------ | ------------------------------------------------------------------------------------------------------------ |
| `custom_gltf_vertex_attribute` | A flat mesh whose vertices carry a value of the game's own, read by its shader.                              |
| `edit_material_on_gltf`        | Five copies of one model, each with its own paint.                                                           |
| `gltf_extension_blend_graph`   | An extension of the game's own that says how clips blend and when feet land.                                 |
| `gltf_extension_mesh_2d`       | An extension of the game's own that turns a model into flat layers.                                          |
| `gltf_showroom`                | Two scenes with their own lights, cameras, instances, and three variants of one material, all from one file. |
| `gltf_skinned_mesh`            | A strip bent by the joints of its file.                                                                      |
| `load_gltf`                    | An island with a lighthouse, loaded from one file.                                                           |
| `load_gltf_extras`             | Notes kept in the file, some of them turned into lamps.                                                      |
| `query_gltf_primitives`        | The parts of one mesh with their materials, found and lit up.                                                |
| `update_gltf_scene`            | A loaded scene that hangs on a moving node, and nodes of it moved one by one.                                |
