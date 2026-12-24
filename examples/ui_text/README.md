# UI text

Text and text fields, drawn with the built-in fonts.
Text is measured, broken, and drawn from outlines, so it stays sharp at every size.

Several examples ask for the fonts of the computer when they start, with `bitey.text.SystemFonts`.
They never copy one, and they use the built-in fonts when nothing is found.
Off screen, `clipboard` copies into memory and leaves the clipboard of the computer alone.

Run one with `just example ui_text NAME`; without a name, the program lists them.
Add `picture 60 out.png` to draw 60 frames without a window and keep the last one.

| Example                       | What it shows                                                 |
| ----------------------------- | ------------------------------------------------------------- |
| `clipboard`                   | Copying and pasting text, with buttons and keys               |
| `editable_text_filter`        | A field that takes only some letters                          |
| `fallback_fonts`              | Other scripts, from fonts that stand in for the first         |
| `font_atlas_debug`            | The texture that keeps drawn letters                          |
| `font_features`               | Other shapes for letters and digits, by the name of a feature |
| `font_query`                  | The faces of a family by weight, width, and slant             |
| `font_variations`             | The axes of variable fonts, with a wave going through them    |
| `generic_font_families`       | A font of the system for each kind                            |
| `ime_support`                 | Text that is still being written with an input method         |
| `inline_image`                | Small pictures between the words of a text                    |
| `justified_text`              | Lines that fill their width                                   |
| `letter_spacing`              | More or less space between letters                            |
| `code_area`                   | A text area with colored words and a search bar               |
| `multiline_text_input`        | A text area with a selection                                  |
| `multiple_text_inputs`        | A form with fields of several kinds                           |
| `right_to_left`               | One form in English and in Hebrew, mirrored                   |
| `strikethrough_and_underline` | Lines through and under parts of a text                       |
| `system_fonts`                | A list of the fonts of the system                             |
| `text`                        | Sizes, fonts, colors, and words that change                   |
| `text_background_colors`      | Boxes of color behind parts of a text                         |
| `text_debug`                  | Alignment, line height, and corners of the screen             |
| `text_effects`                | Outlines, shadows, hard edges, and heights on whole pixels    |
| `text_input`                  | One line of text                                              |
| `text_links`                  | Links inside a text, for the pointer and the keys             |
| `text_wrap_debug`             | Where lines end, and what happens to the rest                 |
| `word_breaks`                 | Lines of Thai, Lao, Khmer, and Burmese, which have no spaces  |
