#!/usr/bin/env python3
"""Rebuild the shipped latin-ext fonts with fonttools==4.61.1 (no downloads)."""

import argparse
from io import BytesIO
from pathlib import Path

from fontTools import subset
from fontTools.otlLib.maxContextCalc import maxCtxFont
from fontTools.ttLib import TTFont


FONT_DIR = Path(__file__).resolve().parents[1] / "data" / "fonts"
# The original latin-ext repertoire, plus the precomposed Vietnamese vowels.
UNICODES = "0,A,D,20-7E,A0-24F,259,2B0-2FF,370-3FF,1EA0-1EF9,2000-203A,20A0-20D0,2122,2200-22FF,25A0-25FF,FEFF"


def rebuild(source, latin):
    options = subset.Options(
        glyph_names=True, layout_features=["*"], legacy_cmap=True,
        name_IDs=["*"], name_languages=["*"], name_legacy=True,
        notdef_outline=True, recommended_glyphs=True,
        recalc_bounds=False, recalc_timestamp=False, harfbuzz_repacker=False,
        prune_unicode_ranges=False, prune_codepage_ranges=False,
    )
    options.no_subset_tables.append("FFTM")
    with subset.load_font(source, options) as font, TTFont(latin) as latin_font:
        # FontTools retains the MacRoman entries by glyph name, not Unicode.
        mac_roman = {glyph for table in font["cmap"].tables if (table.platformID, table.platEncID) == (1, 0)
                     for glyph in table.cmap.values()}
        subsetter = subset.Subsetter(options)
        subsetter.populate(unicodes=subset.parse_unicodes(UNICODES), glyphs=mac_roman)
        subsetter.subset(font)
        # Recalculate the ink bounding box and horizontal aggregates. Do not
        # remeasure the shipped M+ vertical header from unchanged vmtx extrema.
        font["maxp"].recalc(font)
        font["hhea"].recalc(font)
        if "vhea" in font:
            # These M+ Latin and original latin-ext faces have the same ascent.
            # The wider multilingual glyphs use a different vertical line metric.
            font["vhea"].ascent = latin_font["vhea"].ascent
        metrics = font["OS/2"]
        if metrics.version >= 3:
            # Noto Serif's average depends on which glyphs are included.
            metrics.recalcAvgCharWidth(font)
            metrics.usMaxContext = max(latin_font["OS/2"].usMaxContext, maxCtxFont(font))
        with BytesIO() as result:
            subset.save_font(font, result, options)
            return result.getvalue()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true", help="verify rather than overwrite the released files")
    args = parser.parse_args()
    for source in sorted(FONT_DIR.glob("*-multilingual.ttf")):
        stem = source.name.removesuffix("-multilingual.ttf")
        target = FONT_DIR / f"{stem}-latin-ext.ttf"
        data = rebuild(source, FONT_DIR / f"{stem}-latin.ttf")
        if args.check:
            if target.read_bytes() != data:
                parser.exit(1, f"{target.name}: generated data differs\n")
        else:
            target.write_bytes(data)


if __name__ == "__main__":
    main()
