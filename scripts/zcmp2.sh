#!/bin/sh
export PATH=/gg/bin:$PATH
Z=/mnt/d/tmp/wos-libs/zlib/zlib-1.4
K=/mnt/d/tmp/wos-libs/zlib/keep
rm -rf $K && mkdir -p $K/a $K/b

cd $Z || exit 1

echo "##### A: pristine zconf.h + the -D flags (what the 1023 run used) #####"
cp zconf.h.in zconf.h
rm -f *.o libz.a
make -f Makefile.in libz.a CC="ppc-morphos-gcc --specs=warpup" \
  AR="ppc-morphos-ar" ARFLAGS=rcs RANLIB="ppc-morphos-ranlib" \
  CFLAGS="-O2 -DHAVE_UNISTD_H=1 -DHAVE_STDARG_H=1" > $K/a.log 2>&1
printf "  exit %s  errors %s  %s bytes\n" "$?" "$(grep -c 'error:' $K/a.log)" "$(stat -c%s libz.a)"
cp libz.a $K/A.a
( cd $K/a && ppc-morphos-ar x $K/A.a )

echo
echo "##### B: sed'd zconf.h, no -D flags (what I want to install) #####"
sed "/^#if HAVE_UNISTD_H-0.* may be/s/ HAVE_UNISTD_H-0\(.*\) may be/ 1\1 was/" zconf.h.in > $K/zc1.h
sed "/^#if HAVE_STDARG_H-0.* may be/s/ HAVE_STDARG_H-0\(.*\) may be/ 1\1 was/" $K/zc1.h > zconf.h
printf "  line 446: %s\n" "$(sed -n '446p' zconf.h)"
printf "  line 450: %s\n" "$(sed -n '450p' zconf.h)"
rm -f *.o libz.a
make -f Makefile.in libz.a CC="ppc-morphos-gcc --specs=warpup" \
  AR="ppc-morphos-ar" ARFLAGS=rcs RANLIB="ppc-morphos-ranlib" \
  CFLAGS="-O2" > $K/b.log 2>&1
printf "  exit %s  errors %s  %s bytes\n" "$?" "$(grep -c 'error:' $K/b.log)" "$(stat -c%s libz.a)"
cp libz.a $K/B.a
( cd $K/b && ppc-morphos-ar x $K/B.a )

echo
echo "##### compare the two archives #####"
printf "  A %s bytes   B %s bytes\n" "$(stat -c%s $K/A.a)" "$(stat -c%s $K/B.a)"
printf "  differing bytes in the archive as a whole: %s\n" "$(cmp -l $K/A.a $K/B.a 2>/dev/null | wc -l)"
echo "  --- the first 12 differing offsets ---"
cmp -l $K/A.a $K/B.a 2>/dev/null | head -12 | sed 's/^/    /'

echo
echo "##### compare every member's CONTENT #####"
n=0; d=0
for f in $K/b/*.o; do
  b=$(basename $f); n=$((n+1))
  if ! cmp -s "$f" "$K/a/$b"; then
    printf "    %-14s DIFFERS  A=%s B=%s bytes\n" "$b" "$(stat -c%s $K/a/$b)" "$(stat -c%s $f)"
    d=$((d+1))
  fi
done
printf "  %s of %s members differ in content\n" "$d" "$n"
[ "$d" = "0" ] && echo "  => identical code; the archive difference is metadata only"

echo
echo "##### symbol tables #####"
ppc-morphos-nm $K/A.a 2>/dev/null | awk 'NF==3{print $2" "$3}' | sort > $K/sa
ppc-morphos-nm $K/B.a 2>/dev/null | awk 'NF==3{print $2" "$3}' | sort > $K/sb
printf "  A symbols %s   B symbols %s   differences %s\n" \
  "$(wc -l < $K/sa)" "$(wc -l < $K/sb)" "$(diff $K/sa $K/sb | grep -c '^[<>]')"
diff $K/sa $K/sb | head -8 | sed 's/^/    /'
