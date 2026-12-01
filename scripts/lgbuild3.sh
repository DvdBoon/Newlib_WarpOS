#!/bin/sh
export PATH=/gg/bin:$PATH
T=/mnt/d/tmp/gcc9src/sdk-source/gcc9/gcc-9.2.0
L=$T/libgcc
B=/mnt/d/tmp/libgcc-rel-build
ST=$B/gccstub
P=/gg/lib/gcc-lib/ppc-morphos/9.2.0/plugin/include

echo "##### 1. xm_defines / xm_include_list for morphos in gcc/config.gcc #####"
grep -n -A10 "^powerpc-\*-morphos\*)" $T/gcc/config.gcc | head -14
echo "  --- any xm_ settings at all for this target? ---"
grep -n "xm_defines\|xm_include_list\|xm_file" $T/gcc/config.gcc | grep -i morphos

echo
echo "##### 2. generate tconfig.h with gcc's own mkconfig.sh (rule: Makefile.in:1809-1812) #####"
mkdir -p $ST && cd $ST
TARGET_CPU_DEFAULT="" HEADERS="auto-host.h ansidecl.h" DEFINES="USED_FOR_TARGET" \
  sh $T/gcc/mkconfig.sh tconfig.h
echo "  exit=$?  ->"
cat $ST/tconfig.h | sed 's/^/    /'

echo
echo "##### 3. the headers libgcc will find in the stub #####"
for h in auto-host.h tm.h coretypes.h tsystem.h options.h insn-constants.h ansidecl.h; do
  if [ -f $P/$h ]; then cp -f $P/$h $ST/ 2>/dev/null; fi
  printf "  %-18s %s\n" "$h" "$([ -f $ST/$h ] && echo present || echo MISSING)"
done
cp -f $T/include/ansidecl.h $ST/ 2>/dev/null
printf "  ansidecl.h (from gcc/include) %s\n" "$([ -f $ST/ansidecl.h ] && echo present || echo MISSING)"

echo
echo "##### 4. make, morphos config, stub objdir, newlib + OS includes #####"
cd $B || exit 1
make -k -j"$(nproc)" gcc_objdir=$ST \
  CFLAGS="--specs=warpup -O2 -mrelocatable -I$ST -I$P -I/gg/os-include -I$L" \
  > $B/make3.log 2>&1
echo "  make exit: $?   Error lines: $(grep -c 'Error [0-9]' $B/make3.log)"
grep -E "fatal error" $B/make3.log | sed 's/.*fatal error/  fatal error/' | sort -u | head -8

echo
echo "##### 5. result #####"
ls -l $B/libgcc.a 2>/dev/null | sed 's/^/  /'
if [ -f $B/libgcc.a ]; then
  printf "  members=%s  HA=%s  LO=%s   (prebuilt: 152, HA=178, LO=264)\n" \
    "$(ppc-morphos-ar t $B/libgcc.a | wc -l)" \
    "$(ppc-morphos-readelf -r $B/libgcc.a 2>/dev/null | grep -c R_PPC_ADDR16_HA)" \
    "$(ppc-morphos-readelf -r $B/libgcc.a 2>/dev/null | grep -c R_PPC_ADDR16_LO)"
fi
printf "  objects built: %s\n" "$(ls $B/*.o 2>/dev/null | wc -l)"
