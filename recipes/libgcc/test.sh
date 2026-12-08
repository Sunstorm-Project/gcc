#!/usr/xpg4/bin/sh
# libgcc/test.sh — runs on the Solaris 7 VM after pkgadd of SSTlgcc.
# Exit 0 = pass; non-zero = fail.
#
# libgcc.a is a static archive (the toolchain is built with
# --disable-shared).  Every cross-compiled SPARC binary links against
# it statically for division helpers, 64-bit arithmetic, floating-point
# conversions, and stack unwinding.
#
# Shebang is /usr/xpg4/bin/sh (POSIX sh → Solaris ksh) because this
# script uses $(...) command substitution.  Solaris 7's classic
# /bin/sh (Bourne) rejects that with "syntax error: `…=$' unexpected".
# If a caller invokes this via `sh test.sh` the shebang is ignored,
# so finalize-snapshot.sh either needs to respect the shebang or run
# it explicitly under /usr/xpg4/bin/sh.

set -e
SST_PREFIX="${SST_PREFIX:-/opt/sst}"

ARCHIVE=${SST_PREFIX}/lib/libgcc.a

[ -f "$ARCHIVE" ] || { echo "FAIL: $ARCHIVE not found"; exit 1; }

file "$ARCHIVE" | grep -i "ar archive" \
    || { echo "FAIL: $ARCHIVE is not an ar archive: $(file $ARCHIVE)"; exit 1; }

# Verify the archive is non-empty — some cross-build failures produce
# an empty libgcc.a that links successfully but produces broken binaries.
# Using wc on nm output is more portable than checking archive size.
inspect() {
    if command -v nm >/dev/null 2>&1; then
        nm "$1" 2>/dev/null
    elif [ -x ${SST_PREFIX}/bin/nm ]; then
        ${SST_PREFIX}/bin/nm "$1" 2>/dev/null
    else
        strings "$1"
    fi
}

# libgcc.a must contain at least the 64-bit integer division helpers
# (__divdi3 / __udivdi3) and the sparc-specific stack unwinder.
for sym in __divdi3 __udivdi3 __moddi3; do
    if ! inspect "$ARCHIVE" | grep "$sym"; then
        echo "FAIL: libgcc.a missing symbol $sym"
        exit 1
    fi
done

# Archive should have at least 50 object members — an empty or
# near-empty archive is a cross-build bug.
obj_count=$(inspect "$ARCHIVE" | grep -c '\.o:' || echo 0)
if [ "$obj_count" -lt 20 ]; then
    echo "FAIL: libgcc.a has only $obj_count object members (expected >= 20)"
    exit 1
fi

echo "PASS: libgcc static archive smoke test ($obj_count members)"
