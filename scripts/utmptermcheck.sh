#!/bin/sh
# Read-only.  Bugs 1 and 2 have an unambiguous right answer; 3 and 4 do not
# until these questions are settled:
#   3. what should sys/utmp.h CONTAIN?  Five plain utmp.h exist -- are they the
#      same file, and does any of them hold what the usergroup headers want?
#   4. is the off-path /gg/include/sys/termios.h the real thing, and what does
#      newlib/include/termios.h actually need from it?
export PATH=/gg/bin:$PATH

echo "##### 3a. the five utmp.h copies - same file or not? #####"
for f in /gg/ppc-warpos/include/utmp.h /gg/ppc-warpos/newlib/include/utmp.h \
         /gg/ppc-warpos/netinclude/utmp.h /gg/include/utmp.h /gg/includestd/utmp.h; do
  printf "  %-42s %6s b  md5 %s\n" "$f" "$(stat -c%s $f 2>/dev/null || echo ?)" \
    "$(md5sum $f 2>/dev/null | cut -c1-12)"
done

echo
echo "##### 3b. which of them defines struct utmp, and what each includes #####"
for f in /gg/ppc-warpos/include/utmp.h /gg/ppc-warpos/newlib/include/utmp.h \
         /gg/ppc-warpos/netinclude/utmp.h /gg/include/utmp.h /gg/includestd/utmp.h; do
  printf "  %-42s struct utmp: %s   includes: %s\n" "$(basename $(dirname $f))/$(basename $f)" \
    "$(grep -c 'struct[[:space:]]*utmp' $f 2>/dev/null)" \
    "$(grep -E '^#[[:space:]]*include' $f 2>/dev/null | tr -s ' \t' ' ' | tr '\n' ' ')"
done

echo
echo "##### 3c. newlib/include/utmp.h in full - it is the one on the path #####"
cat -n /gg/ppc-warpos/newlib/include/utmp.h 2>/dev/null | sed 's/^/  /'

echo
echo "##### 3d. and netinclude/utmp.h, which the usergroup family sits beside #####"
cat -n /gg/ppc-warpos/netinclude/utmp.h 2>/dev/null | head -40 | sed 's/^/  /'

echo
echo "##### 4a. the termios copies #####"
for f in /gg/ppc-warpos/newlib/include/termios.h /gg/ppc-warpos/newlib/include/machine/termios.h \
         /gg/include/termios.h /gg/include/sys/termios.h /gg/includestd/sys/termios.h; do
  printf "  %-48s %6s b  md5 %s\n" "$f" "$(stat -c%s $f 2>/dev/null || echo ?)" \
    "$(md5sum $f 2>/dev/null | cut -c1-12)"
done

echo
echo "##### 4b. what newlib/include/termios.h includes, and machine/termios.h #####"
printf "  termios.h includes: %s\n" \
  "$(grep -E '^#[[:space:]]*include' /gg/ppc-warpos/newlib/include/termios.h 2>/dev/null | tr -s ' \t' ' ' | tr '\n' ' ')"
printf "  machine/termios.h: %s b, includes: %s\n" \
  "$(stat -c%s /gg/ppc-warpos/newlib/include/machine/termios.h 2>/dev/null)" \
  "$(grep -cE '^#[[:space:]]*include' /gg/ppc-warpos/newlib/include/machine/termios.h 2>/dev/null)"
printf "  /gg/include/sys/termios.h vs machine/termios.h: %s\n" \
  "$(cmp -s /gg/include/sys/termios.h /gg/ppc-warpos/newlib/include/machine/termios.h && echo IDENTICAL || echo differs)"
printf "  upstream newlib has a sys/termios.h: %s\n" \
  "$(ls /mnt/d/tmp/newlib-warpos-src/newlib-3.2.0/newlib/libc/include/sys/termios.h >/dev/null 2>&1 && echo yes || echo no)"

echo
echo "##### 4c. does /gg/include/sys/termios.h satisfy termios.h?  tested #####"
mkdir -p /tmp/tt/sys && cp /gg/include/sys/termios.h /tmp/tt/sys/ 2>/dev/null
printf '#include <termios.h>\nint main(void){ return 0; }\n' > /tmp/tt/t.c
ppc-morphos-gcc --specs=warpup -O2 -I/tmp/tt -c /tmp/tt/t.c -o /tmp/tt/t.o > /tmp/tt/t.log 2>&1
printf "  with that copy on the path: errors %s  %s\n" \
  "$(grep -c 'error:' /tmp/tt/t.log)" \
  "$(grep -m1 'error:' /tmp/tt/t.log | sed 's|.*error: ||' | cut -c1-50)"

echo
echo "##### 5. who OWNS the two files from bugs 1 and 2 #####"
for f in /gg/ppc-warpos/include/clib/Warp3D_protos.h /gg/ppc-warpos/include/rtgmaster/rtgAMI.h; do
  printf "  %-50s %s b\n" "$f" "$(stat -c%s $f 2>/dev/null || echo ?)"
  head -12 $f 2>/dev/null | grep -iE 'copyright|author|written|\$Id' | sed 's/^/        /'
done
