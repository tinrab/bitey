# The UI

The UI is written again every frame: a widget is a call, and what it changes is a value of yours.

```blood
ui.begin(size, scale, engine.time.real_elapsed)

ui.pin(bitey.ui.key("hud"), bitey.Vec2 {}, bitey.Vec2 { x: 16.0, y: 16.0 }, .Col, ui.theme.panel()) { ui =>
    ui.heading("$score points")
    if ui.button("Menu") { menu = true }
}

ui.modal(bitey.ui.key("pause"), "Paused", mut menu, w: 320.0) { ui =>
    ui.caption("Volume")
    ui.slider(bitey.ui.key("volume"), mut volume, bitey.ui.Range.new(0.0, 1.0))
    if ui.button("Resume", tone: .Accent) { ui.close() }
}

ui.finish(mut overlay)
ui.dress(mut engine.window)
```

`ui.begin_frame(engine)` and `ui.end_frame(mut engine, mut scene, mut overlay)` do what stands around the widgets in one call each, and also show toasts and write the texts of the world.
`overlay` goes to `renderer.draw`; `bitey.app.App` holds one and passes it on.
`examples/rover/screen.blood` has all of this, with a menu and a window at the end of a round.

- **Events:** give the UI the events first and the game the rest: `bitey.receive_events(mut engine, ui.route(move events))`.
  A click on a button then never fires a gun.
- **Keys:** a widget with a label takes its key from the label, so two buttons with the same text, and a label that changes, need `key: .Some(1)`.
  Boxes and widgets without a label take a key first, from `bitey.ui.key("name")` or a number, that differs from their neighbors'.
- **Ids:** a key is only known inside its box, and `ui.id(key)`, `ui.current()`, and `t.id` give the `bitey.ui.Id` that `set_focus`, `scroll_to`, `tween`, and `claim` take; `id.part(1)` makes another from it.
  In a list, use the id of the thing, not its place.
- **Boxes:** `row`, `col`, `stack`, `wrap`, `grid`, `scroll`, and `panel` take a key, settings by name, and a block: `ui.row(1, gap: 6.0) { ui => ... }`.
  The block gets the same `ui` again, and can change variables outside it.
  `return`, `break`, and `?` can't leave a block, so set a variable in it and act after it.
  A block can't touch what its own call takes as `mut`: inside a window, call `ui.close()` instead of writing the variable that keeps it open.
- **Changes:** a widget that writes your value returns nothing; `if ui.changed() { ... }` right after it asks whether it did.
  After a text field, `ui.entered()` says more, such as whether Enter was pressed.
- **Choices:** `radios`, `segments`, `tabs`, and `dropdown` choose by value: `ui.dropdown(1, [(Quality.Low, "Low"), (.High, "High")], mut quality)`.
  The first value needs the full name of its enum.
  For a place in a list of names, pass `bitey.ui.numbered(names)` and a `u32`.
- **Numbers:** `slider` and `number_field` take any number and one `Range`, such as `Range.new(0.0, 1.0)`, `Range.whole(1.0, 8.0)`, or `Range.degrees()`.
- **Options:** settings of a widget stand by name at the end, such as `ui.text_field(2, mut name, hint: "Name", most_letters: 20)`; each widget has a struct for them, such as `FieldOptions`.
- **Texts and pictures:** `label(text)` and `text(text, style)` take a width at the end, and `picture(w, h, slot: slot)` takes the rest by name.
- **Fonts:** a style is a `bitey.text.Style`: `bitey.text.Style { font: .Bold, ..ui.theme.body() }`, with `face` for weight, slant, and lines, and `block` for alignment and the number of lines.
  `ui.fonts.add(bytes)` gives a font of your own, `bitey.text.SystemFonts` finds the ones of the computer, and `ui.rich_text` takes `bitey.text.Span`s.
- **Sizes:** `.Fit` wraps the content, `.Fixed(320.0)` is in points, and `.Fill(1.0)`, or `bitey.ui.FILL`, shares the space that is left.
  `ui.space()` pushes what follows to the end.
- **Places:** `pin` puts a box at a part of the screen: `Vec2 {}` is the top left, and `0.5, 0.5` the middle.
- **Borrowing:** a call borrows the whole `ui`, so copy `let theme = ui.theme` first, and take what a call needs before you make it.
- **Gamepads and keys:** set `ui.nav = true` while a menu is open, and the focus moves by itself.
- **Themes:** `ui.set_theme(bitey.ui.Theme { radius: 12.0, ..bitey.ui.Theme.dark() })`.
  Read colors and distances from `ui.theme`, so that light, dark, and high contrast all work.

There are also checkboxes, radios, text fields, menus, tooltips, tabs, tables, trees, plots, docking, node graphs, and drag and drop.
Look in `examples/ui_widgets`, `ui_text`, and `ui_layout`, and list everything with `blood map --sig 'bitey.ui.Ui.*'`.

Check a layout with pictures: `blood run ui_widgets.main -- NAME picture 60 out.png light x2` in the engine's repository draws an example in the light theme for a sharp screen.
