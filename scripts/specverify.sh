#!/bin/sh
export PATH=/gg/bin:$PATH
G=/mnt/d/tmp/gcctest
W=/mnt/d/tmp/specchk3
mkdir -p $W

echo "##### recompile real sources WITHOUT -mrelocatable, compare to the existing objects #####"
for t in "needgcc:needgcc.c:gcc:" \
         "tmoc:tmoc.c:gcc:" \
         "throwtest:throwtest.cpp:g++:-std=gnu++17" \
         "fsthrow:fsthrow.cpp:g++:-std=gnu++17" \
         "fbtest2:fbtest2.cpp:g++:-std=c++17"; do
  n=$(echo "$t" | cut -d: -f1); src=$(echo "$t" | cut -d: -f2)
  drv=$(echo "$t" | cut -d: -f3); extra=$(echo "$t" | cut -d: -f4)
  [ -f "$G/$src" ] || { printf "  %-10s source missing\n" "$n"; continue; }
  ppc-morphos-$drv --specs=warpup -O2 $extra -c $G/$src -o $W/$n.o 2>$W/$n.err
  rc=$?
  ha=$(ppc-morphos-readelf -r $W/$n.o 2>/dev/null | grep -c R_PPC_ADDR16_HA)
  lo=$(ppc-morphos-readelf -r $W/$n.o 2>/dev/null | grep -c R_PPC_ADDR16_LO)
  if [ -f "$G/$n.o" ]; then
    if cmp -s $W/$n.o $G/$n.o; then s="byte-identical to the flagged build"; else s="DIFFERS from the flagged build"; fi
  else
    s="no existing object to compare"
  fi
  printf "  %-10s exit=%s HA=%s LO=%s  %s\n" "$n" "$rc" "$ha" "$lo" "$s"
  grep -m2 "error:" $W/$n.err | sed 's/^/      /'
done

echo
echo "##### and the startup, which is the one object the spec itself supplies #####"
S=/mnt/d/tmp/Newlib_WarpOS-git/startup/startupwos.c
if [ -f "$S" ]; then
  ppc-morphos-gcc --specs=warpup -O2 -c $S -o $W/startupwos.o 2>$W/su.err
  printf "  exit=%s HA=%s LO=%s  %s bytes\n" "$?" \
    "$(ppc-morphos-readelf -r $W/startupwos.o 2>/dev/null | grep -c R_PPC_ADDR16_HA)" \
    "$(ppc-morphos-readelf -r $W/startupwos.o 2>/dev/null | grep -c R_PPC_ADDR16_LO)" \
    "$(stat -c%s $W/startupwos.o)"
  if cmp -s $W/startupwos.o /gg/ppc-warpos/lib/startupwos.o; then
    echo "  byte-identical to the installed startupwos.o"
  else
    echo "  differs from the installed startupwos.o"
  fi
fi
