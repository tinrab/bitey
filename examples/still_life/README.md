# Still life

An old camera, a compass, a watch, and a notebook on a worn table, drawn to look like a photograph.
It is the one example whose files have to be downloaded, about 170 MB:

```sh
just examples/still-life
just example-release still_life workshop
```

The first start packs the textures for the GPU, which takes a while, and keeps them in `assets/imported` for the next one.
`just example still_life` works too, but packs more slowly.

`just example-release still_life workshop picture 1000 out.png bare x2` draws a clean picture of 2560 by 1440 pixels without a window, which takes minutes; `bare` leaves out the panel, and `fast` draws the way a game would.

| Example    | What it shows                                        |
| ---------- | ---------------------------------------------------- |
| `workshop` | The camera by the windows of a bright workshop.      |
| `lounge`   | The same table in the warm light of a wooden lounge. |

Drag to look around, turn the wheel to move closer, and press H to hide the panel.

## What makes the picture

- Every pixel gathers whole paths of light, so light bounces between things, passes through glass, and shows the table in the front of the lens.
  The picture starts grainy, gets cleaner while nothing moves, and starts over when something does.
- The blur comes from a lens of real size, so it also reaches what is seen in glass and in metal.
- A photographed room is the sky, lights the scene, and shows in the metal, the glass, and the varnish of the table.
- A large warm lamp and a cool one on the other side cast soft shadows.
- The models and the table have 4K textures for color, bumps, roughness, metal, and dark corners; the roll of film is made in code.
- Bloom, a vignette, and a film-like tone curve finish it.

Without "Gather real paths of light", the example draws many frames a second, with shadow maps, reflections on the screen, ambient occlusion, and a blurred picture instead.

Everything is ten times its real size, so that shadows and blur work in comfortable numbers; the f-stop in the panel is that of the real size.

## Credits

All files come from [Poly Haven](https://polyhaven.com) under [CC0](https://polyhaven.com/license), and `downloads.txt` lists them with their checksums.

| File                                                                 | By                                |
| -------------------------------------------------------------------- | --------------------------------- |
| [Camera 01](https://polyhaven.com/a/Camera_01)                       | Rajil Jose Macatangay             |
| [Seadogs Compass](https://polyhaven.com/a/seadogs_compass)           | Benny Weimer                      |
| [Vintage Pocket Watch](https://polyhaven.com/a/vintage_pocket_watch) | Tal Swicegood                     |
| [Binder Notebook](https://polyhaven.com/a/binder_notebook)           | DaDrood                           |
| [Postcard Set 01](https://polyhaven.com/a/postcard_set_01)           | James Ray Cock and Jurita Burger  |
| [Artist Workshop](https://polyhaven.com/a/artist_workshop)           | Oliksiy Yakovlyev                 |
| [Wooden Lounge](https://polyhaven.com/a/wooden_lounge)               | Greg Zaal                         |
| [Wood Table Worn](https://polyhaven.com/a/wood_table_worn)           | Dimitrios Savva and Rico Cilliers |
