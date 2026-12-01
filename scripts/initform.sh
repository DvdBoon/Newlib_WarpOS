#!/bin/sh
export PATH=/gg/bin:$PATH
W=/mnt/d/tmp/initform
mkdir -p $W
cd $W || exit 1

try () {
  name="$1"; asm="$2"
  cat > t.c <<EOF
int _Init_Func(void) { return 0; }
__asm__ ($asm);
int main(void) { return 0; }
EOF
  ppc-morphos-gcc --specs=warpup -O2 -c t.c -o t.o 2>t.err
  rc=$?
  if [ $rc -eq 0 ]; then
    printf "  %-44s OK   sections: %s\n" "$name" \
      "$(ppc-morphos-objdump -h t.o 2>/dev/null | awk '$2=="'".init"'"{print $2 " " $3}')"
    ppc-morphos-objdump -r --section=.init t.o 2>/dev/null | grep -A3 "RELOCATION" | sed 's/^/        /'
  else
    printf "  %-44s FAIL %s\n" "$name" "$(grep -m1 'Error' t.err | sed 's/.*Error: //')"
  fi
}

echo "##### forms of emitting a {address,priority} entry in .init under -mrelocatable #####"
try "as shipped: .section .init" '".section .init \n .long _Init_Func, 500 \n .section .text\n"'
try '.section .init,"a",@progbits'  '".section .init,\"a\",@progbits \n .long _Init_Func, 500 \n .section .text\n"'
try '.section .init,"aw",@progbits' '".section .init,\"aw\",@progbits \n .long _Init_Func, 500 \n .section .text\n"'
try '.section .init,"ax",@progbits' '".section .init,\"ax\",@progbits \n .long _Init_Func, 500 \n .section .text\n"'
try 'plain .data for comparison'    '".section .data \n .long _Init_Func, 500 \n .section .text\n"'
try '.ctors instead'                '".section .ctors,\"a\",@progbits \n .long _Init_Func \n .section .text\n"'

echo
echo "##### does the startup walk .dtors at exit as well as .fini? #####"
grep -n "callfuncs\|__dtrslist\|__exitlist" /mnt/d/tmp/Newlib_WarpOS-git/startup/startupwos.c | sed 's/^/  /'
