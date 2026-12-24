# Platforms

Bitey is made for every system that Blood builds for: Linux, macOS, Windows, browsers, iOS, and Android.
So far it has been tried on x86-64 Linux with Vulkan and in Chromium with WebGPU; say so when another system matters.

## Libraries

`tools/libraries/fetch` fetches the official builds of the libraries, checks them, and prints the variables that the build and the tools need, among them `BITEY_TOOLS`, the folder of the engine's scripts:

```sh
eval "$(tools/libraries/fetch)"
blood run hello.main
```

You also need Blood, Clang 16 or newer, LLD, Python 3 or `uv`, and on Windows the MSVC build tools and a shell such as Git Bash.
Linux takes SDL3 3.4 or newer from the distribution, with its files for development, and needs `pkg-config`; macOS and Windows get SDL3 from the script.

## Browsers

`"$BITEY_TOOLS/web/build" NAME` writes the package NAME, a game or an example with a `web.blood`, to `build/web/NAME`, a folder that any web server can serve over HTTPS or on `localhost`.
`python3 -m http.server --bind 127.0.0.1 -d build/web/NAME` serves it on this computer only.

- A game from the template has no `web.blood` yet.
  Copy `examples/rover/web.blood`, write the name of your game in place of `rover` and `play` in place of `launch`, and add `"NAME_open"` and `"NAME_help"` to the `symbols` of `ffi` in `package.blood`.
  Then run `"$BITEY_TOOLS/game/deps" .`, delete `package.lock`, and run `blood pkg lock`.
- The browser needs WebGPU and stack switching for WebAssembly (JSPI); without them the page says what is missing.
- The entry is a function in `web.blood` that is exported as `NAME_open`; it provides `bitey.app.Page` and runs the same loop as the window, where `app.receive` waits for the browser.
- A page has one thread.
  `fork` and `std.tasks.PoolTasks` work, but a fork runs to its end at once, so a loop that waits for messages hangs the page.
  `bitey.app.beside` starts no thread there: files load for a few milliseconds each frame, and `app.draw` mixes the sound.
  Without `bitey.app`, call `assets.load_some` and `bitey.content.pump_sounds` once a frame.
- `run` in `bitey.js` takes the canvas as an element or a selector, and `pageWheel: true` or `pageKeys: true` lets the page scroll and react as well.
- With the headers `Cross-Origin-Opener-Policy: same-origin` and `Cross-Origin-Embedder-Policy: require-corp`, sound takes a shorter way through shared memory.

`tools/web/gallery` in the engine's repository makes one page that runs the examples, and needs `uv`.

## Shipping

`"$BITEY_TOOLS/ship/ship" NAME "" SYSTEM` writes a folder with the game, its libraries, and its assets to `build/ship/NAME-SYSTEM`, and an archive of it beside that.
The empty word stands for that folder; put another there instead.
Without a system it takes the one you are on.

| System                 | Archive               | What it needs                                                  |
| ---------------------- | --------------------- | -------------------------------------------------------------- |
| `linux`                | `.tar.gz`             | x86-64 Linux with `patchelf` and binutils.                     |
| `windows`              | `.zip`                | Windows with the MSVC build tools.                             |
| `macos`                | `.zip` with an `.app` | A Mac with the command line tools.                             |
| `ios`, `ios-simulator` | `.ipa`                | A Mac with Xcode.                                              |
| `android`              | `.apk`                | The Android SDK with its build tools, a platform, and the NDK. |

`icon.png` beside `package.blood` becomes the icon; without it the game gets a plain one.
`BITEY_TITLE` and `BITEY_IDENTIFIER` name the game to the system, as in `BITEY_IDENTIFIER=org.example.mygame`.
`BITEY_SIGNER` is the identity that signs for Apple's systems, `BITEY_PROFILE` the provisioning profile for a phone, and `BITEY_KEYSTORE` the key for Android.

A phone starts the function that is exported as `SDL_main`.
Copy `examples/rover/phone.blood`, change the same two names, and add `"SDL_main"` to the `symbols` of `ffi` in `package.blood`.

## Leaving parts of the engine out

Code that nothing calls never reaches the program: a game that doesn't use `bitey.ui`, `bitey.audio`, or another package has nothing of it in its build, and its line can go from `package.blood`.
The renderer and the loaders call everything they know, so what they may leave out is named in `without.txt` beside `package.blood`, one part on a line:

```
rays
particles
models
```

The same command then builds from a copy of the engine in `build/without` that lacks these parts and the shaders that only they use.
A part that the game still asks for draws nothing, and a file that needs it fails to load and says so.
Without `sharpness`, edges are smoothed only by samples, on cameras that ask for them.

| Kind                | Parts                                                                                                                                                       |
| ------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Drawing             | `air`, `bloom`, `culling`, `decals`, `focus`, `fog`, `glass`, `grids`, `lines`, `motion`, `occlusion`, `particles`, `rays`, `sharpness`, `sprites`, `wires` |
| Models and pictures | `models`, `svg`, `basis`, `ktx2`, `dds`, `exr`, `hdr`, `tiff`                                                                                               |
| Sound               | `flac`, `vorbis`, `mp3`, `aac`                                                                                                                              |

## GPUs

| Variable                                                     | What it does                                                                                              |
| ------------------------------------------------------------ | --------------------------------------------------------------------------------------------------------- |
| `BITEY_GPU=browser`                                          | Offers only what a browser can on this GPU.                                                               |
| `BITEY_GPU=least`                                            | Offers only what every browser has.                                                                       |
| `BITEY_GPU_NAME`, `BITEY_GPU_BACKEND`, `BITEY_GPU_POWER=low` | Choose among several GPUs.                                                                                |
| `VK_DRIVER_FILES=FILE`                                       | Draws with the Vulkan driver of that manifest, such as `lvp_icd.x86_64.json` of Mesa, which needs no GPU. |

In code, `bitey.host.gpus` lists the GPUs, `bitey.host.choose_gpu` picks one before the first frame, and `GpuOptions.level` does what `BITEY_GPU` does.
The renderer picks its shaders by the limits of the GPU: with arrays of textures it draws everything with one group of textures, and without them it groups draws by their textures.
`blood run overlays.main -- gpu_limits` in the engine's repository shows what each pass binds and what the GPU lacks.
Try a game with `BITEY_GPU=least` before you promise that it runs in a browser.

## Ray tracing, mesh shaders, and wide colors

These need a `wgpu-native` with a few files from `tools/wgpu`.
`tools/libraries/build RUST_TARGET FOLDER` builds it with Rust, Git, and Clang.
Turn it on by putting `provide { bitey.host.Extended }` between the `provide` of `bitey.app.Native` and the one of `bitey.app.Window`; pipelines are then also built on threads.

Without it, a program can stop for a moment when a new kind of light or material is first shown, while its shaders are built.
`Renderer.expect` names such features ahead of time, behind a loading screen.
`Limits.rays` and `Limits.mesh_shaders` say whether the GPU and the library have them.
The color spaces PQ, extended sRGB, and extended Display P3 need the same build; `Window.glow.offers` lists what a window can take.
