#!/bin/sh
export PATH=/gg/bin:$PATH
NL=/gg/ppc-warpos/newlib/lib
L=/gg/ppc-warpos/lib
W=/mnt/d/tmp/weakchk
mkdir -p $W

echo "##### the -mrelocatable flag in the ELF headers #####"
cd $W && rm -rf hdr && mkdir hdr && cd hdr
ppc-morphos-ar x $NL/libcwos.a lib_a-exit.o 2>/dev/null
for f in lib_a-exit.o $L/end.o $L/startupwos.o /mnt/d/tmp/hellotest/startupwos.o; do
  [ -f "$f" ] || continue
  printf "  %-46s %s\n" "$(basename $f) ($(dirname $f))" \
    "$(ppc-morphos-readelf -h "$f" 2>/dev/null | grep -i '^ *Flags' | sed 's/.*Flags: *//')"
done
echo
echo "  (relocatable_lib / relocatable in Flags = built with -mrelocatable)"
