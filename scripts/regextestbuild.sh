#!/bin/sh
# Build regextest against the INSTALLED archives -- deliberate, since the six
# objects are already in libcwos.a and regex.h is already fixed.  So there is
# no patched -L and no with/without pair to compare; instead the controls are:
# the probe must compile with regex.h FIRST and nothing before it, every call
# must survive -O2, and -y must name the newly installed members.
export PATH=/gg/bin:$PATH
G=/mnt/d/tmp/gcctest
NL=/gg/ppc-warpos/newlib/lib
L=/gg/ppc-warpos/lib
V=/mnt/d/tmp/wosstart
LD=/home/dennis/bu-ppc-install/bin/ppc-amigaos-ld
K=/mnt/d/tmp/regexprobe3
rm -rf $K; mkdir -p $K

echo "##### 1. compile: regex.h is the FIRST include, which tests the header fix #####"
head -1 $G/regextest.c > /dev/null
printf "  first #include in the probe: %s\n" \
  "$(grep -m1 '^#include' $G/regextest.c)"
ppc-morphos-gcc --specs=warpup -O2 -Wall -Wextra -c $G/regextest.c -o $K/regextest.o \
  > $K/p.log 2>&1
printf "  exit %s  %s b  errors %s  warnings %s  HA=%s LO=%s\n" "$?" \
  "$([ -f $K/regextest.o ] && stat -c%s $K/regextest.o || echo NONE)" \
  "$(grep -c 'error:' $K/p.log)" "$(grep -c 'warning:' $K/p.log)" \
  "$(ppc-morphos-readelf -r $K/regextest.o 2>/dev/null | grep -c R_PPC_ADDR16_HA)" \
  "$(ppc-morphos-readelf -r $K/regextest.o 2>/dev/null | grep -c R_PPC_ADDR16_LO)"
grep -E 'error:|warning:' $K/p.log | head -10 | sed 's/^/    /'
[ -f $K/regextest.o ] || exit 1

echo
echo "##### 2. every call must survive -O2 #####"
U=$(ppc-morphos-nm --undefined-only $K/regextest.o | awk '{print $NF}' | sort -u)
bad=0
for s in regcomp regexec regfree regerror rpmatch; do
  if printf '%s\n' "$U" | grep -qx "$s"; then v=present; else v=GONE; bad=1; fi
  printf "      %-10s %s\n" "$s" "$v"
done
[ $bad = 0 ] || { echo "  a call was optimised away - NOT delivering"; exit 1; }

echo
echo "##### 3. link from the installed archives #####"
$LD -s -o $K/regextest.exe $V/wosstart68k.o $L/startupwos.o $K/regextest.o \
   -L$NL -L$L -lgccwos -lglosswos -lcwos -lglosswos -lgccwos $L/end.o \
   -y regcomp -y regexec -y rpmatch -y __collate_range_cmp > $K/l.out 2> $K/l.err
printf "  ld exit %s   %s b   undefined %s\n" "$?" \
  "$(stat -c%s $K/regextest.exe 2>/dev/null || echo NONE)" \
  "$(grep -c 'undefined reference' $K/l.err)"
grep -m5 'undefined reference' $K/l.err | sed 's/^/    /'
echo "  --- suppliers: all four must be the newly installed members ---"
cat $K/l.out $K/l.err 2>/dev/null | grep 'definition of' | sed 's/^/      /'
[ -f $K/regextest.exe ] || exit 1

echo
echo "##### 4. the control: the SAME link against the pre-regex backup must FAIL #####"
mkdir -p $K/oldlib && cp $NL/libcwos.a.pre-regex $K/oldlib/libcwos.a
$LD -s -o $K/control.exe $V/wosstart68k.o $L/startupwos.o $K/regextest.o \
   -L$K/oldlib -L$NL -L$L -lgccwos -lglosswos -lcwos -lglosswos -lgccwos $L/end.o \
   > /dev/null 2> $K/c.err
if [ -f $K/control.exe ] && [ "$(grep -c 'undefined reference' $K/c.err)" = 0 ]; then
  echo "  CONTROL LINKED - the backup already had regex, something is wrong"
  exit 1
else
  printf "  FAILS as it must: %s\n" \
    "$(grep -o "undefined reference to \`[^']*'" $K/c.err \
       | sed "s/undefined reference to .//;s/.$//" | sort -u | tr '\n' ' ')"
fi

echo
echo "##### 5. deliver #####"
cp $K/regextest.exe /mnt/d/Downloads/regextest.exe
printf "  delivered %s b, copy matches: %s\n" \
  "$(stat -c%s /mnt/d/Downloads/regextest.exe)" \
  "$(cmp -s $K/regextest.exe /mnt/d/Downloads/regextest.exe && echo yes || echo NO)"
printf "  live libcwos.a %s b / %s members\n" \
  "$(stat -c%s $NL/libcwos.a)" "$(ppc-morphos-ar t $NL/libcwos.a | wc -l)"
file $K/regextest.exe
