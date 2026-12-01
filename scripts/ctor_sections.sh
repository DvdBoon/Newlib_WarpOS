#!/bin/sh
export PATH=/gg/bin:$PATH

echo "##### all sections in the constructor test object #####"
ppc-morphos-readelf -S /tmp/ctortest.o 2>&1 | grep -E "^ *\[" | head -20

echo
echo "##### its symbols #####"
ppc-morphos-nm /tmp/ctortest.o 2>&1 | head -10

echo
echo "##### its relocations #####"
ppc-morphos-readelf -r /tmp/ctortest.o 2>&1 | head -12

echo
echo "##### does a .init-section C array work under -mrelocatable? #####"
cat > /tmp/initarr.c <<'EOF'
extern void myinit (void);
static void *entry[2] __attribute__((section(".init"), used)) =
  { (void *) myinit, (void *) 140 };
void myinit (void) { }
EOF
ppc-morphos-gcc --specs=warpup -O2 -mrelocatable -c /tmp/initarr.c -o /tmp/initarr.o 2>&1 | head -4
echo "exit: $?"
if [ -f /tmp/initarr.o ]; then
  echo "--- sections ---"
  ppc-morphos-readelf -S /tmp/initarr.o 2>&1 | grep -E "^ *\[" | awk '{print $3}' | tr '\n' ' '
  echo
  echo "--- relocations ---"
  ppc-morphos-readelf -r /tmp/initarr.o 2>&1 | grep -E "^0|Relocation section"
fi
