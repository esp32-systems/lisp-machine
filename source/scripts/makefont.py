#!/usr/bin/env python3
# *******************************************************************************************
#
#       Name :      makefont.py
#       Purpose :   Make components/blitter/src/fontdata.c, the machine's fonts, from DejaVu's.
#       Date :      27th December 2026
#       Author :    Paul Robson (paul@robsons.org.uk) and claude.ai
#
# *******************************************************************************************
#
#       Only for changing the fonts : what it makes is kept in the repository. It needs Pillow, and
#       DejaVu's fonts (Debian's fonts-dejavu-core), whose licence is components/blitter/LICENSE.dejavu.
#
#       A character is a mask of 4 bits a pixel, 0 for paper and 15 for ink, the left one in the high half of
#       its byte, each line starting a new byte. 32 to 126 and 160 to 255 are Latin-1. 1 to 16 are signs.
#
import os,sys
from PIL import Image,ImageDraw,ImageFont
SOURCE = sys.argv[1] if len(sys.argv) > 1 else "/usr/share/fonts/truetype/dejavu"
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)),"..","components","blitter","src","fontdata.c")
SIGNS = "\u00D7\u25B2\u25BC\u25C0\u25B6\u2261\u2713\u2026\u25A1\u25A0\u25CF\u25CB\u2192\u2190\u2191\u2193"
#        name     file                   size  line  width (0 : each its own)
FONTS = [("mono","DejaVuSansMono",       15,   18,   9),
         ("bold","DejaVuSansMono-Bold",  15,   18,   9),
         ("sans","DejaVuSans",           14,   18,   0),
         ("title","DejaVuSans-Bold",     14,   18,   0),
         ("big","DejaVuSans-Bold",       24,   30,   0),
         ("small","DejaVuSansMono",      12,   14,   7)]

def Character(code):                                                            # What to draw for it, or None
    if 1 <= code <= len(SIGNS):
        return SIGNS[code - 1]
    return chr(code) if 32 <= code < 127 or 160 <= code < 256 else None

out = [ "// *******************************************************************************************","//",
        "//      Name :      fontdata.c","//      Purpose :   The fonts, made by source/scripts/makefont.py from DejaVu's (LICENSE.dejavu)",
        "//      Date :      27th December 2026","//      Author :    Paul Robson (paul@robsons.org.uk) and claude.ai","//",
        "// *******************************************************************************************","",
        '#include "blitter_module_local.h"',"" ]
table = []
for name,file,size,height,fixed in FONTS:
    font = ImageFont.truetype(os.path.join(SOURCE,file + ".ttf"),size)
    ascent,descent = font.getmetrics()
    baseline = (height - (ascent + descent)) // 2 + ascent
    data,where,widths = [],[ 0 ] * 256,[ 0 ] * 256
    for code in range(256):
        c = Character(code)
        if c is None:
            continue
        width = fixed or max(1,round(font.getlength(c)))
        image = Image.new("L",(width,height),0)
        x = (width - font.getlength(c)) / 2 if code < 32 else 0
        ImageDraw.Draw(image).text((x,baseline),c,font = font,fill = 255,anchor = "ls")
        where[code],widths[code] = len(data),width
        for y in range(height):
            row = [ (image.getpixel((i,y)) + 8) // 17 for i in range(width) ] + [ 0 ]
            data += [ row[i] << 4 | row[i + 1] for i in range(0,width,2) ]
    out.append("static const uint8_t {0}Data[{1}] = {{".format(name,len(data)))
    out += [ "    " + ",".join(map(str,data[i:i + 40])) + "," for i in range(0,len(data),40) ] + [ "};" ]
    for what,kind,values in (("Where","uint16_t",where),("Widths","uint8_t",widths)):
        out.append("static const {0} {1}{2}[256] = {{".format(kind,name,what))
        out += [ "    " + ",".join(map(str,values[i:i + 32])) + "," for i in range(0,256,32) ] + [ "};" ]
    table.append("    {{ {0},{1},{2},{3}Data,{3}Where,{3}Widths,sizeof({3}Data) }},".format(height,fixed,baseline,name))
    print("{0:6} {1} bytes, {2} high, {3} wide".format(name,len(data),height,fixed or "each its own"))
out += [ "","const BLTFONT bltFonts[BLT_FONTS] = {" ] + table + [ "};","" ]
open(OUT,"w").write("\n".join(out))
