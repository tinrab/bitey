import sys
from pathlib import Path

from fontTools import subset
from fontTools.ttLib import TTCollection

RANGES = """
0020-007E 00A0-017F 018F 0192 01A0-01A1 01AF-01B0 01CD-01DC 01E6-01EB 01F4-01F5 01F8-021B 021E-021F
0226-0233 0237 0259 02BB-02BC 02C6-02C7 02C9 02D8-02DD 0300-0328 0384-03CE 0400-045F 0490-04A1
04AA-04BB 04D8-04D9 04E8-04E9 1E80-1E85 1E9E 1EA0-1EF9 2000-2027 202F-203A 2044 2070-208F 20A0-20C0
2113 2116 2122 2126 2150-215E 2190-2199 21B5 21E7 2202 2206 220F-2212 2215 2219-221A 221E 222B 2248
2260-2265 2318 2325 232B 25A0-25A1 25B2-25BF 25CA-25CB 25CF 2605-2606 2713 2717 FB01-FB02 FFFD
"""
FEATURES = ["kern", "mark", "mkmk", "ccmp", "locl", "tnum", "zero", "case"]
WEIGHTS = {"Inter Regular": "Inter-Regular", "Inter Medium": "Inter-Medium", "Inter Bold": "Inter-Bold"}


def letters():
    for part in RANGES.split():
        low, _, high = part.partition("-")
        yield from range(int(low, 16), int(high or low, 16) + 1)


def main():
    source, folder = sys.argv[1], Path(sys.argv[2])
    for font in TTCollection(source).fonts:
        name = WEIGHTS.get(font["name"].getDebugName(4))
        if name is None:
            continue
        options = subset.Options()
        options.layout_features = FEATURES
        options.hinting = False
        options.glyph_names = False
        options.notdef_outline = True
        options.name_IDs = ["*"]
        options.name_languages = ["*"]
        options.drop_tables += ["DSIG", "STAT", "gasp", "meta"]
        cutter = subset.Subsetter(options)
        cutter.populate(unicodes=list(letters()))
        cutter.subset(font)
        font.flavor = None
        font.recalcTimestamp = False
        font.save(folder / f"{name}.ttf")


main()
