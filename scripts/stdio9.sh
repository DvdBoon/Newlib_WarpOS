#!/bin/sh
# libcwos.a's members import __retarget_lock_*, so it was built with
# _RETARGETABLE_LOCKING ON. The targ-include I have used all session has it
# OFF. So which build tree matches the installed libraries?
echo "=== every newlib.h on the disk, and whether it defines the macro ==="
for h in $(ls -d /mnt/d/tmp/newlib-*build /mnt/d/tmp/newlib-test 2>/dev/null); do
  f="$h/targ-include/newlib.h"
  if [ -f "$f" ]; then
    printf "  %-44s %s\n" "$f" \
      "$(grep -E '_RETARGETABLE_LOCKING' $f | head -1 | sed 's/^[[:space:]]*//')"
  else
    printf "  %-44s (no targ-include/newlib.h)\n" "$h"
  fi
done
printf "  %-44s %s\n" "/gg/ppc-warpos/newlib/include/newlib.h" \
  "$(grep -E '_RETARGETABLE_LOCKING' /gg/ppc-warpos/newlib/include/newlib.h | head -1 | sed 's/^[[:space:]]*//')"

echo
echo "=== which newlib build tree actually produced a libc with the locks? ==="
export PATH=/gg/bin:$PATH
for d in $(ls -d /mnt/d/tmp/newlib-*build 2>/dev/null); do
  a=$(find $d -name 'libc.a' -o -name 'libcwos.a' 2>/dev/null | head -1)
  if [ -n "$a" ]; then
    n=$(ppc-morphos-nm --undefined-only "$a" 2>/dev/null \
        | grep -c "__retarget_lock_acquire_recursive")
    printf "  %-56s imports: %s\n" "$a" "$n"
  else
    printf "  %-56s (no libc archive)\n" "$d"
  fi
done
printf "  %-56s imports: %s\n" "/gg/ppc-warpos/newlib/lib/libcwos.a" \
  "$(ppc-morphos-nm --undefined-only /gg/ppc-warpos/newlib/lib/libcwos.a 2>/dev/null | grep -c '__retarget_lock_acquire_recursive')"

echo
echo "=== does lockwos.c compile with the INSTALLED include tree instead? ==="
S=/mnt/d/tmp/newlib-warpos-src/newlib-3.2.0
R=/mnt/d/tmp/Newlib_WarpOS-git/libgloss
cd /mnt/d/tmp/libgloss-ll-build || exit 1
rm -f /tmp/lw.o
ppc-morphos-gcc --specs=warpup -O2 -mrelocatable \
  -I. -I$S/libgloss -I/gg/ppc-warpos/newlib/include \
  -c $R/lockwos.c -o /tmp/lw.o > /tmp/lw.log 2>&1
printf "  exit %s, object %s, errors %s\n" "$?" \
  "$([ -f /tmp/lw.o ] && stat -c'%s b' /tmp/lw.o || echo NOT CREATED)" \
  "$(grep -c 'error:' /tmp/lw.log)"
grep 'error:' /tmp/lw.log | head -4 | sed 's/^/      /'
