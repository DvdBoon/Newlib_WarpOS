#!/bin/sh
# freetype 2.15.0 for WarpOS -- campaign step 3.
#
# Build units are freetype's own single-file amalgamations (src/base/ftbase.c
# etc. each #include their module's sources), which is how the installed 40
# members are named.  No autoconf: an upstream configure that link-tests
# cannot be used on this cross target (campaign note).
#
# hvf is OFF: modules.cfg:54 says it needs Apple's HVF library, absent here.
# sdf and svg are ON, as upstream defaults them.
#
# TRAP, cost one failed SDL_ttf link (3 Dec): the patched ftmodule.h only wins
# if -Icfg precedes -I$S/include.  With upstream's include dir first, cpp read
# upstream's 20-module list and ftinit.o came out with U hvf_driver_class,
# while step 1 happily printed "19 modules, hvf 0" about a file nothing read.
# Step 3 now ASSERTS on the objects, not on the file.

export PATH=/gg/bin:$PATH
S=/mnt/d/tmp/wos-libs/freetype/freetype-2.15.0
B=/mnt/d/tmp/ftbuild
G=/gg/ppc-warpos
rm -rf $B; mkdir -p $B
cd $B || exit 1

CC="ppc-morphos-gcc --specs=warpup"
CFLAGS="-O2 -mrelocatable -DFT2_BUILD_LIBRARY -Icfg -I$S/include"

echo "=== 1. ftmodule.h: take 2.15.0's, minus hvf ==="
mkdir -p cfg/freetype/config
sed '/hvf_driver_class/d' $S/include/freetype/config/ftmodule.h > cfg/freetype/config/ftmodule.h
printf "  modules registered: %s (2.15.0 ships %s)\n" \
  "$(grep -c FT_USE_MODULE cfg/freetype/config/ftmodule.h)" \
  "$(grep -c FT_USE_MODULE $S/include/freetype/config/ftmodule.h)"
printf "  hvf present: %s\n" "$(grep -c hvf cfg/freetype/config/ftmodule.h)"

echo
echo "=== 2. the build units, named to match the installed 40 members ==="
UNITS="base/ftsystem base/ftdebug base/ftinit base/ftbase base/ftbbox \
base/ftbdf base/ftbitmap base/ftcid base/ftfstype base/ftgasp base/ftglyph \
base/ftgxval base/ftmm base/ftotval base/ftpatent base/ftpfr base/ftstroke \
base/ftsynth base/fttype1 base/ftwinfnt \
truetype/truetype type1/type1 cff/cff cid/type1cid pfr/pfr type42/type42 \
winfonts/winfnt pcf/pcf bdf/bdf sfnt/sfnt autofit/autofit \
pshinter/pshinter raster/raster smooth/smooth cache/ftcache \
gzip/ftgzip lzw/ftlzw bzip2/ftbzip2 psaux/psaux psnames/psnames \
sdf/sdf svg/svg"
N=0; MISSING=0
for u in $UNITS; do
  if [ -f "$S/src/$u.c" ]; then N=$((N+1)); else MISSING=$((MISSING+1)); echo "    MISSING src/$u.c"; fi
done
printf "  units found %s   missing %s\n" "$N" "$MISSING"

echo
echo "=== 3. compile ==="
OK=0; FAIL=0
for u in $UNITS; do
  [ -f "$S/src/$u.c" ] || continue
  o=$(basename $u).o
  if $CC $CFLAGS -Icfg -I$S/src/$(dirname $u) -c "$S/src/$u.c" -o "$o" 2> "$(basename $u).log"; then
    OK=$((OK+1))
  else
    FAIL=$((FAIL+1)); printf "    FAILED %s\n" "$u"
    grep -m3 -o 'error:.*' "$(basename $u).log" | sed 's/^/        /'
  fi
done
printf "  compiled %s   failed %s\n" "$OK" "$FAIL"
printf "  total warnings: %s\n" "$(cat *.log 2>/dev/null | grep -c 'warning:')"
[ "$FAIL" -gt 0 ] && exit 1

# ASSERT on the objects: the only evidence that the hvf exclusion took effect.
HVF=$(ppc-morphos-nm *.o 2>/dev/null | grep -ci hvf)
WHICH=$(ppc-morphos-gcc --specs=warpup $CFLAGS -I$S/src/base -H -E $S/src/base/ftinit.c \
        -o /dev/null 2>&1 | grep -m1 'ftmodule.h')
printf "  ftmodule.h actually read:%s\n" "${WHICH#*.}"
printf "  objects referencing hvf: %s (must be 0)\n" "$HVF"
if [ "$HVF" -ne 0 ]; then
  echo "  ASSERT FAILED: hvf excluded from ftmodule.h but still referenced -- check -I order"
  exit 1
fi

echo
echo "=== 4. THE THREE NUMBERS ==="
ppc-morphos-ar rc libfreetype.a *.o && ppc-morphos-ranlib libfreetype.a
printf "  archive %s b, %s members (installed: 891120 b, 40)\n" \
  "$(stat -c%s libfreetype.a)" "$(ppc-morphos-ar t libfreetype.a | wc -l)"
printf "  ADDR16_HA %s   ADDR16_LO %s   (installed 571 / 579)\n" \
  "$(ppc-morphos-readelf -r libfreetype.a 2>/dev/null | grep -c R_PPC_ADDR16_HA)" \
  "$(ppc-morphos-readelf -r libfreetype.a 2>/dev/null | grep -c R_PPC_ADDR16_LO)"
ppc-morphos-nm libfreetype.a 2>/dev/null | awk '$2=="T"{print $3}' | sort -u > new.T
ppc-morphos-nm $G/newlib/lib/libfreetype.a 2>/dev/null | awk '$2=="T"{print $3}' | sort -u > old.T
printf "  T symbols %s (installed %s)\n" "$(wc -l < new.T)" "$(wc -l < old.T)"
printf "  LOST from the installed set: %s\n" "$(comm -23 old.T new.T | wc -l)"
comm -23 old.T new.T | sed 's/^/      /'
printf "  gained: %s\n" "$(comm -13 old.T new.T | wc -l)"

echo
echo "=== 5. and the R class symbols, where the two LCD losses live ==="
ppc-morphos-nm libfreetype.a 2>/dev/null | awk '$2=="R"{print $3}' | sort -u > new.R
ppc-morphos-nm $G/newlib/lib/libfreetype.a 2>/dev/null | awk '$2=="R"{print $3}' | sort -u > old.R
printf "  R symbols %s (installed %s)   lost %s\n" \
  "$(wc -l < new.R)" "$(wc -l < old.R)" "$(comm -23 old.R new.R | wc -l)"
comm -23 old.R new.R | grep -E 'class' | sed 's/^/      class lost: /'

echo
echo "=== 6. does libSDL_ttf's set of 20 all resolve? ==="
MISS=0
for s in FT_Done_Face FT_Done_FreeType FT_Done_Glyph FT_Get_Char_Index \
         FT_Get_Glyph FT_Get_Kerning FT_Glyph_Stroke FT_Glyph_To_Bitmap \
         FT_Init_FreeType FT_Load_Glyph FT_MulFix FT_Open_Face \
         FT_Outline_Transform FT_Render_Glyph FT_Set_Char_Size \
         FT_Set_Charmap FT_Set_Pixel_Sizes FT_Stroker_Done FT_Stroker_New \
         FT_Stroker_Set ; do
  grep -qx "$s" new.T || { MISS=$((MISS+1)); printf "      MISSING %s\n" "$s"; }
done
printf "  of 20, missing: %s\n" "$MISS"
