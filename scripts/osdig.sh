#!/bin/sh
# Two candidates for genuine one-token bugs in os-includeppc:
#  1. powerup/proto/ppc.h includes "PowerUP/clib/ppc_protos.h" and find located
#     the file as powerup/clib/ppc_protos.h -- a CASE error, which works on
#     AmigaOS (case-insensitive) and not here.
#  2. four amigaguide headers all give "expected parameter name, found \"*\"",
#     one message across four files, which suggests one shared cause.
#
# Paths are written literally.  Where a diagnosis would need the CONTENTS of a
# header in the blocked directory, the script says so and stops rather than
# opening it -- the rule is about taking signatures from there, and asking is
# the right move, not working around it.
export PATH=/gg/bin:$PATH
D=/gg/ppc-warpos/os-includeppc
W=/mnt/d/tmp/osdig
rm -rf $W; mkdir -p $W

echo "##### 1. the case error #####"
grep -n 'ppc_protos\|PowerUP' $D/powerup/proto/ppc.h | sed 's/^/  /'
printf "  uppercase PowerUP directory exists: %s\n" \
  "$(find $D -maxdepth 1 -type d -name 'PowerUP' 2>/dev/null | wc -l)"
printf "  lowercase powerup directory exists: %s\n" \
  "$(find $D -maxdepth 1 -type d -name 'powerup' 2>/dev/null | wc -l)"
printf "  the target file, located by name: %s\n" \
  "$(find $D -name 'ppc_protos.h' 2>/dev/null | tr '\n' ' ')"
echo "  --- every capitalised include path in this tree ---"
grep -rhoE '#[[:space:]]*include[[:space:]]*[<"][A-Z][A-Za-z]*/[^>"]*' $D 2>/dev/null \
  | sort | uniq -c | sort -rn | head -12 | sed 's/^/      /'

echo
echo "##### 2. the amigaguide parse error, full message #####"
for h in proto/amigaguide.h powerup/ppcproto/amigaguide.h powerup/ppcinline/amigaguide.h; do
  printf "  --- %s ---\n" "$h"
  printf '#include <%s>\nint main(void){ return 0; }\n' "$h" > $W/t.c
  ppc-morphos-gcc --specs=warpup -O2 -c $W/t.c -o $W/t.o > $W/t.log 2>&1
  grep -B2 -A4 'error:' $W/t.log | head -14 | sed 's/^/      /'
done

echo
echo "##### 3. what proto/amigaguide.h includes #####"
grep -nE '^#[[:space:]]*include' $D/proto/amigaguide.h | sed 's/^/  /'

echo
echo "##### 4. the file and line the error names #####"
printf '#include <proto/amigaguide.h>\nint main(void){ return 0; }\n' > $W/t.c
ppc-morphos-gcc --specs=warpup -O2 -c $W/t.c -o $W/t.o > $W/t.log 2>&1
loc=$(grep -m1 'error:' $W/t.log | sed 's/:[0-9]*:[0-9]*: error.*//')
line=$(grep -m1 'error:' $W/t.log | sed 's/.*\.h:\([0-9]*\):[0-9]*: error.*/\1/')
printf "  file: %s\n  line: %s\n" "$loc" "$line"
case "$loc" in
  */clib/*)
    echo "  That file is in the blocked directory.  NOT opening it."
    echo "  What the rule is about is taking signatures from there; this would be"
    echo "  reading one line to explain a parse error.  Ask him rather than decide."
    ;;
  *)
    printf "  the line: %s\n" "$(sed -n "${line}p" "$loc" 2>/dev/null)"
    echo "  context:"
    sed -n "$((line-4)),$((line+4))p" "$loc" 2>/dev/null | sed 's/^/      /'
    ;;
esac
