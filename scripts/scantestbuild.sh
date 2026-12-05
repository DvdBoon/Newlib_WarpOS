#!/bin/sh
export PATH=/gg/bin:$PATH
BU=/home/dennis/bu-ppc-install/bin
LD=/home/dennis/bu-ppc-install/bin/ppc-warpos-ld
S=/mnt/d/tmp/newlib-warpos-src/newlib-3.2.0
NB=/mnt/d/tmp/newlib-rl-build
B=/mnt/d/tmp/libgloss-ll-build
R=/mnt/d/tmp/Newlib_WarpOS-git
G=/gg/ppc-warpos
L=$G/newlib/lib
K=/mnt/d/tmp/scandirfix
P=$K/patchlib; mkdir -p $P
cd $B || exit 1
INC="-I. -I$R/newlib/include -I$S/libgloss -I$NB/targ-include -I$S/newlib/libc/include"

cp $K/patched.a $P/libglosswos.a
$BU/ppc-warpos-ranlib $P/libglosswos.a 2>/dev/null
printf "  patchlib libglosswos.a %s b / %s members\n" \
  "$(stat -c%s $P/libglosswos.a)" "$($BU/ppc-warpos-ar t $P/libglosswos.a | wc -l)"

ppc-morphos-gcc --specs=warpup -O2 -mrelocatable -Wall -Wextra $INC \
  -c /mnt/d/tmp/scantest.c -o $K/scantest.o > $K/t.log 2>&1
printf "  scantest.o %s  errors %s  warnings %s\n" \
  "$([ -f $K/scantest.o ] && stat -c'%s b' $K/scantest.o || echo FAILS)" \
  "$(grep -cE ' error:' $K/t.log)" "$(grep -c 'warning:' $K/t.log)"
grep -E ' error:|warning:' $K/t.log | head -8 | sed 's/^/      /'
[ -f $K/scantest.o ] || exit 1

# -L$P FIRST so the patched archive wins; prove it with -y
$LD -s -o $K/scantest.exe /mnt/d/tmp/wosstart/wosstart68k.o $G/lib/startupwos.o \
   $K/scantest.o -L$P -L$L -L$G/lib \
   -lgccwos -lm -lglosswos -lcwos -lglosswos -lgccwos $G/lib/end.o \
   -y scandir -y alphasort > $K/l.log 2>&1
printf "  scantest.exe %s  undef %s  reloc-err %s  hunk %s\n" \
  "$([ -f $K/scantest.exe ] && stat -c'%s b' $K/scantest.exe || echo FAILS)" \
  "$(grep -c 'undefined reference' $K/l.log)" \
  "$(grep -c 'no equivalent for ELF reloc' $K/l.log)" \
  "$([ -f $K/scantest.exe ] && od -An -tx1 -N4 $K/scantest.exe | tr -d ' ' || echo -)"
grep -o "undefined reference to \`[A-Za-z_0-9]*'" $K/l.log | sort -u | head -5 | sed 's/^/      /'
echo "  --- which archive supplied scandir/alphasort (ld -y) ---"
grep -E 'scandir|alphasort' $K/l.log | grep -i 'definition' | head -4 | sed 's/^/      /'

[ -f $K/scantest.exe ] && cp -f $K/scantest.exe /mnt/d/Downloads/ && \
  printf "  D:\\\\Downloads\\\\scantest.exe  %s b\n" "$(stat -c%s $K/scantest.exe)"
