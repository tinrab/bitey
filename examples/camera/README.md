# Camera

Run one with `just example camera NAME`; without a name, the program lists them.
Add `picture 60 out.png` to draw 60 frames without a window and keep the last one.

| Example                         | What it shows                                                                                                                 |
| ------------------------------- | ----------------------------------------------------------------------------------------------------------------------------- |
| `camera_orbit`                  | A camera on a sphere around one point, turned by the pointer, with roll.                                                      |
| `custom_projection`             | A projection matrix of the game's own: a lens that can be shifted, so that walls stay upright, or that mirrors the picture.   |
| `first_person_view_model`       | A hand with its own camera, layer and field of view.                                                                          |
| `flat_on_ui`                    | Sprites drawn above a panel of the UI, through a camera that draws into a picture.                                            |
| `free_camera_controller`        | Flying through a scene with the camera of `bitey.tools`, its settings, and turns that face one side.                          |
| `pan_camera_controller`         | A map to drag, throw, turn, and zoom towards the pointer, with an edge that the camera keeps to.                              |
| `pan_orbit_camera_cad`          | A machine seen from its sides, taken apart, with a smooth change from perspective to flat.                                    |
| `pan_orbit_camera_custom_input` | Two sets of keys, buttons and sticks for one camera.                                                                          |
| `pan_orbit_camera_minimal`      | Orbiting, moving and zooming around what the pointer touches, with momentum, limits, and touch, and through walls on request. |
| `projection_zoom`               | The same zoom through a perspective and an orthographic camera.                                                               |
| `screen_shake`                  | A camera shaken by blasts, more the harder they hit.                                                                          |
| `top_down`                      | A camera that follows a walker softly.                                                                                        |
