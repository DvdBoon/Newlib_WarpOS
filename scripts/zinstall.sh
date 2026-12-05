#!/bin/sh
export PATH=/gg/bin:$PATH
Z=/mnt/d/tmp/wos-libs/zlib/zlib-1.4
G=/mnt/d/tmp/gcctest
V=/mnt/d/tmp/wosstart
L=/gg/ppc-warpos/lib
NL=/gg/ppc-warpos/newlib/lib
INC=/gg/ppc-warpos/include
LD=/home/dennis/bu-ppc-install/bin/ppc-warpos-ld

cd $Z || exit 1
cp libz.a /tmp/z_before.a

echo "##### 1. bake configure's two decisions into zconf.h, as configure:686 and :701 do #####"
cp zconf.h /tmp/zconf.orig
sed "/^#if HAVE_UNISTD_H-0.* may be/s/ HAVE_UNISTD_H-0\(.*\) may be/ 1\1 was/" zconf.h > /tmp/zc1.h
sed "/^#if HAVE_STDARG_H-0.* may be/s/ HAVE_STDARG_H-0\(.*\) may be/ 1\1 was/" /tmp/zc1.h > zconf.h
echo "  --- the two lines, before and after ---"
grep -n "HAVE_UNISTD_H\|HAVE_STDARG_H" /tmp/zconf.orig | sed 's/^/    was: /'
grep -n "HAVE_UNISTD_H\|HAVE_STDARG_H" zconf.h | sed 's/^/    now: /'

echo
echo "##### 2. rebuild WITHOUT the -D flags, so header and archive agree #####"
rm -f *.o libz.a
make -f Makefile.in libz.a \
  CC="ppc-morphos-gcc --specs=warpup" \
  AR="ppc-morphos-ar" ARFLAGS=rcs \
  RANLIB="ppc-morphos-ranlib" \
  CFLAGS="-O2" > /tmp/z2.log 2>&1
printf "  make exit: %s   errors: %s   warnings: %s\n" "$?" \
  "$(grep -c 'error:' /tmp/z2.log)" "$(grep -c 'warning:' /tmp/z2.log)"
grep -E "error:|warning:" /tmp/z2.log | head -8 | sed 's/^/    /'
printf "  new: %s bytes   previous: %s bytes\n" \
  "$(stat -c%s libz.a)" "$(stat -c%s /tmp/z_before.a)"
if cmp -s libz.a /tmp/z_before.a; then
  echo "  IDENTICAL to the archive your run exercised"
else
  echo "  DIFFERS from the archive your run exercised - stopping"
  cmp -l libz.a /tmp/z_before.a 2>/dev/null | wc -l | sed 's/^/    differing bytes: /'
  exit 1
fi

echo
echo "##### 3. strip --strip-debug, confirm no exported symbol is lost #####"
ppc-morphos-nm libz.a 2>/dev/null | awk '$2=="T"||$2=="D"||$2=="B"||$2=="R"{print $2" "$3}' | sort -u > /tmp/z_pre.glob
cp libz.a /tmp/z_strip.a
ppc-morphos-strip --strip-debug /tmp/z_strip.a 2>/tmp/z_strip.err
ppc-morphos-ranlib /tmp/z_strip.a 2>>/tmp/z_strip.err
ppc-morphos-nm /tmp/z_strip.a 2>/dev/null | awk '$2=="T"||$2=="D"||$2=="B"||$2=="R"{print $2" "$3}' | sort -u > /tmp/z_post.glob
printf "  %s -> %s bytes   globals %s -> %s   lost: %s\n" \
  "$(stat -c%s libz.a)" "$(stat -c%s /tmp/z_strip.a)" \
  "$(wc -l < /tmp/z_pre.glob)" "$(wc -l < /tmp/z_post.glob)" \
  "$(comm -23 /tmp/z_pre.glob /tmp/z_post.glob | wc -l)"
comm -23 /tmp/z_pre.glob /tmp/z_post.glob | head -5 | sed 's/^/    /'
[ -s /tmp/z_strip.err ] && head -3 /tmp/z_strip.err | sed 's/^/    /'

echo
echo "##### 4. install, with backups #####"
[ -f $NL/libz.a.pre-fix ]   || cp $NL/libz.a   $NL/libz.a.pre-fix
[ -f $INC/zlib.h.pre-fix ]  || cp $INC/zlib.h  $INC/zlib.h.pre-fix
[ -f $INC/zconf.h.pre-fix ] || cp $INC/zconf.h $INC/zconf.h.pre-fix
cp /tmp/z_strip.a $NL/libz.a
cp zlib.h  $INC/zlib.h
cp zconf.h $INC/zconf.h
ls -l $NL/libz.a* $INC/zlib.h* $INC/zconf.h* | awk '{printf "    %-48s %s\n",$NF,$5}'
printf "  installed HA=%s LO=%s\n" \
  "$(ppc-morphos-readelf -r $NL/libz.a 2>/dev/null | grep -c R_PPC_ADDR16_HA)" \
  "$(ppc-morphos-readelf -r $NL/libz.a 2>/dev/null | grep -c R_PPC_ADDR16_LO)"
printf "  installed header says: %s\n" "$(grep '#define ZLIB_VERSION' $INC/zlib.h)"

echo
echo "##### 5. rebuild the test from the INSTALLED header and archive only #####"
ppc-morphos-gcc --specs=warpup -O2 -c $G/ztest.c -o /tmp/zt_i.o 2>/tmp/zt_i.log
printf "  compile exit: %s   errors: %s   warnings: %s\n" "$?" \
  "$(grep -c 'error:' /tmp/zt_i.log)" "$(grep -c 'warning:' /tmp/zt_i.log)"
grep -E "error:|warning:" /tmp/zt_i.log | head -5 | sed 's/^/    /'
echo "  --- which zlib.h this time? ---"
ppc-morphos-gcc --specs=warpup -O2 -E $G/ztest.c 2>/dev/null \
  | grep -oE '"[^"]*zlib\.h"' | sort -u | sed 's/^/    /'
$LD -s -o /tmp/zt_i.exe $V/wosstart68k.o $L/startupwos.o /tmp/zt_i.o \
   -L$NL -L$L -lz -lgccwos -lm -lglosswos -lcwos -lglosswos -lgccwos $L/end.o \
   > /tmp/zt_i.out 2> /tmp/zt_i.trace
printf "  ld exit: %s   size: %s   undefined: %s\n" "$?" \
  "$(stat -c%s /tmp/zt_i.exe 2>/dev/null)" \
  "$(grep -c 'undefined reference' /tmp/zt_i.trace)"
grep 'undefined reference' /tmp/zt_i.trace | head -5 | sed 's/^/    /'
if cmp -s /tmp/zt_i.exe /mnt/d/Downloads/ztest_warpos.exe; then
  echo "  byte-identical to the binary that scored 1023"
else
  printf "  differs (%s / %s bytes)\n" \
    "$(stat -c%s /tmp/zt_i.exe 2>/dev/null)" \
    "$(stat -c%s /mnt/d/Downloads/ztest_warpos.exe)"
fi
