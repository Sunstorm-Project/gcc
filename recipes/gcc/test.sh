#!/usr/xpg4/bin/sh
# gcc/test.sh — runs on the Solaris 7 VM after pkgadd of SSTgcc.
# Exit 0 = pass; non-zero = fail.
#
# Needs POSIX sh (/usr/xpg4/bin/sh) because this script uses $(...)
# command substitution, which Solaris 7's classic Bourne /bin/sh
# rejects with "syntax error: `…=$' unexpected".

set -e
SST_PREFIX="${SST_PREFIX:-/opt/sst}"
GCC=${SST_PREFIX}/bin/gcc

[ -x "$GCC" ] || { echo "FAIL: $GCC not executable"; exit 1; }
file "$GCC" | grep -i sparc \
    || { echo "FAIL: $GCC is not SPARC ELF: $(file $GCC)"; exit 1; }

$GCC --version | head -1

# Compile and run a tiny C program — proves the compiler+linker+libc work
TMP=/var/tmp/gcc-test-$$
mkdir -p "$TMP"
cat > "$TMP/hello.c" <<'EOF'
#include <stdio.h>
int main(void) {
    printf("hello from gcc test\n");
    return 0;
}
EOF
$GCC -o "$TMP/hello" "$TMP/hello.c" || { echo "FAIL: gcc compile"; rm -rf "$TMP"; exit 1; }
output=$("$TMP/hello") || { echo "FAIL: hello binary did not run"; rm -rf "$TMP"; exit 1; }
[ "$output" = "hello from gcc test" ] || { echo "FAIL: unexpected output: $output"; rm -rf "$TMP"; exit 1; }
rm -rf "$TMP"
echo "PASS: gcc compile + run"
