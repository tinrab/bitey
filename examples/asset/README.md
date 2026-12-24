# Assets

Run one with `just example asset NAME`; without a name, the program lists them.
Those marked (prints) print their result and end.
The others open a window, or draw one picture without one: `NAME picture`.
They make the files they load in a temporary folder and remove it again.
Only `embedded_asset` has files of its own, in `assets/builtin`; after changing them, run `just generate embed`.

| Example                       | What it shows                                                                                                                                                                           |
| ----------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `alter_mesh`                  | Giving one entity another mesh, and changing a mesh that several share.                                                                                                                 |
| `alter_sprite`                | Giving one sprite another image, and painting on an image that several share.                                                                                                           |
| `asset_decompression`         | A format of the game's own that unpacks gzip files (prints).                                                                                                                            |
| `asset_loading`               | A model, one mesh out of its file, and every image in a folder; handles exist at once, and the files arrive later.                                                                      |
| `asset_processing`            | Decoded files that are kept in a folder and read from there on the next start, until the source changes (prints).                                                                       |
| `asset_saving_with_subassets` | A model made in code, saved with its nodes, meshes, materials, and image in one file, and loaded from it.                                                                               |
| `asset_saving`                | An image and a type of the game's own written to files and loaded again; paths that leave the folder are refused (prints).                                                              |
| `asset_settings`              | Pictures loaded in six ways, among them crisp ones and one with its settings in a file beside it; each is drawn by sprites, a particle, and the interface.                              |
| `compressed_image_saver`      | One picture as painted, packed small and fine on import, saved once in a form that every GPU can unpack, and packed into ASTC tiles of two sizes.                                       |
| `counted_assets`              | Assets loaded in the group `.Counted` free themselves when no component refers to them for a few sweeps, with everything that only they used (prints).                                  |
| `custom_asset_loader`         | A file format of the game's own (prints).                                                                                                                                               |
| `custom_asset_reader`         | Files read out of one pack instead of a folder, by wrapping the service that reads files; only the bytes that are asked for leave the pack (prints).                                    |
| `custom_asset`                | A struct of the game read from JSON, with defaults and errors that say where (prints).                                                                                                  |
| `embedded_asset`              | An image and a text that are part of the program, loaded like files.                                                                                                                    |
| `extra_source`                | The same file name in the game's folder and in a second folder with a name of its own.                                                                                                  |
| `generated_assets`            | A mesh, an image, and a material made in code and found again by name.                                                                                                                  |
| `hot_asset_reloading`         | Edited files that arrive under the same handle, a deleted one that stays in use, and a folder that tells what it gained and lost (prints).                                              |
| `imported_pack`               | A folder imported into one pack: decoded images packed for the GPU, settings in files beside them, and plain files; a game loads from it and reads only the parts it asks for (prints). |
| `late_files`                  | Files that arrive over several frames, loaded on one thread within a time limit, the wanted one first (prints).                                                                         |
| `mod_layers`                  | Folders of mods laid over the game's own: the last one that has a file wins, and dropping one brings the file below back (prints).                                                      |
| `image_formats`               | One picture in six file formats, two of them with 16 bits for each part of a color, and a damaged file that only gives an error (prints).                                               |
| `multi_asset_sync`            | Waiting for a group of files that load on threads, and releasing the group (prints).                                                                                                    |
| `repeated_texture`            | One image loaded six times: it repeats, mirrors, stops at its edge, or ends in a border of a color; a slider says how often, and the uv of the material moves it.                       |
| `saved_stage`                 | Meshes, materials, and lights written as a scene in JSON, by the names of their assets, and spawned again.                                                                              |
| `several_formats`             | Two formats of the game's own on one shelf: a room that reads its colors from a second file and is kept in the cache, and a tune with settings in a file beside it (prints).            |
| `streamed_land`               | A flight over 48 km of ground kept in 480 files: the nearest tiles load first, the GPU gets a limited amount in each frame, and tiles left behind are freed.                            |
| `upload_limit`                | Forty images sent to the GPU within a limit for each frame; one is asked for first, and their copies on the CPU are dropped.                                                            |
| `web_asset`                   | An image from the web, such as `web_asset https://example.org/rock.png`, kept on disk and asked for again only when it changed (prints).                                                |

The HTTPS of `web_asset` comes from Blood's own `http` and `tls` packages, which are not audited yet.
