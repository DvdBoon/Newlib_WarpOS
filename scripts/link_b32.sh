#!/bin/sh
M=/mnt/d/tmp/minimal
V=/mnt/d/tmp/wosstart
LD=/home/dennis/bu-ppc-install/bin/ppc-warpos-ld

echo "##### link the -mbaserel32 object #####"
rm -f $M/b32.exe
$LD -o $M/b32.exe $V/wosstart68k.o $M/min_b32.o \
   >$M/b32.stdout 2>$M/b32.trace
echo "ld exit: $?"
ls -la $M/b32.exe 2>&1 || echo "(no output file)"

echo
echo "##### the refusals, by type #####"
grep -o "no equivalent for ELF reloc [A-Za-z0-9_]* (type [0-9]*)" $M/b32.trace | sort | uniq -c

echo
echo "##### ld's own diagnostics #####"
grep -E "not supported|final link failed|dangerous|Base symbol|baserelative" $M/b32.trace | head -5

echo
echo "##### how far did it get? #####"
printf "get_rel_sec_cont : %s\n" "$(grep -c 'Entering get_rel_sec_cont' $M/b32.trace)"
printf "Entering APR     : %s\n" "$(grep -c 'Entering APR' $M/b32.trace)"
printf "Section has      : %s\n" "$(grep -c 'Section has' $M/b32.trace)"

echo
echo "##### for contrast: the -mrelocatable object still links #####"
rm -f $M/ctl.exe
$LD -o $M/ctl.exe $V/wosstart68k.o $M/min_rel.o >/dev/null 2>$M/ctl.trace
echo "ld exit: $?"
grep -n "Section has" $M/ctl.trace
