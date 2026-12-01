#!/bin/sh
export PATH=/gg/bin:$PATH
G9=/mnt/d/tmp/gcc9src/sdk-source/gcc9/gcc-9.2.0
S=/gg/lib/gcc-lib/ppc-morphos/9.2.0/warpup
W=/mnt/d/tmp/specchk2
mkdir -p $W

echo "##### 1. does this gcc support a *self_spec: section? #####"
grep -rn "self_spec" $G9/gcc/gcc.c 2>/dev/null | head -8 | sed 's/^/  /'

echo
echo "##### 2. is mrelocatable a cc1 option, and is there an mno- form? #####"
grep -n -A4 "^mrelocatable" $G9/gcc/config/rs6000/rs6000.opt 2>/dev/null | sed 's/^/  /'
grep -n "relocatable" $G9/gcc/config/rs6000/rs6000.opt 2>/dev/null | sed 's/^/  /'

echo
echo "##### 3. does the warpup spec already have self_spec or mrelocatable anywhere? #####"
printf "  self_spec:     %s\n" "$(grep -c 'self_spec' $S)"
printf "  mrelocatable:  %s\n" "$(grep -c 'mrelocatable' $S)"
grep -n "mrelocatable" $S | sed 's/^/    /'

echo
echo "##### 4. TEST on a copy: inject it via *self_spec and compile WITHOUT the flag #####"
cp $S $W/warpup_self
cat >> $W/warpup_self <<'EOF'
*self_spec:
%{!mrelocatable:%{!mno-relocatable:-mrelocatable}}

EOF
cat > $W/t.c <<'EOF'
int gvar = 42;
int *gptr = &gvar;
extern int other (int);
int probe (int x) { return other (x) + gvar + *gptr; }
EOF
echo "  --- baseline: stock spec, no flag ---"
ppc-morphos-gcc --specs=$S -O2 -c $W/t.c -o $W/t_plain.o 2>/dev/null
printf "      HA=%s LO=%s  .got2=%s\n" \
  "$(ppc-morphos-readelf -r $W/t_plain.o 2>/dev/null | grep -c R_PPC_ADDR16_HA)" \
  "$(ppc-morphos-readelf -r $W/t_plain.o 2>/dev/null | grep -c R_PPC_ADDR16_LO)" \
  "$(ppc-morphos-objdump -h $W/t_plain.o 2>/dev/null | grep -c '\.got2')"
echo "  --- with the self_spec copy, still no flag on the command line ---"
ppc-morphos-gcc --specs=$W/warpup_self -O2 -c $W/t.c -o $W/t_self.o 2>$W/self.err
echo "      compile exit: $?"
head -3 $W/self.err | sed 's/^/      /'
printf "      HA=%s LO=%s  .got2=%s\n" \
  "$(ppc-morphos-readelf -r $W/t_self.o 2>/dev/null | grep -c R_PPC_ADDR16_HA)" \
  "$(ppc-morphos-readelf -r $W/t_self.o 2>/dev/null | grep -c R_PPC_ADDR16_LO)" \
  "$(ppc-morphos-objdump -h $W/t_self.o 2>/dev/null | grep -c '\.got2')"
echo "  --- and explicit -mrelocatable on the stock spec, for comparison ---"
ppc-morphos-gcc --specs=$S -O2 -mrelocatable -c $W/t.c -o $W/t_flag.o 2>/dev/null
printf "      HA=%s LO=%s  .got2=%s\n" \
  "$(ppc-morphos-readelf -r $W/t_flag.o 2>/dev/null | grep -c R_PPC_ADDR16_HA)" \
  "$(ppc-morphos-readelf -r $W/t_flag.o 2>/dev/null | grep -c R_PPC_ADDR16_LO)" \
  "$(ppc-morphos-objdump -h $W/t_flag.o 2>/dev/null | grep -c '\.got2')"
echo "  --- are the self_spec and explicit-flag objects identical? ---"
if cmp -s $W/t_self.o $W/t_flag.o; then echo "      identical"; else echo "      differ"; fi

echo
echo "##### 5. does -mno-relocatable still opt out through the self_spec? #####"
ppc-morphos-gcc --specs=$W/warpup_self -O2 -mno-relocatable -c $W/t.c -o $W/t_no.o 2>/dev/null
printf "      HA=%s LO=%s  .got2=%s\n" \
  "$(ppc-morphos-readelf -r $W/t_no.o 2>/dev/null | grep -c R_PPC_ADDR16_HA)" \
  "$(ppc-morphos-readelf -r $W/t_no.o 2>/dev/null | grep -c R_PPC_ADDR16_LO)" \
  "$(ppc-morphos-objdump -h $W/t_no.o 2>/dev/null | grep -c '\.got2')"
