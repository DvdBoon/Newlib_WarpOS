#!/bin/sh
export PATH=/gg/bin:$PATH
BU=/home/dennis/bu-ppc-install/bin
L=/gg/ppc-warpos/newlib/lib
NEW=/mnt/d/tmp/wos-libs/sdl/libSDL.a

echo "=== 1. keep the old bytes (libSDL_wos.a is byte-identical, so one copy covers both) ==="
if [ -f $L/libSDL.a.orig-20261203 ]; then
  echo "  backup already exists, leaving it"
else
  cp $L/libSDL.a $L/libSDL.a.orig-20261203
  printf "  libSDL.a.orig-20261203  %s b\n" "$(stat -c%s $L/libSDL.a.orig-20261203)"
fi

echo
echo "=== 2. install the new archive ==="
cp $NEW $L/libSDL.a
printf "  %-32s %7s b  %s members  HA %s LO %s\n" "installed libSDL.a" "$(stat -c%s $L/libSDL.a)" \
  "$($BU/ppc-amigaos-ar t $L/libSDL.a | wc -l)" \
  "$($BU/ppc-amigaos-objdump -r $L/libSDL.a 2>/dev/null | grep -c R_PPC_ADDR16_HA)" \
  "$($BU/ppc-amigaos-objdump -r $L/libSDL.a 2>/dev/null | grep -c R_PPC_ADDR16_LO)"
printf "  identical to the built archive: %s\n" "$(cmp -s $NEW $L/libSDL.a && echo yes || echo NO)"
printf "  member formats: %s\n" \
  "$($BU/ppc-amigaos-objdump -f $L/libSDL.a 2>/dev/null | grep -oE 'file format [a-z0-9-]+' | sort | uniq -c | tr '\n' ' ')"

echo
echo "=== 3. remove libSDL_wos.a ==="
rm -f $L/libSDL_wos.a
printf "  libSDL_wos.a present: %s\n" "$([ -f $L/libSDL_wos.a ] && echo STILL THERE || echo gone)"

echo
echo "=== 4. the three 68k symbols in the installed index ==="
for s in GetMessages68k InputHandler Wait68k; do
  printf "  %-18s %s\n" "$s" "$($BU/ppc-amigaos-nm --print-armap $L/libSDL.a 2>/dev/null | grep -E "^$s in " | head -1)"
done

echo
echo "=== 5. what is in that directory now, SDL-wise ==="
ls -1 $L | grep -i 'sdl' | sed 's/^/  /'
