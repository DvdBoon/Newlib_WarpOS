#!/bin/sh
export PATH=/gg/bin:$PATH
B=/mnt/d/tmp/newlib-rel-build
cd $B || exit 1

# -k: keep going after errors, so every failing file is recorded rather
# than just the first.
make -k -j"$(nproc)" > $B/make.log 2>&1
echo "make exit: $?" >> $B/make.log

echo "=== BUILD FINISHED ==="
echo "make exit line:"; tail -1 $B/make.log

echo
echo "=== how many compiles failed? ==="
printf "Error lines      : %s\n" "$(grep -c 'Error [0-9]' $B/make.log)"
printf "relocatable errs : %s\n" "$(grep -c 'relocation cannot be done when using -mrelocatable' $B/make.log)"
printf "other asm errors : %s\n" "$(grep -c 'Assembler messages' $B/make.log)"

echo
echo "=== which source files failed? ==="
grep -B3 "relocation cannot be done when using -mrelocatable" $B/make.log \
  | grep -oE "[A-Za-z0-9_./-]+\.c" | sort -u | head -30

echo
echo "=== did any archives get built? ==="
ls -la $B/libc.a $B/libm.a $B/libg.a 2>&1

echo
echo "=== last 15 lines of the log ==="
tail -15 $B/make.log
