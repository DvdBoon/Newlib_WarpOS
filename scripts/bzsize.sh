#!/bin/sh
export PATH=/gg/bin:$PATH
B=/mnt/d/tmp/wos-libs/bzip2/bzip2-1.0.8
OLD=/gg/ppc-warpos/newlib/lib/libbz2.a
K=/mnt/d/tmp/wos-libs/bzip2/keep
rm -rf $K && mkdir -p $K

echo "##### 1. members: same set, or does the installed one carry more? #####"
ppc-morphos-ar t $OLD      2>/dev/null | sort > $K/old.lst
ppc-morphos-ar t $B/libbz2.a 2>/dev/null | sort > $K/new.lst
printf "  installed: %s members   new: %s members\n" "$(wc -l < $K/old.lst)" "$(wc -l < $K/new.lst)"
echo "  --- only in the installed one ---"
comm -23 $K/old.lst $K/new.lst | sed 's/^/    /'
echo "  --- only in the new one ---"
comm -13 $K/old.lst $K/new.lst | sed 's/^/    /'

echo
echo "##### 2. member sizes side by side #####"
ppc-morphos-ar tv $OLD       2>/dev/null | awk '{printf "  old %-16s %8s\n",$NF,$3}' | sort -k2
echo
ppc-morphos-ar tv $B/libbz2.a 2>/dev/null | awk '{printf "  new %-16s %8s\n",$NF,$3}' | sort -k2

echo
echo "##### 3. what sections does each carry? #####"
printf "  installed: "
ppc-morphos-objdump -h $OLD 2>/dev/null | awk '$2 ~ /^\./{print $2}' | sort -u | tr '\n' ' '
echo
printf "  new:       "
ppc-morphos-objdump -h $B/libbz2.a 2>/dev/null | awk '$2 ~ /^\./{print $2}' | sort -u | tr '\n' ' '
echo

echo
echo "##### 4. total bytes per section name, installed vs new #####"
for a in "$OLD" "$B/libbz2.a"; do
  printf "  --- %s ---\n" "$a"
  ppc-morphos-objdump -h "$a" 2>/dev/null | awk '$2 ~ /^\./{ s[$2] += strtonum("0x" $3) } END { for (k in s) printf "    %-20s %8d\n", k, s[k] }' | sort -k2 -rn
done

echo
echo "##### 5. THE test: strip --strip-debug a COPY of the installed one #####"
cp $OLD $K/old_strip.a
ppc-morphos-strip --strip-debug $K/old_strip.a 2>$K/strip.err
ppc-morphos-ranlib $K/old_strip.a 2>>$K/strip.err
printf "  installed:              %8s bytes\n" "$(stat -c%s $OLD)"
printf "  installed, strip-debug: %8s bytes\n" "$(stat -c%s $K/old_strip.a)"
printf "  my new build:           %8s bytes\n" "$(stat -c%s $B/libbz2.a)"
[ -s $K/strip.err ] && head -3 $K/strip.err | sed 's/^/    /'

echo
echo "##### 6. and .text alone - is the actual code the same size? #####"
for a in "$OLD" "$B/libbz2.a"; do
  printf "  %-50s .text total %s bytes\n" "$a" \
    "$(ppc-morphos-objdump -h "$a" 2>/dev/null | awk '$2==".text"{ s += strtonum("0x" $3) } END { print s+0 }')"
done
