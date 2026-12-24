# Picking

What is under the pointer, and what it does there.

`bitey.render.Picker` casts a ray from every pointer against meshes, sprites, tile maps, and text, and `bitey.Hover` turns the hits into events: over, out, press, click, scroll, drag, and drop.
A frame has four steps, which `simple_picking` spells out: `hover.begin` collects what the pointers did, `ui.cover` hides what the interface covers, `picker.pick` finds the hits, and `hover.finish` makes the events.
A program adds hits of its own shapes between the last two, as `own_shapes` does.
`ui.point` does all four at once.

A `Pointing` on an entity, or on one of its parents, says whether it hovers, blocks what is behind it, and which cursor it shows.

Run one with `just example picking NAME`; without a name, the program lists them.
Add `picture 60 out.png` to draw 60 frames without a window and keep the last one.

| Example            | What it shows                                                                                   |
| ------------------ | ----------------------------------------------------------------------------------------------- |
| `custom_hit_data`  | A hit that carries what the game wants to know: the triangle, its corner weights, and the angle |
| `debug_picking`    | Everything under the pointer from front to back, its bounds, and the events that follow         |
| `dragdrop_picking` | Pieces to drag, and holes that light up and take the piece that fits                            |
| `draggable_slider` | A slider made by hand, which keeps the pointer while it is held                                 |
| `mesh_picking`     | Shapes that light up under the pointer, darken when pressed, and turn when dragged              |
| `simple_picking`   | A button and boxes that share one pointer                                                       |
| `sprite_picking`   | Sprites from one sheet that count only where their picture is opaque                            |
| `own_shapes`       | Curves that only the program can hit, beside sprites that the engine hits                       |
| `many_pointers`    | Fingers, the mouse, and a steered pointer that drag at the same time                            |
| `text_picking`     | Words in the world with parts to click, like links, and a turned sign                           |
| `tile_picking`     | The tile under the pointer, on a turned map                                                     |
