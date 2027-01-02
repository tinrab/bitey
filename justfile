# List the recipes.
default:
    @just --list --unsorted

# Check everything that needs no real GPU: layers, generated files, shaders, code, tests, the web, and the template.
[group("check")]
verify: layers (deps "--check") generated shaders-check check lint test web-check template-check

# Check the workspace, or the named paths and symbols.
[group("check")]
check *targets:
    blood check {{ targets }}

# Lint the workspace, or the named files.
[group("check")]
lint *targets:
    blood lint {{ targets }}
    tools/style/check

# Report lines that are too long or hold several statements, or split them with `--fix`; `--unused` lists public functions that nothing names.
[group("check")]
style *how:
    tools/style/check {{ how }}

# Test the workspace, or the named files; `just test -k text` filters by name.
[group("check")]
test *args:
    VK_DRIVER_FILES="$BITEY_SOFTWARE_VULKAN" blood test {{ args }}

# Check that packages use only their own layer and the ones before it.
[group("check")]
layers:
    tools/layers/check

# Write the packages that the code of the examples and the template names into their manifests; `--check` only compares.
[group("check")]
deps *how:
    tools/game/deps {{ how }} $(grep -l 'deps: \[$' pkg/*/package.blood | xargs dirname) $(dirname examples/*/package.blood tests/*/package.blood) template

# Fail when a generated file is stale; `brdf` and `area` fit curves for long, so check those by name.
[group("check")]
generated:
    #!/usr/bin/env bash
    set -euo pipefail
    failed=0
    for script in tools/*/generate; do
        case $script in */brdf/* | */area/*) continue ;; esac
        "$script" --check || failed=1
    done
    exit "$failed"

# Fail when a shader that the renderer asks for is not valid.
[group("check")]
shaders-check:
    tools/shaders/valid

# Draw with every build of the shaders on the software driver; this takes minutes.
[group("check")]
shaders-draw:
    tools/shaders/builds

# Start a game from `template/`, fetch this checkout through Git, and check, lint, test, build, and run it without a window.
[group("check")]
template-check:
    tools/game/check

# Search the staged changes for secrets and local paths.
[group("check")]
leaks:
    gitleaks git --staged --redact --no-banner --verbose
    ! git diff --cached -U0 | grep -nE '^\+.*(/[h]ome/|/[U]sers/|/[t]mp/|/[r]un/user/|/[n]ix/store/|[.]ts[.]net|[s]es_[A-Za-z0-9]{20}|[A-Za-z0-9._%+-]+[@](gmail|outlook|proton)[.])'
    ! git diff --cached --name-only --diff-filter=d | grep -iE 'nvsdk_ngx|nvidia-(ngx|dlss)|nvngx_|bitey_dlss|streamline|sl[.]interposer'

# Show the tools and GPUs this shell sees; the last one is the software driver.
[group("check")]
doctor:
    blood --version
    $BLOOD_CC --version | head -n 1
    ld.lld --version
    pkg-config --modversion sdl3
    vulkaninfo --summary | grep -E 'deviceName|driverInfo'
    just software vulkaninfo --summary | grep -E 'deviceName|driverInfo'

# Write the files of a generator again, such as `just generate shaders`; add `--check` to only compare them. Without a name, list the generators.
[group("generate")]
generate name="" *how:
    @{{ if name == "" { "ls tools/*/generate | cut -d / -f 2" } else { "tools/" + name + "/generate " + how } }}

# Write the shader files of the renderer into its Blood constants, as `just generate shaders` does.
[group("generate")]
shaders:
    tools/shaders/generate

# Draw the stored pictures of the tests again, on the software driver.
[group("generate")]
pictures:
    BITEY_WRITE_PICTURES=1 just test pkg/host/gpu examples/windmill

# Run an example, such as `just example hello`.
[group("run")]
[positional-arguments]
example name *args:
    name=$1; shift; blood run "$name.main" -- "$@"

# Run an example with optimizations.
[group("run")]
[positional-arguments]
example-release name *args:
    name=$1; shift; blood run --release "$name.main" -- "$@"

# Run an example that takes its system lists again after every edit.
[group("run")]
[positional-arguments]
live name *args:
    tools/game/live "$@"

# Ask a running program through its port, such as `just ask 4747 state`; without a request, every line of the input is one.
[group("run")]
[positional-arguments]
ask port *requests:
    blood run ask.main -- "$@"

# Run a command on the pinned software GPU driver, such as `just software blood test pkg/render`.
[group("run")]
software +command:
    VK_DRIVER_FILES="$BITEY_SOFTWARE_VULKAN" {{ command }}

# Run a command with only what every browser has, on any GPU, such as `just narrow just example solid3d shapes`.
[group("run")]
narrow +command:
    BITEY_GPU=least {{ command }}

# Start a game in a new folder from `template/`; the address is the Git repository to fetch Bitey from, such as `https://host/path.git`, or a folder of this computer.
[group("ship")]
new folder name address:
    tools/game/new "{{ folder }}" "{{ name }}" "{{ address }}"

# Make a folder and an archive in `build/ship` that run on other computers, for linux, windows, macos, ios, ios-simulator, or android.
[group("ship")]
ship name folder="" system="":
    tools/ship/ship {{ name }} "{{ folder }}" {{ system }}

# Import every asset of a folder into one pack that a game can ship instead of the folder; add `small`, `fine`, or `astc-6x6` to pack its images, and `phone` for phones.
[group("ship")]
import folder pack *how:
    blood run --release bitey.import.main -- "{{ folder }}" "{{ pack }}" {{ how }}

# Fetch the libraries for this system, or another, into `build/libraries`, and print what the shell must export.
[group("ship")]
libraries target="":
    @tools/libraries/fetch {{ target }}

# Make a folder in `build/web` that any web server can serve, for an example or another package with a `web.blood`.
[group("web")]
web name:
    tools/web/build {{ name }}

# Make a page in `build/web/examples` that runs the examples, or build some of its programs again.
[group("web")]
[positional-arguments]
web-examples *names:
    tools/web/gallery "$@"

# Serve a folder on this computer only.
[group("web")]
web-serve folder="build/web/examples" port="8080":
    tools/web/serve "{{ folder }}" {{ port }}

# Draw the examples in a headless browser and on the desktop, both on software drivers, and make a page in `build/web/looks` that shows them side by side.
[group("web")]
[positional-arguments]
web-looks *names:
    tools/web/looks "$@"

# Build an example as WebAssembly, and check that the page answers every call it makes.
[group("web")]
web-check *names:
    tools/web/check {{ names }}
