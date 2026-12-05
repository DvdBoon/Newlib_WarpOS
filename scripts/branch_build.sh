#!/bin/sh
export PATH=/gg/bin:$PATH
M=/mnt/d/tmp/minimal
V=/mnt/d/tmp/wosstart
O=/mnt/d/tmp/newlib-test
LD=/home/dennis/bu-ppc-install/bin/ppc-warpos-ld

echo "=== rebuild ==="
cd /home/dennis/bu-ppc-build/bfd && make >/tmp/br1.log 2>&1; echo "bfd: $?"
grep -E "error:" /tmp/br1.log | head
cd /home/dennis/bu-ppc-build/ld && make >/tmp/br2.log 2>&1; echo "ld:  $?"
grep -E "error:" /tmp/br2.log | head

echo
echo "=== compile the two-file test, -mrelocatable ==="
ppc-morphos-gcc --specs=warpup -O2 -nostdlib -mrelocatable -c $M/two_a.c -o $M/two_a.o 2>&1; echo "a: $?"
ppc-morphos-gcc --specs=warpup -O2 -nostdlib -mrelocatable -c $M/two_b.c -o $M/two_b.o 2>&1; echo "b: $?"
echo "--- relocation types present ---"
for f in $M/two_a.o $M/two_b.o; do
  printf "%-12s %s\n" "$(basename $f)" "$(ppc-morphos-readelf -r $f 2>/dev/null | awk '/^0/{print $3}' | sort | uniq -c | tr '\n' ' ')"
done

echo
echo "########## A. link the two-file test ##########"
rm -f $M/two.exe
$LD -o $M/two.exe $V/wosstart68k.o $M/two_a.o $M/two_b.o \
   >$M/two.stdout 2>$M/two.trace
echo "ld exit: $?"
ls -la $M/two.exe 2>&1 || echo "(no output)"
file -b $M/two.exe 2>&1
echo "--- per-hunk relocation counts ---"
grep -n "Section has" $M/two.trace
echo "--- howto names seen ---"
grep -o "^[A-Za-z0-9_.]*: size=[0-9]*" $M/two.trace | sort | uniq -c | sort -rn
echo "--- refusals / errors ---"
grep -cE "no equivalent for ELF reloc|out of range|Base symbol|notsupported|Aborted" $M/two.trace
grep -E "no equivalent for ELF reloc|out of range|Base symbol|final link failed" $M/two.trace | head -4

echo
echo "########## B. the real newlib objects, symbols ignored ##########"
rm -f $O/nl.exe
$LD --unresolved-symbols=ignore-all -o $O/nl.exe \
   $V/wosstart68k.o $O/mallocglue.o $O/libc_exit.o $O/libc_strlen.o \
   >$O/nl.stdout 2>$O/nl.trace
echo "ld exit: $?"
ls -la $O/nl.exe 2>&1 || echo "(no output)"
grep -n "Section has" $O/nl.trace
echo "--- refusals ---"
grep -o "no equivalent for ELF reloc [A-Za-z0-9_]* (type [0-9]*)" $O/nl.trace | sort | uniq -c
