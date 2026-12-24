# Light from rays

Light, bounces, and mirrors that follow rays through the scene.
All meshes are made in code.

The hardware's ray tracing needs the `wgpu-native` with our file in it, which the root README describes.
Where the GPU has no such hardware, the same light follows a tree of our own in compute.
A browser that allows only 16 textures in one shader, which is all that WebGPU promises, draws without this light and says so.

Run one with `just example rays NAME`; without a name, the program lists them.
Add `picture 60 out.png` to draw 60 frames without a window and keep the last one.

| Example   | What it shows                                                                   |
| --------- | ------------------------------------------------------------------------------- |
| `light`   | A room lit only by two glowing tubes: soft shadows and color from wall to wall  |
| `mirrors` | Mirrors and polished balls that show each other and what is outside the picture |
| `gather`  | Whole paths of light, gathered until something moves, beside the fast light     |

`Camera.gather` is a reference to compare with, not a way to play: it starts over whenever the camera, a mesh, a light, or a material changes.
It leaves out decals, the shading of material kinds, haze between the camera and a surface, sprites, and particles' light, and draws the last two over the picture.
With `Camera.focus`, it looks through a lens of real size instead of blurring the finished picture.
