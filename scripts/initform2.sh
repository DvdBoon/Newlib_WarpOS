#!/bin/sh
export PATH=/gg/bin:$PATH
W=/mnt/d/tmp/initform2
mkdir -p $W
cd $W || exit 1

echo "##### let the compiler emit the {address, priority} pair into .init #####"
cat > t.c <<'EOF'
int _Init_Func(void) { return 0; }
void _Exit_Func(void) { }

/* The shipped code emitted this with inline asm, which gas refuses under
   -mrelocatable.  Letting the compiler emit the pointer keeps the same
   8-byte {address, priority} layout the startup's stride-8 walk expects,
   and the compiler routes the relocation through .fixup for us.  */
struct initentry { void *fn; unsigned long pri; };

static const struct initentry init_entry
  __attribute__((section(".init"), used)) = { (void *)_Init_Func, 500 };

static const struct initentry exit_entry
  __attribute__((section(".fini"), used)) = { (void *)_Exit_Func, 500 };

int main(void) { return 0; }
EOF
ppc-morphos-gcc --specs=warpup -O2 -c t.c -o t.o 2>t.err
echo "  compile exit: $?"
head -4 t.err | sed 's/^/    /'
echo "  --- sections ---"
ppc-morphos-objdump -h t.o 2>/dev/null | grep -E "\.init|\.fini|\.fixup|\.got2" | sed 's/^/    /'
echo "  --- .init contents and relocations ---"
ppc-morphos-objdump -s -j .init t.o 2>/dev/null | sed -n '4,8p' | sed 's/^/    /'
ppc-morphos-objdump -r t.o 2>/dev/null | grep -A4 "\[.init\]" | sed 's/^/    /'
echo "  --- HA/LO ---"
printf "    HA=%s LO=%s\n" \
  "$(ppc-morphos-readelf -r t.o 2>/dev/null | grep -c R_PPC_ADDR16_HA)" \
  "$(ppc-morphos-readelf -r t.o 2>/dev/null | grep -c R_PPC_ADDR16_LO)"

echo
echo "##### for comparison: the shipped .init layout #####"
cd /tmp && rm -rf pm2 && mkdir pm2 && cd pm2
ppc-morphos-ar x /gg/ppc-warpos/newlib/lib/libpthread.a pthread.o 2>/dev/null
echo "  shipped pthread.o .init contents:"
ppc-morphos-objdump -s -j .init pthread.o 2>/dev/null | sed -n '4,8p' | sed 's/^/    /'
ppc-morphos-objdump -r pthread.o 2>/dev/null | grep -A4 "\[.init\]" | sed 's/^/    /'
