#!/bin/sh
export PATH=/gg/bin:$PATH
H=/mnt/d/tmp/hellotest
L=/gg/ppc-warpos/lib

echo "##### 1. does the INSTALLED ld's script define __EH_FRAME_BEGIN__? #####"
ILD=$(ppc-morphos-gcc --specs=warpup -print-prog-name=ld)
printf "  installed ld: %s\n" "$ILD"
$ILD --verbose 2>/dev/null | grep -c "EH_FRAME_BEGIN" | sed 's/^/    EH_FRAME_BEGIN in its default script: /'
$ILD -m morphos --verbose 2>/dev/null | grep -n "eh_frame\|EH_FRAME" | head -6 | sed 's/^/    /'

echo
echo "##### 2. can the installed ld link the NEW startupwos.o at all? #####"
cat > /tmp/tiny.c <<'EOF'
int main (void) { return 0; }
EOF
ppc-morphos-gcc --specs=warpup -O2 -mrelocatable -c /tmp/tiny.c -o /tmp/tiny.o 2>/dev/null
echo "  --- with the OLD startup (what the spec points at today) ---"
ppc-morphos-gcc --specs=warpup -o /tmp/t_old.exe /tmp/tiny.o 2>&1 | head -4 | sed 's/^/    /'
echo "    exit: $?  size: $(stat -c%s /tmp/t_old.exe 2>/dev/null)"

echo "  --- with the NEW startup forced in ---"
ppc-morphos-gcc --specs=warpup -nostartfiles -o /tmp/t_new.exe $H/startupwos.o /tmp/tiny.o 2>&1 | head -6 | sed 's/^/    /'
echo "    exit: $?  size: $(stat -c%s /tmp/t_new.exe 2>/dev/null)"

echo
echo "##### 3. the two startups side by side #####"
for o in $L/startupwos.o $H/startupwos.o; do
  printf "  %-42s %s bytes  reg=%s  ehb=%s\n" "$o" "$(stat -c%s $o)" \
    "$(ppc-morphos-nm $o 2>/dev/null | grep -cw 'w __register_frame_info')" \
    "$(ppc-morphos-nm $o 2>/dev/null | grep -cw 'U __EH_FRAME_BEGIN__')"
done
echo "  (reg = weak ref to __register_frame_info, ehb = undefined ref to __EH_FRAME_BEGIN__)"
