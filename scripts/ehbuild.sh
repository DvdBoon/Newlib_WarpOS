#!/bin/sh
export PATH=/gg/bin:$PATH
B=/home/dennis/bu-ppc
G=/mnt/d/tmp/Newlib_WarpOS-git
O=/mnt/d/tmp/hellotest
L=/gg/ppc-warpos/lib

echo "##### 0. are __register_frame_info and _Unwind_Find_FDE the same member? #####"
ppc-morphos-nm -A $L/libgccwos.a 2>/dev/null \
  | grep -E "T (__register_frame_info|_Unwind_Find_FDE)$" | sed 's/^/  /'

echo
echo "##### 1. apply both edits #####"
python3 -I /mnt/d/tmp/apply_eh.py || exit 1

echo
echo "##### 2. amiga.sc now reads #####"
grep -n -B2 -A4 "EH_FRAME_BEGIN" $B/ld/scripttempl/amiga.sc | sed 's/^/  /'

echo
echo "##### 3. startupwos.c now reads #####"
grep -n -B3 -A3 "__register_frame_info (__EH_FRAME_BEGIN__" $G/startup/startupwos.c | sed 's/^/  /'

echo
echo "##### 4. rebuild bfd + ld #####"
make -C /home/dennis/bu-ppc-build/bfd -j"$(nproc)" > /tmp/eb.log 2>&1
echo "  bfd exit: $?   errors: $(grep -c 'Error [0-9]' /tmp/eb.log)"
grep "error:" /tmp/eb.log | head -3 | sed 's/^/    /'
make -C /home/dennis/bu-ppc-build/ld -j"$(nproc)" > /tmp/el.log 2>&1
echo "  ld  exit: $?   errors: $(grep -c 'Error [0-9]' /tmp/el.log)"
grep "error:" /tmp/el.log | head -3 | sed 's/^/    /'

echo
echo "##### 5. rebuild startupwos.o #####"
ppc-morphos-gcc --specs=warpup -O2 -mrelocatable \
  -c $G/startup/startupwos.c -o $O/startupwos.o 2>$O/su_eh.err
echo "  compile exit: $?"
grep -vE "^$" $O/su_eh.err | head -6 | sed 's/^/    /'
printf "  startupwos.o: %s bytes   HA=%s LO=%s\n" \
  "$(stat -c%s $O/startupwos.o 2>/dev/null)" \
  "$(ppc-morphos-readelf -r $O/startupwos.o 2>/dev/null | grep -c R_PPC_ADDR16_HA)" \
  "$(ppc-morphos-readelf -r $O/startupwos.o 2>/dev/null | grep -c R_PPC_ADDR16_LO)"
echo "  --- does it now reference the registry? ---"
ppc-morphos-nm $O/startupwos.o 2>/dev/null | grep -i "register_frame\|EH_FRAME" | sed 's/^/    /'
