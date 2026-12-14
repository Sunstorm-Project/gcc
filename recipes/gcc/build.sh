PKG_CODE="SSTgcc"
VERSION="15.3.0"
URL=""     # Built by Canadian cross — not downloaded here
SHA256=""  # N/A

# build_gcc: Partition the Canadian cross tarball into an SVR4-ready
# staging tree.  The tarball is produced by toolchain/build.sh and
# mounted into the container at /opt/toolchain-output/.
#
# This function keeps only the compiler proper (gcc, g++, cc1, cc1plus,
# collect2, specs, CRT objects, man/info pages).  Everything that ships
# in a companion package (binutils, libgcc, libstdc++, libsolcompat,
# GMP/MPFR/MPC shared libs) is excluded — those are declared as
# dependencies in the depend file.
build_gcc() {
    banner "Building: gcc ${VERSION} (partitioned from Canadian cross tarball)"

    local toolchain_tarball="/opt/toolchain-output/gcc-${VERSION}-${TARGET}.tar.gz"
    if [ ! -f "${toolchain_tarball}" ]; then
        log "  ERROR: Canadian cross tarball not found at ${toolchain_tarball}"
        log "  Run toolchain/build.sh first, or mount the output directory."
        return 1
    fi

    local extract_dir="${WORK}/gcc-canadian-extract"
    local dest="${STAGING}/gcc"
    rm -rf "${extract_dir}" "${dest}"
    mkdir -p "${extract_dir}" "${dest}"

    log "  Extracting Canadian cross tarball..."
    tar xf "${toolchain_tarball}" -C "${extract_dir}"

    # Cached Canadian archives can contain a duplicate copied from the sysroot.
    # Solaris 7 pkgadd cannot parse its space-containing pathname.
    local fixed_motif="${extract_dir}${PREFIX}/lib/gcc/${TARGET}/${VERSION}/include-fixed/root/opt/sysroot-build/usr/dt/include/Xm"
    if [ -f "${fixed_motif}/XmosP 2.h" ]; then
        cmp -s <(sed 's@/Xm/XmosP 2\.h"@/Xm/XmosP.h"@' "${fixed_motif}/XmosP 2.h") \
               "${fixed_motif}/XmosP.h" || die "Unexpected duplicate Motif header in the GCC archive"
        rm "${fixed_motif}/XmosP 2.h" || return 1
    fi

    # Solaris 7 relies on the startup object's constructor walker.
    local crt1="${extract_dir}${PREFIX}/lib/gcc/${TARGET}/${VERSION}/crt1.o"
    local crt_symbols
    crt_symbols=$("${NM}" -u "${crt1}") || die "Cannot inspect GCC startup object"
    if ! awk '
        $NF == "__init_array_start" { start = 1 }
        $NF == "__init_array_end" { end = 1 }
        END { exit !(start && end) }
    ' <<< "${crt_symbols}"; then
        die "GCC startup object lacks the Solaris 7 constructor walker; rebuild the native toolchain archive"
    fi

    # The tarball extracts with paths like ./opt/sst/gcc/bin/gcc
    # Normalize: find the actual prefix root
    local tarball_prefix="${extract_dir}"

    # --- Keep: compiler binaries ---
    local gcc_bin_dir="${tarball_prefix}${SST_GCC:-${PREFIX}/gcc}/bin"
    if [ -d "${gcc_bin_dir}" ]; then
        mkdir -p "${dest}${PREFIX}/gcc/bin"
        cp -rP "${gcc_bin_dir}"/* "${dest}${PREFIX}/gcc/bin/" || return 1
        log "  Staged gcc/bin/"
    else
        # Try alternate layout where gcc lives directly under PREFIX
        gcc_bin_dir="${tarball_prefix}${PREFIX}/bin"
        if [ -d "${gcc_bin_dir}" ]; then
            mkdir -p "${dest}${PREFIX}/bin"
            # Only copy compiler binaries, not binutils (g-prefixed)
            for compiler_binary in gcc g++ cpp gcov gcov-tool gcov-dump \
                                   gcc-ar gcc-nm gcc-ranlib \
                                   "${TARGET}-gcc" "${TARGET}-g++" "${TARGET}-cpp"; do
                if [ -f "${gcc_bin_dir}/${compiler_binary}" ]; then
                    cp "${gcc_bin_dir}/${compiler_binary}" "${dest}${PREFIX}/bin/"
                fi
            done
            log "  Staged compiler binaries from bin/"
        fi
    fi

    # --- Keep: GCC internal libraries (cc1, cc1plus, collect2, specs, CRT) ---
    local gcc_lib_dir="${tarball_prefix}${PREFIX}/lib/gcc/${TARGET}/${VERSION}"
    if [ -d "${gcc_lib_dir}" ]; then
        mkdir -p "${dest}${PREFIX}/lib/gcc/${TARGET}/${VERSION}"
        cp -rP "${gcc_lib_dir}"/* "${dest}${PREFIX}/lib/gcc/${TARGET}/${VERSION}/"
        log "  Staged lib/gcc/${TARGET}/${VERSION}/"
    else
        log "  WARNING: GCC lib directory not found at ${gcc_lib_dir}"
    fi

    # --- Keep: libexec (cc1, cc1plus, collect2, lto1, lto-wrapper) ---
    local gcc_libexec_dir="${tarball_prefix}${PREFIX}/libexec/gcc/${TARGET}/${VERSION}"
    if [ -d "${gcc_libexec_dir}" ]; then
        mkdir -p "${dest}${PREFIX}/libexec/gcc/${TARGET}/${VERSION}"
        cp -rP "${gcc_libexec_dir}"/* "${dest}${PREFIX}/libexec/gcc/${TARGET}/${VERSION}/"
        log "  Staged libexec/gcc/${TARGET}/${VERSION}/"
    fi

    # A partial specs file suppresses GCC's built-in Solaris startup specs.
    # The native driver now carries the runtime path in LINK_SPEC.
    local specs_path="${dest}${PREFIX}/lib/gcc/${TARGET}/${VERSION}/specs"
    if [ -e "$specs_path" ] || [ -L "$specs_path" ]; then
        die "Unexpected vendor specs file in native GCC archive"
    fi
    local shared_start="${gcc_lib_dir}/crtbeginS.o"
    crt_symbols=$("${NM}" --defined-only "$shared_start") || die "Cannot inspect $shared_start"
    grep -q ' __sst_sol7_run_init_array$' <<< "$crt_symbols" ||
        die "Missing shared-library initializer in $shared_start"

    # Reject a stale Canadian archive before creating the SVR4 package.
    local tool dynamic native_bin="${dest}${PREFIX}/gcc/bin"
    local native_exec="${dest}${PREFIX}/libexec/gcc/${TARGET}/${VERSION}"
    for tool in "$native_bin"/{gcc,g++,cpp} "$native_exec"/{cc1,cc1plus,collect2,install-tools/fixincl}; do
        dynamic=$("${CROSS_PREFIX}/bin/${TARGET}-readelf" -d "$tool") ||
            die "Cannot read native GCC executable $tool"
        if ! grep -F '(RPATH)' <<< "$dynamic" | grep -Fq "[${PREFIX}/lib]"; then
            die "Missing Solaris 7 runtime search path in $tool"
        fi
    done

    # --- Keep: man pages ---
    local gcc_man_dir="${tarball_prefix}${PREFIX}/gcc/man"
    if [ -d "${gcc_man_dir}" ]; then
        mkdir -p "${dest}${PREFIX}/gcc/man"
        cp -rP "${gcc_man_dir}"/* "${dest}${PREFIX}/gcc/man/"
        log "  Staged man pages"
    fi
    # Also check PREFIX/man and PREFIX/share/man
    for man_path in "${tarball_prefix}${PREFIX}/man" "${tarball_prefix}${PREFIX}/share/man"; do
        if [ -d "${man_path}" ]; then
            mkdir -p "${dest}${PREFIX}/share/man"
            cp -rP "${man_path}"/* "${dest}${PREFIX}/share/man/" 2>/dev/null || true
        fi
    done

    # --- Keep: info pages ---
    for info_path in "${tarball_prefix}${PREFIX}/gcc/info" \
                     "${tarball_prefix}${PREFIX}/info" \
                     "${tarball_prefix}${PREFIX}/share/info"; do
        if [ -d "${info_path}" ]; then
            mkdir -p "${dest}${PREFIX}/share/info"
            cp -rP "${info_path}"/* "${dest}${PREFIX}/share/info/" 2>/dev/null || true
            log "  Staged info pages"
            break
        fi
    done

    # --- Keep: GCC plugin headers (if present) ---
    local plugin_include="${tarball_prefix}${PREFIX}/lib/gcc/${TARGET}/${VERSION}/plugin/include"
    if [ -d "${plugin_include}" ]; then
        log "  Staged GCC plugin headers"
    fi

    # --- Exclude: files that belong to other SST packages ---
    # These are declared as dependencies and ship separately.

    # binutils (SSTbinut) — g-prefixed tools
    rm -f "${dest}${PREFIX}/bin"/g{ld,ld.bfd,as,ar,nm,ranlib,objdump,objcopy,strip,readelf,size,strings,addr2line,c++filt,elfedit,gprof} 2>/dev/null || true

    # libgcc (SSTlgcc)
    rm -f "${dest}${PREFIX}/lib"/libgcc_s.so* "${dest}${PREFIX}/lib"/libgcc_s.a \
          "${dest}${PREFIX}/lib"/libgcc.a \
          "${dest}${PREFIX}/lib"/libatomic.* 2>/dev/null || true

    # libstdc++ (SSTlstdc)
    rm -f "${dest}${PREFIX}/lib"/libstdc++.* 2>/dev/null || true
    rm -rf "${dest}${PREFIX}/include/c++" 2>/dev/null || true

    # libsolcompat (SSTlsolc)
    rm -f "${dest}${PREFIX}/lib"/libsolcompat.* 2>/dev/null || true
    rm -rf "${dest}${PREFIX}/include/solcompat" 2>/dev/null || true

    # GMP/MPFR/MPC shared libs (if the Canadian cross installed them)
    rm -f "${dest}${PREFIX}/lib"/libgmp.* "${dest}${PREFIX}/lib"/libmpfr.* \
          "${dest}${PREFIX}/lib"/libmpc.* "${dest}${PREFIX}/lib"/libisl.* 2>/dev/null || true

    # Clean up .la files
    find "${dest}" -name '*.la' -delete 2>/dev/null || true

    # Verify we actually have a gcc binary
    local staged_gcc
    staged_gcc=$(find "${dest}" -name gcc -type f 2>/dev/null | head -1)
    if [ -z "${staged_gcc}" ]; then
        log "  ERROR: No gcc binary found in staged output"
        log "  Contents of dest:"
        find "${dest}" -type f | head -20
        return 1
    fi
    log "  Verified: $(file "${staged_gcc}")"

    # --- Symlinks: /opt/sst/bin/gcc → ../gcc/bin/gcc (and friends) ---
    # Consumers (perl Configure -Dcc=gcc, hint:perl-hints' gcc probe,
    # gcc/test.sh, downstream pkgs) look for /opt/sst/bin/gcc on the
    # target's PATH.  The Canadian-cross tarball installs everything
    # under /opt/sst/gcc/bin/ and never writes into /opt/sst/bin/, so
    # without these symlinks gcc is invisible to anything that doesn't
    # already know to extend PATH with /opt/sst/gcc/bin.
    mkdir -p "${dest}${PREFIX}/bin"
    local gcc_staged_bin="${dest}${PREFIX}/gcc/bin"
    if [ -d "${gcc_staged_bin}" ]; then
        for driver in gcc g++ cpp gcc-ar gcc-nm gcc-ranlib \
                      gcov gcov-tool gcov-dump \
                      lto-dump c++; do
            if [ -e "${gcc_staged_bin}/${driver}" ]; then
                ln -sf "../gcc/bin/${driver}" "${dest}${PREFIX}/bin/${driver}"
                log "  Symlinked ${PREFIX}/bin/${driver} -> ../gcc/bin/${driver}"
            fi
        done
    fi

    pkg_staging "${PKG_CODE}" "${VERSION}" "${dest}" "${PACKAGES_DIR}/gcc"
}
