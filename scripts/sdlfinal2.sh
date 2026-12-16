#!/bin/sh
export PATH=/gg/bin:$PATH
D=/mnt/d/tmp/wos-libs/sdlbuild
B=/mnt/d/tmp/wos-libs/sdltest
G=/gg/ppc-warpos
LD=/home/dennis/bu-ppc-install/bin/ppc-amigaos-ld
cd $D || exit 1
echo "=== 1. re-archive with the underscore-free hunk objects ==="
rm -f libSDL.a
OBJS=""
while read -r src; do OBJS="$OBJS $(basename "$src" .c).o"; done < ppc56.txt
ppc-morphos-ar rc libSDL.a $OBJS SDL_amigaevents_68k.o SDL_cgxwm_68k.o SDL_wait_68k.o 2>/dev/null
ppc-morphos-ranlib libSDL.a 2>/dev/null
printf "  libSDL.a %s b, %s members   HA %s LO %s\n" "$(stat -c%s libSDL.a)" \
  "$(ppc-morphos-ar t libSDL.a | wc -l)" \
  "$(ppc-morphos-readelf -r libSDL.a 2>/dev/null | grep -c R_PPC_ADDR16_HA)" \
  "$(ppc-morphos-readelf -r libSDL.a 2>/dev/null | grep -c R_PPC_ADDR16_LO)"

cd $B || exit 1
H="-b amiga $D/SDL_amigaevents_68k.o $D/SDL_cgxwm_68k.o $D/SDL_wait_68k.o -b default"
try() {
  for t in checkkeys testwm; do
    rm -f $t.exe
    $LD -s -o $t.exe /mnt/d/tmp/wosstart/wosstart68k.o $G/lib/startupwos.o $t.o \
       $2 $D/libSDL.a -L$G/newlib/lib -L$G/lib \
       -lgccwos -lm -lglosswos -lcwos -lglosswos -lgccwos $G/lib/end.o 2> $t.log
    printf "  %-9s %-12s %-12s undef %-3s first4 %s\n" "$1" "$t.exe" \
      "$([ -f $t.exe ] && stat -c'%s b' $t.exe || echo FAILS)" \
      "$(grep -c 'undefined reference' $t.log)" \
      "$([ -f $t.exe ] && od -An -tx1 -N4 $t.exe | tr -d ' ' || echo -)"
    grep -o "undefined reference to \`[A-Za-z_0-9.]*'" $t.log | sort -u | head -6 | sed 's/^/              /'
  done
}
echo
echo "=== 2. archive only, no -b amiga (what a library user would do) ==="
try "archive" ""
echo
echo "=== 3. the three objects also named with -b amiga ==="
try "-b amiga" "$H"

echo
echo "=== 4. deliver if both built ==="
if [ -f checkkeys.exe ] && [ -f testwm.exe ]; then
  cp checkkeys.exe /mnt/d/Downloads/checkkeys && cp testwm.exe /mnt/d/Downloads/testwm
  printf "  delivered: checkkeys %s b, testwm %s b\n" \
    "$(stat -c%s /mnt/d/Downloads/checkkeys)" "$(stat -c%s /mnt/d/Downloads/testwm)"
else
  echo "  nothing delivered"
fi
