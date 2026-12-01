#!/bin/sh
export PATH=/gg/bin:$PATH
Z=/mnt/d/tmp/wos-libs/zlib/zlib-1.4
OLD=/gg/ppc-warpos/newlib/lib/libz.a

cd $Z || exit 1

echo "##### 1. build with upstream's Makefile.in, cross tools overridden #####"
rm -f *.o libz.a
make -f Makefile.in libz.a \
  CC="ppc-morphos-gcc --specs=warpup" \
  AR="ppc-morphos-ar" ARFLAGS=rcs \
  RANLIB="ppc-morphos-ranlib" \
  CFLAGS="-O2 -DHAVE_UNISTD_H=1 -DHAVE_STDARG_H=1" \
  > /tmp/z.log 2>&1
rc=$?
printf "  make exit: %s   errors: %s   warnings: %s\n" "$rc" \
  "$(grep -c 'error:' /tmp/z.log)" "$(grep -c 'warning:' /tmp/z.log)"

echo
echo "##### 2. every error #####"
grep -n "error:" /tmp/z.log | head -15 | sed 's/^/  /'
[ "$(grep -c 'error:' /tmp/z.log)" = "0" ] && echo "  (none)"

echo
echo "##### 3. every warning #####"
grep "warning:" /tmp/z.log | sed 's/^/  /'
[ "$(grep -c 'warning:' /tmp/z.log)" = "0" ] && echo "  (none)"

echo
echo "##### 4. what actually got compiled #####"
grep -c "ppc-morphos-gcc" /tmp/z.log | sed 's/^/  gcc invocations: /'
ls -1 *.o 2>/dev/null | tr '\n' ' ' | fold -w 100 -s | sed 's/^/  /'
echo

echo
echo "##### 5. the archive #####"
if [ ! -f libz.a ]; then
  echo "  NOT BUILT - tail of the log:"
  tail -20 /tmp/z.log | sed 's/^/    /'
  exit 1
fi
printf "  new libz.a:      %s bytes\n" "$(stat -c%s libz.a)"
printf "  installed 1.2.11: %s bytes\n" "$(stat -c%s $OLD)"
printf "  new      HA=%s LO=%s\n" \
  "$(ppc-morphos-readelf -r libz.a 2>/dev/null | grep -c R_PPC_ADDR16_HA)" \
  "$(ppc-morphos-readelf -r libz.a 2>/dev/null | grep -c R_PPC_ADDR16_LO)"
printf "  existing HA=%s LO=%s\n" \
  "$(ppc-morphos-readelf -r $OLD 2>/dev/null | grep -c R_PPC_ADDR16_HA)" \
  "$(ppc-morphos-readelf -r $OLD 2>/dev/null | grep -c R_PPC_ADDR16_LO)"
printf "  version string in the new archive: %s\n" \
  "$(strings -a libz.a | grep -oE '^1\.[0-9]+(\.[0-9]+)?$' | sort -u | tr '\n' ' ')"

echo
echo "##### 6. exported symbols: 1.4 against the installed 1.2.11 #####"
ppc-morphos-nm libz.a 2>/dev/null | awk '$2=="T"{print $3}' | sort -u > /tmp/z_new.sym
ppc-morphos-nm $OLD    2>/dev/null | awk '$2=="T"{print $3}' | sort -u > /tmp/z_old.sym
printf "  1.4: %s   1.2.11: %s\n" "$(wc -l < /tmp/z_new.sym)" "$(wc -l < /tmp/z_old.sym)"
echo "  --- in 1.2.11 but NOT in 1.4 (these would break existing users) ---"
comm -23 /tmp/z_old.sym /tmp/z_new.sym | sed 's/^/    /'
printf "    (blank = nothing lost)\n"
echo "  --- new in 1.4 ---"
comm -13 /tmp/z_old.sym /tmp/z_new.sym | sed 's/^/    /'
printf "    (blank = nothing added)\n"

echo
echo "##### 7. z_off_t: what did it become? #####"
printf '#include <zlib.h>\nchar a[sizeof(z_off_t)==4?1:-1];\nchar b[sizeof(z_off64_t)==8?1:-1];\n' > /tmp/zoff.c
ppc-morphos-gcc --specs=warpup -I$Z -c /tmp/zoff.c -o /tmp/zoff.o 2>/tmp/zoff.log
printf "  with the NEW header: sizeof(z_off_t)==4 and z_off64_t==8: %s\n" \
  "$([ -f /tmp/zoff.o ] && echo BOTH HOLD || echo NO)"
grep "error" /tmp/zoff.log | head -3 | sed 's/^/    /'
