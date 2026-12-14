#!/usr/xpg4/bin/sh
# gcc/test.sh — runs on the Solaris 7 VM after pkgadd of SSTgcc.
# Exit 0 = pass; non-zero = fail.
#
# Needs POSIX sh (/usr/xpg4/bin/sh) because this script uses $(...)
# command substitution, which Solaris 7's classic Bourne /bin/sh
# rejects with "syntax error: `…=$' unexpected".

set -e
# A developer shell can hide a missing runtime search path in the drivers.
# Solaris ksh returns failure for unset names under set -e.
LD_LIBRARY_PATH= LD_LIBRARY_PATH_32= LD_PRELOAD= LD_PRELOAD_32=
unset LD_LIBRARY_PATH LD_LIBRARY_PATH_32 LD_PRELOAD LD_PRELOAD_32
SST_PREFIX="${SST_PREFIX:-/opt/sst}"
GCC=${SST_PREFIX}/bin/gcc

[ -x "$GCC" ] || { echo "FAIL: $GCC not executable"; exit 1; }
file "${SST_PREFIX}/gcc/bin/gcc" | grep -i sparc \
    || { echo "FAIL: $GCC is not SPARC ELF: $(file $GCC)"; exit 1; }

for driver in gcc g++ cpp; do
    version=$("${SST_PREFIX}/bin/$driver" -dumpfullversion -dumpversion)
    [ "$version" = 15.3.0 ] || { echo "FAIL: $driver version $version"; exit 1; }
done

# Compile and run through a real pipeline: no-op spawn file actions can
# return success while emitting empty objects, which version checks miss.
TMP=/var/tmp/gcc-test-$$
mkdir "$TMP"
cat > "$TMP/hello.c" <<'EOF'
#include <stdio.h>
int main(void) {
    printf("hello from gcc test\n");
    return 0;
}
EOF
$GCC -pipe -o "$TMP/hello" "$TMP/hello.c" || { echo "FAIL: gcc compile"; rm -rf "$TMP"; exit 1; }
output=$("$TMP/hello") || { echo "FAIL: hello binary did not run"; rm -rf "$TMP"; exit 1; }
[ "$output" = "hello from gcc test" ] || { echo "FAIL: unexpected output: $output"; rm -rf "$TMP"; exit 1; }
rm -rf "$TMP"
echo "PASS: gcc compile + run"

# Exercise g++, the C++ headers, standard library and exception runtime together.
GXX=${SST_PREFIX}/bin/g++
[ -x "$GXX" ] || { echo "FAIL: $GXX not executable"; exit 1; }
TMP=/var/tmp/gcc-cxx-test-$$
mkdir "$TMP"
trap 'rm -rf "$TMP"' 0
trap 'exit 1' 1 2 3 15
cat > "$TMP/hello.cpp" <<'EOF'
#include <iostream>
#include <stdexcept>
#include <string>
#include <vector>
static int initialized;
struct Startup { Startup() { ++initialized; } };
static Startup startup;
int main() {
    if (initialized != 1) return 2;
    std::vector<std::string> values(2, "sst");
    try {
        throw std::runtime_error(values.at(0) + values.at(1));
    } catch (const std::exception& error) {
        std::cout << error.what() << std::endl;
        return std::string(error.what()) == "sstsst" ? 0 : 1;
    }
    return 1;
}
EOF
"$GXX" -pipe -o "$TMP/hello-cxx" "$TMP/hello.cpp" || { echo "FAIL: g++ compile/link"; exit 1; }
output=$("$TMP/hello-cxx") || { echo "FAIL: C++ runtime/exception test"; exit 1; }
[ "$output" = "sstsst" ] || { echo "FAIL: unexpected C++ output: $output"; exit 1; }
echo "PASS: g++ compile + run + static constructor + exception handling"

# Exercise the C++17 floating conversion implementation and classification
# gates used while building libstdc++; a banner/header-only check misses these.
cat > "$TMP/charconv.cpp" <<'EOF_CHARCONV'
#include <charconv>
#include <cmath>
#include <cstdio>
#include <limits>
#include <system_error>
template<class T> bool roundtrip(T value) {
    char buffer[128];
    auto written=std::to_chars(buffer,buffer+sizeof buffer,value,std::chars_format::general);
    if(written.ec!=std::errc{}) return false;
    T parsed=0;
    auto read=std::from_chars(buffer,written.ptr,parsed,std::chars_format::general);
    return read.ec==std::errc{} && read.ptr==written.ptr && parsed==value
        && std::isfinite(parsed) && !std::isnan(parsed);
}
int main() {
    if(!roundtrip(1.25) || !roundtrip(1.25L)) return 1;
    if(!std::isnan(std::numeric_limits<double>::quiet_NaN())
       || !std::isnan(std::numeric_limits<long double>::quiet_NaN())) return 2;
    std::puts("PASS floating charconv double/long-double roundtrip and NaN classification");
}
EOF_CHARCONV
"$GXX" -pipe -std=c++17 -o "$TMP/charconv" "$TMP/charconv.cpp" || { echo "FAIL: floating charconv compile/link"; exit 1; }
"$TMP/charconv" || { echo "FAIL: floating charconv runtime"; exit 1; }

# Solaris 7 runs a shared object's .init but does not process DT_INIT_ARRAY.
# Exercise normal C++ global initialization and an explicit array entry.
cat > "$TMP/shared.cpp" <<'EOF_SHARED'
static int constructed, array_calls;
struct Startup { Startup() { ++constructed; } ~Startup() {} };
static Startup startup;
static void initialize() { ++array_calls; }
__attribute__((section(".init_array"), used))
static void (*const entry)() = initialize;
extern "C" int counts() { return 10 * constructed + array_calls; }
EOF_SHARED
cat > "$TMP/check.c" <<'EOF_CHECK'
#include <stdio.h>
extern int counts(void);
int main(void) {
    int n = counts();
    printf("Shared initialization count %d (expected 11)\n", n);
    return n == 11 ? 0 : 1;
}
EOF_CHECK
"$GXX" -fPIC -shared "$TMP/shared.cpp" -o "$TMP/libstartup.so"
"$GCC" "$TMP/check.c" -L"$TMP" -R"$TMP" -lstartup -o "$TMP/check"
"$TMP/check"
echo "PASS: shared library constructors"
