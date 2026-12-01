#!/bin/sh
export PATH=/gg/bin:$PATH
O=/mnt/d/tmp/gthrfix

for v in before after; do
  ppc-morphos-gcc --specs=warpup -O2 -mrelocatable \
    -I$O/$v -I/gg/os-include -I/gg/ppc-warpos/newlib/include \
    -c $O/$v/gthr-morphos.c -o $O/$v/gthr-morphos.o > $O/$v.co.log 2>&1
  printf "##### %s: compile exit=%s  %s bytes #####\n" "$v" "$?" \
    "$(stat -c%s $O/$v/gthr-morphos.o 2>/dev/null)"
  printf "  HA=%s LO=%s   global text symbols=%s\n" \
    "$(ppc-morphos-readelf -r $O/$v/gthr-morphos.o 2>/dev/null | grep -c R_PPC_ADDR16_HA)" \
    "$(ppc-morphos-readelf -r $O/$v/gthr-morphos.o 2>/dev/null | grep -c R_PPC_ADDR16_LO)" \
    "$(ppc-morphos-nm $O/$v/gthr-morphos.o 2>/dev/null | grep -c ' T ')"
  for s in __gthread_mutex_timedlock __gthread_recursive_mutex_timedlock __gthread_cond_wait_recursive; do
    printf "    %-38s %s\n" "$s" \
      "$(ppc-morphos-nm $O/$v/gthr-morphos.o 2>/dev/null | grep -cE " T $s\$")"
  done
done

echo
echo "##### undefined symbols the new code needs #####"
diff <(ppc-morphos-nm $O/before/gthr-morphos.o 2>/dev/null | grep ' U ' | awk '{print $2}' | sort -u) \
     <(ppc-morphos-nm $O/after/gthr-morphos.o  2>/dev/null | grep ' U ' | awk '{print $2}' | sort -u) \
  | sed 's/^/  /'
echo "  (> lines = new externals introduced by the patch)"
