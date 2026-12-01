#!/bin/sh
export PATH=/gg/bin:$PATH
G=/mnt/d/tmp/gcctest

echo "##### does needgcc.o ITSELF carry hi/lo pairs, despite -mrelocatable? #####"
printf "  HA in needgcc.o: %s\n" "$(ppc-morphos-readelf -r $G/needgcc.o | grep -c R_PPC_ADDR16_HA)"
printf "  LO in needgcc.o: %s\n" "$(ppc-morphos-readelf -r $G/needgcc.o | grep -c R_PPC_ADDR16_LO)"
echo "  --- every relocation type in needgcc.o ---"
ppc-morphos-readelf -r $G/needgcc.o | awk '/R_PPC/ {print $3}' | sort | uniq -c
echo "  --- the HA/LO entries and their targets ---"
ppc-morphos-readelf -r $G/needgcc.o | grep -E "ADDR16_HA|ADDR16_LO"

echo
echo "##### and hello.o / diag4.o, which linked fine, for comparison #####"
for o in /mnt/d/tmp/hellotest/hello.o /mnt/d/tmp/diagtest/diag4.o; do
  printf "  %-34s HA=%s LO=%s\n" "$o" \
    "$(ppc-morphos-readelf -r $o | grep -c R_PPC_ADDR16_HA)" \
    "$(ppc-morphos-readelf -r $o | grep -c R_PPC_ADDR16_LO)"
done

echo
echo "##### sections in needgcc.o #####"
ppc-morphos-objdump -h $G/needgcc.o | grep -E "rodata|sdata|text|data"
