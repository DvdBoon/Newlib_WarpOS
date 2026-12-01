#!/bin/sh
export PATH=/gg/bin:$PATH
S=/mnt/d/tmp/WarpOS_Ports/pthreads
cd $S || exit 1

echo "##### 1. generate the assembly and look at the head #####"
ppc-morphos-gcc --specs=warpup -Wall -I. -D_POSIX_THREADS -O2 -S -o /tmp/p.s pthread.c 2>/tmp/p.err
echo "  -S exit: $?"
head -6 /tmp/p.err | sed 's/^/    /'
echo "  --- first 14 lines of the .s ---"
sed -n '1,14p' /tmp/p.s | cat -n | sed 's/^/    /'

echo
echo "##### 2. which source construct produced them? #####"
grep -n "_Init_Func\|_Exit_Func\|\.section \.init\|\.section \.fini" pthread.c | sed 's/^/  /'

echo
echo "##### 3. the same constructs in the .s #####"
grep -n "\.init\|\.fini\|_Init_Func\|_Exit_Func" /tmp/p.s | head -12 | sed 's/^/  /'

echo
echo "##### 4. does it assemble without -mrelocatable? #####"
ppc-morphos-gcc --specs=warpup -mno-relocatable -Wall -I. -D_POSIX_THREADS -O2 -c -o /tmp/p_no.o pthread.c 2>/tmp/p_no.err
echo "  -mno-relocatable exit: $?"
head -4 /tmp/p_no.err | sed 's/^/    /'
printf "  object: %s bytes  HA=%s LO=%s\n" "$(stat -c%s /tmp/p_no.o 2>/dev/null)" \
  "$(ppc-morphos-readelf -r /tmp/p_no.o 2>/dev/null | grep -c R_PPC_ADDR16_HA)" \
  "$(ppc-morphos-readelf -r /tmp/p_no.o 2>/dev/null | grep -c R_PPC_ADDR16_LO)"

echo
echo "##### 5. how did the SHIPPED libpthread.a handle it? #####"
printf "  shipped libpthread.a HA=%s LO=%s\n" \
  "$(ppc-morphos-readelf -r /gg/ppc-warpos/newlib/lib/libpthread.a 2>/dev/null | grep -c R_PPC_ADDR16_HA)" \
  "$(ppc-morphos-readelf -r /gg/ppc-warpos/newlib/lib/libpthread.a 2>/dev/null | grep -c R_PPC_ADDR16_LO)"
echo "  --- does it have .init/.fini sections? ---"
cd /tmp && rm -rf pm && mkdir pm && cd pm
ppc-morphos-ar x /gg/ppc-warpos/newlib/lib/libpthread.a pthread.o 2>/dev/null
ppc-morphos-objdump -h pthread.o 2>/dev/null | grep -E "\.init|\.fini|\.text" | sed 's/^/    /'
