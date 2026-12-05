#!/bin/sh
# The sweep said eight symbols are referenced by libcwos.a members and defined
# by nothing under /gg.  That is a symbol-table argument.  This MEASURES it:
# for each one, find what its member defines, then compile and LINK a program
# calling that, exactly as a user would.  A link that fails with "undefined
# reference" is a fact; a link that succeeds means the member is never pulled
# and my reading of it was wrong.
#
# No hardware needed: the failure, if it is real, happens here.
export PATH=/gg/bin:$PATH
NL=/gg/ppc-warpos/newlib/lib
L=/gg/ppc-warpos/lib
V=/mnt/d/tmp/wosstart
LD=/home/dennis/bu-ppc-install/bin/ppc-warpos-ld
W=/mnt/d/tmp/linkprobe
rm -rf $W; mkdir -p $W

echo "##### 1. what each implicated member DEFINES, so the right call is used #####"
for m in lib_a-aligned_alloc.o lib_a-arc4random.o lib_a-rpmatch.o \
         lib_a-execr.o lib_a-sbrkr.o lib_a-hash_page.o; do
  printf "  %-24s " "$m"
  ppc-morphos-nm $NL/libcwos.a 2>/dev/null \
    | awk -v m="$m:" 'BEGIN{on=0} $0==m{on=1;next} /^[^ ]*:$/{on=0} on && ($2=="T"||$2=="D"||$2=="B"){printf "%s ", $3}'
  echo
done

echo
echo "##### 2. link a real caller for each #####"
# name : C fragment that calls it
probe() {
  tag=$1; code=$2; expect=$3
  printf 'int main(void){ %s return 0; }\n' "$code" > $W/$tag.c
  ppc-morphos-gcc --specs=warpup -O2 -c $W/$tag.c -o $W/$tag.o 2> $W/$tag.cc
  if [ ! -f $W/$tag.o ]; then
    printf "  %-16s DID NOT COMPILE: %s\n" "$tag" "$(grep -m1 'error:' $W/$tag.cc | cut -c1-70)"
    return
  fi
  $LD -s -o $W/$tag.exe $V/wosstart68k.o $L/startupwos.o $W/$tag.o \
     -L$NL -L$L -lgccwos -lglosswos -lcwos -lglosswos -lgccwos $L/end.o \
     > /dev/null 2> $W/$tag.ld
  n=$(grep -c 'undefined reference' $W/$tag.ld)
  if [ "$n" = 0 ] && [ -f $W/$tag.exe ]; then
    printf "  %-16s LINKS (%s b) -- so no defect here, expected %s\n" \
      "$tag" "$(stat -c%s $W/$tag.exe)" "$expect"
  else
    printf "  %-16s FAILS, %s undefined: %s\n" "$tag" "$n" \
      "$(grep -o "undefined reference to \`[^']*'" $W/$tag.ld | sed "s/undefined reference to .//;s/.$//" | sort -u | tr '\n' ' ')"
  fi
}
probe aligned_alloc 'void*p=aligned_alloc(16,64);(void)p;'            'posix_memalign'
probe arc4random    'unsigned u=arc4random();(void)u;'                'getentropy'
probe rpmatch       'int r=rpmatch("y");(void)r;'                     'regcomp/regexec/regfree'
probe execl         'execl("x","x",(char*)0);'                        'fork'
probe sbrk          'void*p=sbrk(0);(void)p;'                         'sbrk'
probe arc4buf       'char b[8];arc4random_buf(b,8);'                  'getentropy'

echo
echo "##### 3. control: a call that must link, so the harness is not broken #####"
probe malloc_ctl    'void*p=malloc(64);free(p);'                      'nothing'
probe memalign_ctl  'void*p=memalign(16,64);free(p);'                 'nothing'
