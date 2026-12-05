#!/bin/sh
# linkprobe.sh reported aligned_alloc and execl as LINKING, at the SAME byte
# size as the malloc control (36568 b).  That is the tell: at -O2 gcc knows
# malloc/aligned_alloc/free as builtins and deleted the unused allocation, so
# the member was never pulled and the link proved nothing.  A call the compiler
# can delete is not a link test.
#
# Two instruments instead, and both must agree:
#   A. -O0, result escaping through a volatile global, so the call survives.
#   B. -u <symbol>, which forces the archive member in regardless of the
#      program, and so answers the real question: is that member USABLE?
export PATH=/gg/bin:$PATH
NL=/gg/ppc-warpos/newlib/lib
L=/gg/ppc-warpos/lib
V=/mnt/d/tmp/wosstart
LD=/home/dennis/bu-ppc-install/bin/ppc-warpos-ld
W=/mnt/d/tmp/linkprobe2
rm -rf $W; mkdir -p $W

link() {  # tag  extra-ld-args  object
  tag=$1; extra=$2; obj=$3
  $LD -s -o $W/$tag.exe $V/wosstart68k.o $L/startupwos.o $obj $extra \
     -L$NL -L$L -lgccwos -lglosswos -lcwos -lglosswos -lgccwos $L/end.o \
     > /dev/null 2> $W/$tag.ld
  n=$(grep -c 'undefined reference' $W/$tag.ld)
  if [ "$n" = 0 ] && [ -f $W/$tag.exe ]; then
    echo "LINKS $(stat -c%s $W/$tag.exe) b"
  else
    echo "FAILS: $(grep -o "undefined reference to \`[^']*'" $W/$tag.ld \
      | sed "s/undefined reference to .//;s/.$//" | sort -u | tr '\n' ' ')"
  fi
}

echo "##### A. -O0 with the result escaping, so the call cannot be deleted #####"
for pair in "aligned_alloc:void*p=aligned_alloc(16,64);sink=p;" \
            "arc4random:unsigned u=arc4random();sink=(void*)u;" \
            "rpmatch:int r=rpmatch(\"y\");sink=(void*)r;" \
            "execl:sink=(void*)execl(\"x\",\"x\",(char*)0);" \
            "sbrk:sink=sbrk(0);" \
            "malloc_ctl:sink=malloc(64);" \
            "memalign_ctl:sink=memalign(16,64);"; do
  tag=${pair%%:*}; code=${pair#*:}
  { echo '#include <stdlib.h>'
    echo '#include <unistd.h>'
    echo '#include <malloc.h>'
    echo 'volatile void *sink;'
    printf 'int main(void){ %s return 0; }\n' "$code"; } > $W/$tag.c
  ppc-morphos-gcc --specs=warpup -O0 -c $W/$tag.c -o $W/$tag.o 2> $W/$tag.cc
  if [ ! -f $W/$tag.o ]; then
    printf "  %-16s DID NOT COMPILE: %s\n" "$tag" "$(grep -m1 'error:' $W/$tag.cc | cut -c1-60)"
    continue
  fi
  printf "  %-16s %s\n" "$tag" "$(link $tag '' $W/$tag.o)"
done

echo
echo "##### B. -u forces the member in, whatever the program does #####"
echo '      int main(void){ return 0; }' > /dev/null
echo 'int main(void){ return 0; }' > $W/empty.c
ppc-morphos-gcc --specs=warpup -O2 -c $W/empty.c -o $W/empty.o 2>/dev/null
printf "  %-24s %s\n" "empty (control)" "$(link u_none '' $W/empty.o)"
for pair in "aligned_alloc:lib_a-aligned_alloc.o" \
            "arc4random:lib_a-arc4random.o" \
            "rpmatch:lib_a-rpmatch.o" \
            "_execve_r:lib_a-execr.o" \
            "_sbrk_r:lib_a-sbrkr.o" \
            "__get_page:lib_a-hash_page.o"; do
  sym=${pair%%:*}; mem=${pair##*:}
  printf "  -u %-21s %s\n" "$sym" "$(link "u_$sym" "-u $sym" $W/empty.o)"
done

echo
echo "##### C. who actually defines execl, since A may show it linking #####"
ppc-morphos-nm $NL/libcwos.a $NL/libglosswos.a 2>/dev/null \
  | awk '/^[^ ]*:$/{m=$0} ($2=="T") && ($3=="execl"||$3=="execv"||$3=="execvp"||$3=="fork"||$3=="sbrk"||$3=="posix_memalign"||$3=="getentropy") {print "    "m" "$2" "$3}'
