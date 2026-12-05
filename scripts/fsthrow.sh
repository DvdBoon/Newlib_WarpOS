#!/bin/sh
export PATH=/gg/bin:$PATH
G=/mnt/d/tmp/gcctest
V=/mnt/d/tmp/wosstart
L=/gg/ppc-warpos/lib
NL=/gg/ppc-warpos/newlib/lib
LD=/home/dennis/bu-ppc-install/bin/ppc-warpos-ld
SPEC="-L$NL -L$L"
CXXLIBS="-lstdc++ -lsupc++ -lgccwos -lm -lglosswos -lcwos -lglosswos -lgccwos"

echo "##### 1. host run, for the reference numbers #####"
g++ -O2 -std=gnu++17 -o /tmp/fsthrow_host $G/fsthrow.cpp 2>/dev/null \
  && (cd /tmp && ./fsthrow_host; echo "  host RC = $?") 2>&1 | sed 's/^/  /'

echo
echo "##### 2. compile for WarpOS (-std=gnu++17, not c++17) #####"
ppc-morphos-g++ --specs=warpup -O2 -mrelocatable -std=gnu++17 \
  -c $G/fsthrow.cpp -o $G/fsthrow.o > $G/fst2.log 2>&1
echo "  compile exit: $?   errors: $(grep -c 'error:' $G/fst2.log)"
grep "error:" $G/fst2.log | head -4 | sed 's/^/    /'
printf "  object: %s bytes\n" "$(stat -c%s $G/fsthrow.o 2>/dev/null)"

echo
echo "##### 3. does this object even contain a path destructor comdat? #####"
ppc-morphos-objdump -h $G/fsthrow.o 2>/dev/null | grep -oE "\.text\._ZNSt10filesystem[A-Za-z0-9_]*path[A-Za-z0-9_]*" | sort -u | head -6 | sed 's/^/    /'
printf "  SEC_GROUP sections in it: %s\n" \
  "$(ppc-morphos-readelf -S $G/fsthrow.o 2>/dev/null | grep -c GROUP)"

echo
echo "##### 4. link, and count the zeroed relocations #####"
rm -f $G/fsthrow.exe
$LD -s -o $G/fsthrow.exe $V/wosstart68k.o /mnt/d/tmp/hellotest/startupwos.o $G/fsthrow.o \
   $SPEC $CXXLIBS $L/end.o > $G/fst2.out 2> $G/fst2.trace
echo "  ld exit: $?   size: $(stat -c%s $G/fsthrow.exe 2>/dev/null)"
printf "  zeroed relocations: %s\n" "$(grep -c 'zeroing .* reloc against discarded' $G/fst2.trace)"
printf "  hard errors:        %s\n" \
  "$(grep -cE 'undefined reference|final link failed|out of range|no equivalent' $G/fst2.trace)"
echo "  --- which sections they were against ---"
grep -oE "zeroing [^ ]+ reloc against discarded [^ ]+" $G/fst2.trace | sort | uniq -c | head -6 | sed 's/^/    /'

echo
echo "##### 5. deliver #####"
if [ -s $G/fsthrow.exe ]; then
  cp $G/fsthrow.exe /mnt/d/Downloads/fsthrow_warpos.exe
  ls -l /mnt/d/Downloads/fsthrow_warpos.exe | awk '{printf "  %-40s %s bytes\n", $9, $5}'
fi
