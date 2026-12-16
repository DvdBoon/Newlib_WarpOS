#!/bin/sh
export PATH=/gg/bin:$PATH
Z=/mnt/d/tmp/wos-libs/zlib/zlib-1.4
K=/mnt/d/tmp/wos-libs/zlib/keep
G=/mnt/d/tmp/gcctest
V=/mnt/d/tmp/wosstart
L=/gg/ppc-warpos/lib
NL=/gg/ppc-warpos/newlib/lib
INC=/gg/ppc-warpos/include
LD=/home/dennis/bu-ppc-install/bin/ppc-amigaos-ld

echo "##### 1. the tree holds variant B, the one I verified #####"
if cmp -s $Z/libz.a $K/B.a; then echo "  confirmed identical to B.a"; else echo "  NOT B - stopping"; exit 1; fi
printf "  zconf.h line 446: %s\n" "$(sed -n '446p' $Z/zconf.h)"
printf "  zconf.h line 450: %s\n" "$(sed -n '450p' $Z/zconf.h)"

echo
echo "##### 2. strip --strip-debug #####"
ppc-morphos-nm $Z/libz.a 2>/dev/null | awk '$2=="T"||$2=="D"||$2=="B"||$2=="R"{print $2" "$3}' | sort -u > $K/pre.glob
cp $Z/libz.a $K/S.a
ppc-morphos-strip --strip-debug $K/S.a 2>$K/strip.err
ppc-morphos-ranlib $K/S.a 2>>$K/strip.err
ppc-morphos-nm $K/S.a 2>/dev/null | awk '$2=="T"||$2=="D"||$2=="B"||$2=="R"{print $2" "$3}' | sort -u > $K/post.glob
printf "  %s -> %s bytes   globals %s -> %s   lost %s\n" \
  "$(stat -c%s $Z/libz.a)" "$(stat -c%s $K/S.a)" \
  "$(wc -l < $K/pre.glob)" "$(wc -l < $K/post.glob)" \
  "$(comm -23 $K/pre.glob $K/post.glob | wc -l)"
comm -23 $K/pre.glob $K/post.glob | head -5 | sed 's/^/    /'
[ -s $K/strip.err ] && head -3 $K/strip.err | sed 's/^/    /'

echo
echo "##### 3. install, with backups #####"
[ -f $NL/libz.a.pre-fix ]   || cp $NL/libz.a   $NL/libz.a.pre-fix
[ -f $INC/zlib.h.pre-fix ]  || cp $INC/zlib.h  $INC/zlib.h.pre-fix
[ -f $INC/zconf.h.pre-fix ] || cp $INC/zconf.h $INC/zconf.h.pre-fix
cp $K/S.a    $NL/libz.a
cp $Z/zlib.h  $INC/zlib.h
cp $Z/zconf.h $INC/zconf.h
ls -l $NL/libz.a* $INC/zlib.h* $INC/zconf.h* 2>/dev/null | awk '{printf "    %-46s %8s\n",$NF,$5}'
printf "  installed HA=%s LO=%s\n" \
  "$(ppc-morphos-readelf -r $NL/libz.a 2>/dev/null | grep -c R_PPC_ADDR16_HA)" \
  "$(ppc-morphos-readelf -r $NL/libz.a 2>/dev/null | grep -c R_PPC_ADDR16_LO)"
printf "  installed header: %s\n" "$(grep '#define ZLIB_VERSION' $INC/zlib.h)"

echo
echo "##### 4. rebuild the test from the INSTALLED header and archive only #####"
ppc-morphos-gcc --specs=warpup -O2 -c $G/ztest.c -o $K/zt.o 2>$K/zt.log
printf "  compile exit: %s   errors: %s   warnings: %s\n" "$?" \
  "$(grep -c 'error:' $K/zt.log)" "$(grep -c 'warning:' $K/zt.log)"
grep -E "error:|warning:" $K/zt.log | head -5 | sed 's/^/    /'
echo "  --- which zlib.h, with no -I of my own? ---"
ppc-morphos-gcc --specs=warpup -O2 -E $G/ztest.c 2>/dev/null \
  | grep -oE '"[^"]*zlib\.h"' | sort -u | sed 's/^/    /'
$LD -s -o $K/zt.exe $V/wosstart68k.o $L/startupwos.o $K/zt.o \
   -L$NL -L$L -lz -lgccwos -lm -lglosswos -lcwos -lglosswos -lgccwos $L/end.o \
   > $K/zt.out 2> $K/zt.trace
printf "  ld exit: %s   size: %s   undefined: %s\n" "$?" \
  "$(stat -c%s $K/zt.exe 2>/dev/null)" \
  "$(grep -c 'undefined reference' $K/zt.trace)"
grep 'undefined reference' $K/zt.trace | head -5 | sed 's/^/    /'
if cmp -s $K/zt.exe /mnt/d/Downloads/ztest_warpos.exe; then
  echo "  byte-identical to the binary that scored 1023"
else
  printf "  differs (%s / %s bytes), differing bytes: %s\n" \
    "$(stat -c%s $K/zt.exe 2>/dev/null)" \
    "$(stat -c%s /mnt/d/Downloads/ztest_warpos.exe)" \
    "$(cmp -l $K/zt.exe /mnt/d/Downloads/ztest_warpos.exe 2>/dev/null | wc -l)"
fi
