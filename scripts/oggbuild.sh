#!/bin/sh
export PATH=/gg/bin:$PATH
D=/mnt/d/tmp/wos-libs/libogg
O=$D/libogg-1.3.6
A=/gg/ppc-warpos/newlib/lib/libogg.a
INC=/gg/ppc-warpos/include
K=$D/keep
mkdir -p $K
U=https://downloads.xiph.org/releases/ogg

echo "##### 1. verify 1.3.6 against all three published indexes #####"
for idx in SHA256SUMS SHA1SUMS MD5SUMS; do
  curl -sSL --max-time 60 -o $K/$idx "$U/$idx" 2>/dev/null
  pub=$(grep "libogg-1\.3\.6\.tar\.gz" $K/$idx 2>/dev/null | awk '{print $1}')
  case "$idx" in
    SHA256SUMS) got=$(sha256sum $D/libogg-1.3.6.tar.gz | awk '{print $1}') ;;
    SHA1SUMS)   got=$(sha1sum   $D/libogg-1.3.6.tar.gz | awk '{print $1}') ;;
    MD5SUMS)    got=$(md5sum    $D/libogg-1.3.6.tar.gz | awk '{print $1}') ;;
  esac
  if [ -z "$pub" ]; then
    printf "  %-10s not listed for 1.3.6\n" "$idx"
  elif [ "$pub" = "$got" ]; then
    printf "  %-10s MATCH  %s\n" "$idx" "$got"
  else
    printf "  %-10s MISMATCH\n    published %s\n    computed  %s\n" "$idx" "$pub" "$got"
  fi
done

echo
echo "##### 2. config_types.h - reuse the installed one, it is already right #####"
mkdir -p $O/include/ogg
cp $INC/ogg/config_types.h $O/include/ogg/config_types.h
printf "  copied %s bytes\n" "$(stat -c%s $O/include/ogg/config_types.h)"
echo "  --- prove the types are the widths it claims ---"
printf '#include <ogg/config_types.h>\nchar a[sizeof(ogg_int16_t)==2?1:-1];\nchar b[sizeof(ogg_uint16_t)==2?1:-1];\nchar c[sizeof(ogg_int32_t)==4?1:-1];\nchar d[sizeof(ogg_uint32_t)==4?1:-1];\nchar e[sizeof(ogg_int64_t)==8?1:-1];\nchar f[sizeof(ogg_uint64_t)==8?1:-1];\n' > /tmp/ot.c
ppc-morphos-gcc --specs=warpup -I$O/include -c /tmp/ot.c -o /tmp/ot.o 2>/tmp/ot.log
if [ -f /tmp/ot.o ]; then
  echo "  16/16/32/32/64/64 bit widths: ALL HOLD"
else
  echo "  ASSERTION FAILED:"; grep -m3 error /tmp/ot.log | sed 's/^/    /'; exit 1
fi

echo
echo "##### 3. any '# undef' traps in what the build generates? #####"
ls -1 $O/include/ogg/*.in $O/*.in 2>/dev/null | sed 's/^/  /'
grep -rnE '^#[ \t]+undef' $O/include $O/src 2>/dev/null | sed 's/^/  /'
printf "  (lines above would be missed by a plain ^#undef pattern)\n"

echo
echo "##### 4. build #####"
cd $O || exit 1
rm -f *.o libogg.a
: > $K/build.log
for c in src/bitwise.c src/framing.c; do
  ppc-morphos-gcc --specs=warpup -O2 -Iinclude -c "$c" -o "$(basename ${c%.c}).o" >> $K/build.log 2>&1
done
printf "  objects %s  errors %s  warnings %s\n" "$(ls -1 *.o 2>/dev/null | wc -l)" \
  "$(grep -c 'error:' $K/build.log)" "$(grep -c 'warning:' $K/build.log)"
grep -E "error:|warning:" $K/build.log | head -10 | sed 's/^/    /'
ppc-morphos-ar rcs libogg.a *.o 2>/dev/null
ppc-morphos-ranlib libogg.a 2>/dev/null
printf "  new: %s bytes (%s members)   installed 1.3.4: %s bytes (%s members)\n" \
  "$(stat -c%s libogg.a)" "$(ppc-morphos-ar t libogg.a | wc -l)" \
  "$(stat -c%s $A)" "$(ppc-morphos-ar t $A | wc -l)"
printf "  new      HA=%s LO=%s\n" \
  "$(ppc-morphos-readelf -r libogg.a 2>/dev/null | grep -c R_PPC_ADDR16_HA)" \
  "$(ppc-morphos-readelf -r libogg.a 2>/dev/null | grep -c R_PPC_ADDR16_LO)"
printf "  installed HA=%s LO=%s\n" \
  "$(ppc-morphos-readelf -r $A 2>/dev/null | grep -c R_PPC_ADDR16_HA)" \
  "$(ppc-morphos-readelf -r $A 2>/dev/null | grep -c R_PPC_ADDR16_LO)"

echo
echo "##### 5. symbols, counting data as well as text this time #####"
ppc-morphos-nm libogg.a 2>/dev/null | awk 'NF==3 && $2!="U"{print $2" "$3}' | sort -u > $K/new.sym
ppc-morphos-nm $A       2>/dev/null | awk 'NF==3 && $2!="U"{print $2" "$3}' | sort -u > $K/old.sym
printf "  1.3.6: %s   1.3.4: %s\n" "$(wc -l < $K/new.sym)" "$(wc -l < $K/old.sym)"
echo "  --- in 1.3.4 but not 1.3.6 ---"
comm -23 $K/old.sym $K/new.sym | sed 's/^/    /'
printf "    count %s\n" "$(comm -23 $K/old.sym $K/new.sym | wc -l)"
echo "  --- new in 1.3.6 ---"
comm -13 $K/old.sym $K/new.sym | sed 's/^/    /'
printf "    count %s\n" "$(comm -13 $K/old.sym $K/new.sym | wc -l)"

echo
echo "##### 6. do libFLAC and libvorbisfile still resolve? #####"
ppc-morphos-nm libogg.a 2>/dev/null | awk 'NF==3 && $2!="U"{print $3}' | sort -u > $K/new.names
for lib in libFLAC libvorbisfile libvorbis libSDL_mixer; do
  p=/gg/ppc-warpos/newlib/lib/$lib.a
  [ -f "$p" ] || continue
  miss=0; n=0
  for s in $(ppc-morphos-nm "$p" 2>/dev/null | awk '$1=="U" && $2 ~ /^ogg_/{print $2}' | sort -u); do
    n=$((n+1)); grep -qx "$s" $K/new.names || { printf "    %s MISSING %s\n" "$lib" "$s"; miss=$((miss+1)); }
  done
  [ "$n" != "0" ] && printf "  %-16s needs %s, absent %s\n" "$lib" "$n" "$miss"
done

echo
echo "##### 7. the duplicate headers at the include root #####"
for f in ogg.h os_types.h; do
  printf "  %-14s top level: %s bytes   in ogg/: %s bytes   identical: %s\n" "$f" \
    "$(stat -c%s $INC/$f 2>/dev/null)" "$(stat -c%s $INC/ogg/$f 2>/dev/null)" \
    "$(cmp -s $INC/$f $INC/ogg/$f && echo yes || echo no)"
done
