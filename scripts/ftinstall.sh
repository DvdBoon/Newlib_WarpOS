#!/bin/sh
# Campaign step 6 for freetype 2.15.0 + SDL_ttf 2.0.11.
# Aborts before touching /gg if the strip loses a single export.
export PATH=/gg/bin:$PATH
BU=/home/dennis/bu-ppc-install/bin
G=/gg/ppc-warpos
L=$G/newlib/lib
S=/mnt/d/tmp/wos-libs/freetype/freetype-2.15.0
B=/mnt/d/tmp/ftbuild
T=/mnt/d/tmp/wos-libs/sdl_ttf/SDL_ttf-2.0.11
W=/mnt/d/tmp/ftinst; rm -rf $W; mkdir -p $W; cd $W || exit 1

fail() { echo "  ABORT: $*"; exit 1; }

echo "=== 1. the two built archives ==="
for p in $B/libfreetype.a $T/libSDL_ttf.a; do
  [ -f "$p" ] || fail "$p missing"
  printf "  %-46s %8s b  %3s members  HA %s LO %s\n" "$p" "$(stat -c%s $p)" \
    "$($BU/ppc-amigaos-ar t $p | wc -l)" \
    "$($BU/ppc-amigaos-objdump -r $p 2>/dev/null | grep -c R_PPC_ADDR16_HA)" \
    "$($BU/ppc-amigaos-objdump -r $p 2>/dev/null | grep -c R_PPC_ADDR16_LO)"
done

echo
echo "=== 2. strip --strip-debug on COPIES, never --strip-unneeded ==="
cp $B/libfreetype.a ft.a || exit 1
cp $T/libSDL_ttf.a  tt.a || exit 1
for a in ft.a tt.a; do
  $BU/ppc-amigaos-nm $a 2>/dev/null | awk 'NF>=3 && $2!="U"{print $2" "$3}' | sort -u > $a.before
  ppc-morphos-strip --strip-debug $a || fail "strip failed on $a"
  ppc-morphos-ranlib $a            || fail "ranlib failed on $a"
  $BU/ppc-amigaos-nm $a 2>/dev/null | awk 'NF>=3 && $2!="U"{print $2" "$3}' | sort -u > $a.after
  LOST=$(comm -23 $a.before $a.after | wc -l)
  printf "  %-8s %9s b -> %9s b   defs before %s after %s   LOST %s\n" "$a" \
    "$(stat -c%s $B/libfreetype.a 2>/dev/null)" "$(stat -c%s $a)" \
    "$(wc -l < $a.before)" "$(wc -l < $a.after)" "$LOST"
  comm -23 $a.before $a.after | head -8 | sed 's/^/      lost: /'
  [ "$LOST" -eq 0 ] || fail "strip lost $LOST definitions from $a (libpthread lesson)"
  # and the relocation promise must survive the strip
  H=$($BU/ppc-amigaos-objdump -r $a 2>/dev/null | grep -c R_PPC_ADDR16_HA)
  O=$($BU/ppc-amigaos-objdump -r $a 2>/dev/null | grep -c R_PPC_ADDR16_LO)
  printf "      after strip: HA %s LO %s\n" "$H" "$O"
  [ "$H" -eq 0 ] && [ "$O" -eq 0 ] || fail "$a has HA/LO after strip"
done

echo
echo "=== 3. backups (.pre-fix), refusing to clobber an existing one ==="
for a in libfreetype.a libSDL_ttf.a; do
  if [ -f $L/$a.pre-fix ]; then
    printf "  %s.pre-fix already exists -- left as it is\n" "$a"
  else
    cp -p $L/$a $L/$a.pre-fix || fail "backup of $a failed"
    printf "  %-16s -> %s.pre-fix  %s b\n" "$a" "$a" "$(stat -c%s $L/$a.pre-fix)"
  fi
done
TAR=$G/include/freetype-headers.pre-fix.tar
if [ -f $TAR ]; then
  echo "  header tar already exists -- left as it is"
else
  ( cd $G/include && tar cf $TAR freetype ft2build.h ) || fail "header backup failed"
  printf "  include/freetype + ft2build.h -> %s  %s b\n" "$TAR" "$(stat -c%s $TAR)"
fi

echo
echo "=== 4. install the archives ==="
cp ft.a $L/libfreetype.a || fail "install libfreetype.a"
cp tt.a $L/libSDL_ttf.a  || fail "install libSDL_ttf.a"
for a in libfreetype.a libSDL_ttf.a; do
  printf "  %-16s now %9s b, %3s members\n" "$a" "$(stat -c%s $L/$a)" "$($BU/ppc-amigaos-ar t $L/$a | wc -l)"
done

echo
echo "=== 5. headers: replace the tree wholesale so no 2.9.1 file survives ==="
printf "  before: %s files\n" "$(find $G/include/freetype -type f | wc -l)"
rm -rf $G/include/freetype || fail "could not clear old header tree"
cp -r $S/include/freetype $G/include/freetype || fail "header copy"
cp $S/include/ft2build.h $G/include/ft2build.h || fail "ft2build.h"
[ -d $S/include/dlg ] && cp -r $S/include/dlg $G/include/dlg
# the installed ftmodule.h must match the archive: 19 modules, hvf removed
cp $B/cfg/freetype/config/ftmodule.h $G/include/freetype/config/ftmodule.h || fail "ftmodule.h"
printf "  after:  %s files   ftmodule.h modules %s, hvf lines %s\n" \
  "$(find $G/include/freetype -type f | wc -l)" \
  "$(grep -c FT_USE_MODULE $G/include/freetype/config/ftmodule.h)" \
  "$(grep -c hvf $G/include/freetype/config/ftmodule.h)"
printf "  SDL_ttf.h: %s\n" \
  "$(cmp -s $G/include/sdl/SDL_ttf.h $T/SDL_ttf.h && echo 'byte-identical, no-op' || echo 'DIFFERS -- not installed, check')"

echo
echo "=== 6. post-install: do libSDL_ttf's 20 imports resolve against the new lib? ==="
$BU/ppc-amigaos-nm $L/libfreetype.a 2>/dev/null | awk 'NF>=3 && $2!="U"{print $3}' | sort -u > ftnew.sym
$BU/ppc-amigaos-nm $L/libSDL_ttf.a  2>/dev/null | awk '$1=="U"{print $2}' | sort -u > ttneed.sym
MISS=0
while read -r s; do
  case "$s" in FT_*|FTC_*|TT_*) grep -qx "$s" ftnew.sym || { echo "      MISSING $s"; MISS=$((MISS+1)); } ;; esac
done < ttneed.sym
printf "  FT_* imports unresolved: %s\n" "$MISS"
[ "$MISS" -eq 0 ] || fail "installed libfreetype.a does not satisfy libSDL_ttf.a"
printf "  installed HA %s LO %s\n" \
  "$($BU/ppc-amigaos-objdump -r $L/libfreetype.a 2>/dev/null | grep -c R_PPC_ADDR16_HA)" \
  "$($BU/ppc-amigaos-objdump -r $L/libfreetype.a 2>/dev/null | grep -c R_PPC_ADDR16_LO)"
echo "  INSTALL OK"
