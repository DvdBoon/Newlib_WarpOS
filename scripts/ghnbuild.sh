#!/bin/sh
# gethostname.c's errno split, plus the rewritten block 2.
export PATH=/gg/bin:$PATH
S=/mnt/d/tmp/newlib-warpos-src/newlib-3.2.0
NB=/mnt/d/tmp/newlib-rl-build
B=/mnt/d/tmp/libgloss-ll-build
R=/mnt/d/tmp/Newlib_WarpOS-git/libgloss
V=/mnt/d/tmp/wosstart
L=/gg/ppc-warpos/lib
NL=/gg/ppc-warpos/newlib/lib
NET=/gg/ppc-warpos/netinclude
LD=/home/dennis/bu-ppc-install/bin/ppc-warpos-ld
K=/mnt/d/tmp/ghnfix
P=$K/patchlib
T=/mnt/d/tmp/gcctest
rm -rf $K; mkdir -p $K $P

cd $B || { echo "no build dir"; exit 1; }
INC="-I. -I$S/libgloss -I$NB/targ-include -I$S/newlib/libc/include"

echo "##### 1. compile gethostname.c #####"
ppc-morphos-gcc --specs=warpup -O2 -mrelocatable $INC -c $R/gethostname.c \
  -o $K/gethostname.o > $K/g.log 2>&1
rc=$?
ppc-morphos-gcc --specs=warpup -O2 -mrelocatable -Wall -Wextra $INC \
  -c $R/gethostname.c -o $K/g.warn.o > $K/g.warn.log 2>&1
printf "  exit %s  %s b  errors %s  warnings %s  HA=%s LO=%s\n" "$rc" \
  "$([ -f $K/gethostname.o ] && stat -c%s $K/gethostname.o || echo NONE)" \
  "$(grep -c 'error:' $K/g.log)" "$(grep -c 'warning:' $K/g.warn.log)" \
  "$(ppc-morphos-readelf -r $K/gethostname.o 2>/dev/null | grep -c R_PPC_ADDR16_HA)" \
  "$(ppc-morphos-readelf -r $K/gethostname.o 2>/dev/null | grep -c R_PPC_ADDR16_LO)"
grep -E 'error:|warning:' $K/g.warn.log | head -6 | sed 's/^/    /'
[ -f $K/gethostname.o ] || exit 1

echo
echo "##### 2. the errno constants swapped #####"
ppc-morphos-ar p $NL/libglosswos.a gethostname.o > $K/old.o 2>/dev/null
for w in old gethostname; do
  printf "  %-12s li 14 (EFAULT) %s   li 91 (ENAMETOOLONG) %s   li 115 (ENETDOWN) %s\n" \
    "$w.o" \
    "$(ppc-morphos-objdump -d $K/$w.o 2>/dev/null | grep -cE '\bli\s+r[0-9]+,14\b')" \
    "$(ppc-morphos-objdump -d $K/$w.o 2>/dev/null | grep -cE '\bli\s+r[0-9]+,91\b')" \
    "$(ppc-morphos-objdump -d $K/$w.o 2>/dev/null | grep -cE '\bli\s+r[0-9]+,115\b')"
done
echo "  imports, old vs new:"
ppc-morphos-nm --undefined-only $K/old.o 2>/dev/null | awk '{print $NF}' | sort > $K/u_o
ppc-morphos-nm --undefined-only $K/gethostname.o | awk '{print $NF}' | sort > $K/u_n
diff $K/u_o $K/u_n > $K/u.diff 2>&1 && echo "      identical" || sed 's/^/      /' $K/u.diff

echo
echo "##### 3. patched archive, NOT installed #####"
cp $NL/libglosswos.a $K/patched.a
( cd $K && ppc-morphos-ar r patched.a gethostname.o ) 2>&1 | sed 's|^|    |'
ppc-morphos-ranlib $K/patched.a
cp $K/patched.a $P/libglosswos.a
ppc-morphos-strip --strip-debug $P/libglosswos.a 2> $K/strip.err
ppc-morphos-ranlib $P/libglosswos.a
printf "  installed %s b / %s  ->  patched %s b / %s   HA=%s LO=%s debug %s globals %s\n" \
  "$(stat -c%s $NL/libglosswos.a)" "$(ppc-morphos-ar t $NL/libglosswos.a | wc -l)" \
  "$(stat -c%s $P/libglosswos.a)" "$(ppc-morphos-ar t $P/libglosswos.a | wc -l)" \
  "$(ppc-morphos-objdump -r $P/libglosswos.a 2>/dev/null | grep -c ADDR16_HA)" \
  "$(ppc-morphos-objdump -r $P/libglosswos.a 2>/dev/null | grep -c ADDR16_LO)" \
  "$(ppc-morphos-objdump -h $P/libglosswos.a 2>/dev/null | grep -cE '\.debug|\.stab')" \
  "$(ppc-morphos-nm $P/libglosswos.a 2>/dev/null | awk '$2=="T"||$2=="D"||$2=="B"{print $3}' | sort -u | wc -l)"

echo
echo "##### 4. rebuild the probe (netinclude FIRST) #####"
ppc-morphos-gcc --specs=warpup -O2 -mrelocatable -Wall -Wextra \
  -I$NET $INC -c $T/stacktest.c -o $K/stacktest.o > $K/c.log 2>&1
printf "  exit %s  %s b  errors %s  warnings %s\n" "$?" \
  "$([ -f $K/stacktest.o ] && stat -c%s $K/stacktest.o || echo NONE)" \
  "$(grep -c 'error:' $K/c.log)" "$(grep -c 'warning:' $K/c.log)"
grep -E 'error:|warning:' $K/c.log | head -10 | sed 's/^/    /'
[ -f $K/stacktest.o ] || exit 1
echo "  it must now also use setenv/unsetenv:"
ppc-morphos-nm --undefined-only $K/stacktest.o | awk '{print $NF}' \
  | grep -E "^(setenv|unsetenv|getenv|__Pgethostname)$" | sed 's/^/    /'

echo
echo "##### 5. link, patched -L FIRST #####"
$LD -s -o $K/stacktest.exe $V/wosstart68k.o $L/startupwos.o $K/stacktest.o \
   -L$P -L$NL -L$L -lgccwos -lglosswos -lcwos -lglosswos -lgccwos $L/end.o \
   -y __Pgethostname -y setenv > $K/l.out 2> $K/l.err
printf "  ld exit %s   %s b\n" "$?" \
  "$([ -f $K/stacktest.exe ] && stat -c%s $K/stacktest.exe || echo NONE)"
grep -E "definition of (__Pgethostname|setenv)" $K/l.err $K/l.out 2>/dev/null \
  | sed 's|.*/ppc-warpos-ld: ||' | sed 's/^/    /'
[ -f $K/stacktest.exe ] || { head -15 $K/l.err | sed 's/^/    /'; exit 1; }

echo
echo "##### 6. PROOF the patched archive is in it #####"
$LD -s -o $K/stacktest_inst.exe $V/wosstart68k.o $L/startupwos.o $K/stacktest.o \
   -L$NL -L$L -lgccwos -lglosswos -lcwos -lglosswos -lgccwos $L/end.o \
   > /dev/null 2>&1
if cmp -s $K/stacktest.exe $K/stacktest_inst.exe; then
  echo "    IDENTICAL -- the -L override did nothing. STOP."
  exit 1
else
  printf "    differ by %s bytes of %s\n" \
    "$(cmp -l $K/stacktest.exe $K/stacktest_inst.exe 2>/dev/null | wc -l)" \
    "$(stat -c%s $K/stacktest.exe)"
fi
printf "  elf2exe mentions: %s\n" \
  "$(grep -ci elf2exe $K/*.log $K/l.out $K/l.err 2>/dev/null | awk -F: '{s+=$2} END{print s+0}')"

cp $K/stacktest.exe /mnt/d/Downloads/stacktest.exe && \
  printf "\nDELIVERED  D:\\\\Downloads\\\\stacktest.exe  (%s b)\n" \
    "$(stat -c%s /mnt/d/Downloads/stacktest.exe)"
echo DONE
