import re

from generated import ROOT, write_or_check

HERE = ROOT / "tools/gpu"
WIDEST = 140
NUMBERS = {"uint32_t", "WGPUBool", "WGPUTextureFormat"}
VALUES = {"WGPUFuture", "WGPURequestDeviceCallbackInfo"}

header = (HERE / "wgpu_bitey.h").read_text()
enums = set(re.findall(r"^\} (\w+);", "\n".join(re.findall(r"^typedef enum .*?^\} \w+;", header, re.M | re.S)), re.M))


def snake(name):
    return re.sub(r"(?<=[a-z0-9])(?=[A-Z])", "_", name).lower()


def blood(kind):
    if kind in VALUES:
        return f"bgpu_native.{kind.removeprefix('WGPU')}"
    if kind in NUMBERS or kind in enums:
        return "u32"
    return "u64"


def head(name, takes, gives):
    line = f"pub fn {name}({', '.join(takes)}){gives} {{"
    if len(line) <= WIDEST:
        return [line]
    return [f"pub fn {name}(", *(f"    {one}," for one in takes), f"){gives} {{"]


out = ["namespace bitey_native", "", "priv bundle Everything = { bgpu.Gpu, bgpu_native.C, Ngx, bgpu_native.NativeLog }"]
for result, name, parameters in re.findall(r"^(\S+) (wgpuBitey\w+)\((.*)\);$", header, re.M):
    takes, passes = [], []
    for parameter in parameters.split(", "):
        kind, word = parameter.rsplit(" ", 1)
        one = ("move " if kind in VALUES else "") + snake(word.lstrip("*"))
        takes.append(f"{one}: {'u64' if '*' in word else blood(kind)}")
        passes.append(one)
    gives = "" if result == "void" else f" -> {blood(result)}"
    own = snake(name.removeprefix("wgpu"))
    out += [
        "",
        f'@export("{name}")',
        *head(own, takes, gives),
        "    provide { std.Unsafe } {",
        "        provide { Everything } {",
        f"            do_{own}({', '.join(passes)})",
        "        }",
        "    }",
        "}",
    ]
write_or_check("gpu", {HERE / "bitey/exports.blood": "\n".join(out) + "\n"})
