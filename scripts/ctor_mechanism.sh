#!/bin/sh
S=/mnt/d/tmp/newlib-warpos-src/newlib-3.2.0
export PATH=/gg/bin:$PATH

echo "##### what lists does startupwos.o define/reference? #####"
ppc-morphos-nm /gg/ppc-warpos/lib/startupwos.o 2>/dev/null | grep -iE "init|exit|ctrs|dtrs|ctor|dtor"

echo
echo "##### does any libgloss/warpos source walk those lists? #####"
grep -rn "__initlist\|__exitlist\|__ctrslist\|__dtrslist" $S/libgloss/warpos $S/newlib 2>/dev/null | sed "s|$S/||" | head -12

echo
echo "##### the .init / .fini list pattern, every occurrence #####"
grep -rn 'section .init\|section .fini' $S/newlib $S/libgloss 2>/dev/null | sed "s|$S/||"

echo
echo "##### does this gcc support attribute((constructor)) for the target? #####"
cat > /tmp/ctortest.c <<'EOF'
static void f (void) __attribute__((constructor));
static void f (void) { }
int main (void) { return 0; }
EOF
ppc-morphos-gcc --specs=warpup -O2 -mrelocatable -c /tmp/ctortest.c -o /tmp/ctortest.o 2>&1 | head -3
echo "exit: $?"
if [ -f /tmp/ctortest.o ]; then
  echo "--- sections it produced ---"
  ppc-morphos-readelf -S /tmp/ctortest.o 2>/dev/null | grep -oE "\.(ctors|dtors|init|fini|init_array)[a-z_.]*" | sort -u | tr '\n' ' '
  echo
fi
