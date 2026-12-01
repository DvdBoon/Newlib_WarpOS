#!/bin/sh
export PATH=/gg/bin:$PATH
B=/mnt/d/tmp/wos-libs/bzip2/bzip2-1.0.8
OLD=/gg/ppc-warpos/newlib/lib/libbz2.a

echo "##### 1. upstream's own test target: which flags per sample? #####"
sed -n '/^test:/,/^$/p' $B/Makefile | sed 's/^/  /'

echo
echo "##### 2. reference CRC-32 of each decompressed sample #####"
for n in 1 2 3; do
  printf "  sample%s.ref  %8s bytes  crc32=%s\n" "$n" "$(stat -c%s $B/sample$n.ref)" \
    "$(python3 -c "import zlib,sys;print('0x%08x'%zlib.crc32(open(sys.argv[1],'rb').read()))" $B/sample$n.ref 2>/dev/null)"
  printf "  sample%s.bz2  %8s bytes  crc32=%s\n" "$n" "$(stat -c%s $B/sample$n.bz2)" \
    "$(python3 -c "import zlib,sys;print('0x%08x'%zlib.crc32(open(sys.argv[1],'rb').read()))" $B/sample$n.bz2 2>/dev/null)"
done

echo
echo "##### 3. is /gg/os-include/bzlib.h a wrapper, like the zlib one was? #####"
printf "  %s bytes\n" "$(stat -c%s /gg/os-include/bzlib.h 2>/dev/null)"
head -14 /gg/os-include/bzlib.h 2>/dev/null | sed 's/^/    /'

echo
echo "##### 4. build libbz2.a with the cross tools #####"
cd $B || exit 1
rm -f *.o libbz2.a
make libbz2.a \
  CC="ppc-morphos-gcc --specs=warpup" \
  AR="ppc-morphos-ar" \
  RANLIB="ppc-morphos-ranlib" \
  CFLAGS="-Wall -Winline -O2 -D_FILE_OFFSET_BITS=64" \
  > /mnt/d/tmp/wos-libs/bzip2/build.log 2>&1
printf "  make exit: %s   errors: %s   warnings: %s\n" "$?" \
  "$(grep -c 'error:' /mnt/d/tmp/wos-libs/bzip2/build.log)" \
  "$(grep -c 'warning:' /mnt/d/tmp/wos-libs/bzip2/build.log)"
echo "  --- every error ---"
grep "error:" /mnt/d/tmp/wos-libs/bzip2/build.log | head -10 | sed 's/^/    /'
echo "  --- every warning ---"
grep "warning:" /mnt/d/tmp/wos-libs/bzip2/build.log | head -20 | sed 's/^/    /'

echo
echo "##### 5. the archive #####"
if [ ! -f libbz2.a ]; then
  echo "  NOT BUILT"; tail -15 /mnt/d/tmp/wos-libs/bzip2/build.log | sed 's/^/    /'; exit 1
fi
printf "  new: %s bytes   installed: %s bytes\n" "$(stat -c%s libbz2.a)" "$(stat -c%s $OLD)"
printf "  new      HA=%s LO=%s\n" \
  "$(ppc-morphos-readelf -r libbz2.a 2>/dev/null | grep -c R_PPC_ADDR16_HA)" \
  "$(ppc-morphos-readelf -r libbz2.a 2>/dev/null | grep -c R_PPC_ADDR16_LO)"
printf "  installed HA=%s LO=%s\n" \
  "$(ppc-morphos-readelf -r $OLD 2>/dev/null | grep -c R_PPC_ADDR16_HA)" \
  "$(ppc-morphos-readelf -r $OLD 2>/dev/null | grep -c R_PPC_ADDR16_LO)"
printf "  members: %s\n" "$(ppc-morphos-ar t libbz2.a | tr '\n' ' ')"

echo
echo "##### 6. exported symbols, new against installed #####"
ppc-morphos-nm libbz2.a 2>/dev/null | awk '$2=="T"{print $3}' | sort -u > /tmp/bz_new.sym
ppc-morphos-nm $OLD    2>/dev/null | awk '$2=="T"{print $3}' | sort -u > /tmp/bz_old.sym
printf "  new: %s   installed: %s\n" "$(wc -l < /tmp/bz_new.sym)" "$(wc -l < /tmp/bz_old.sym)"
echo "  --- in the installed one but not the new (would break users) ---"
comm -23 /tmp/bz_old.sym /tmp/bz_new.sym | sed 's/^/    /'
printf "    (blank = nothing lost)\n"
echo "  --- new ---"
comm -13 /tmp/bz_old.sym /tmp/bz_new.sym | sed 's/^/    /'
printf "    (blank = nothing added)\n"
