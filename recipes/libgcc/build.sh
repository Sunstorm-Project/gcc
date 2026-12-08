PKG_CODE="SSTlgcc"
VERSION="15.2.0"
URL=""
SHA256=""

# GCC runtime library — extracted from the cross-toolchain.
#
# Tier 6 (2026-04-18) flipped bootstrap.sh to --enable-shared so the cross
# toolchain now produces libgcc_s.so.1 alongside libgcc.a and libgcc_eh.a.
# Ships all three: libgcc.a (the static archive), libgcc_eh.a (C++ exception
# helpers, appended to LIB_SPEC by the Tier 6 v5 linker driver), and
# libgcc_s.so.1 + libgcc_s.so symlink so on-target g++ -lgcc_s can resolve
# both the SONAME reference and the plain -lgcc_s linker search.
build_libgcc() {
    banner "Building: libgcc ${VERSION} (from cross-toolchain)"
    local staging_destination="${STAGING}/libgcc"
    rm -rf "${staging_destination}"
    mkdir -p "${staging_destination}${PREFIX}/lib"

    # Query the cross-toolchain for its actual GCC version rather than
    # hardcoding 15.2.0, so the recipe stays correct if the toolchain is
    # rebuilt against a different GCC release.
    local cross_gcc_version
    cross_gcc_version=$("${CROSS_PREFIX}/bin/sparc-sun-solaris2.7-gcc" -dumpversion 2>/dev/null)
    [ -n "${cross_gcc_version}" ] || die "cross-GCC -dumpversion produced no output"

    local archive_source_dir="${CROSS_PREFIX}/lib/gcc/sparc-sun-solaris2.7/${cross_gcc_version}"
    local libgcc_archive_source="${archive_source_dir}/libgcc.a"
    [ -f "${libgcc_archive_source}" ] || die "libgcc.a not found at ${libgcc_archive_source}"

    log "  Copying libgcc.a (cross-GCC ${cross_gcc_version}) into staging..."
    cp "${libgcc_archive_source}" "${staging_destination}${PREFIX}/lib/libgcc.a"

    local libgcc_eh_source="${archive_source_dir}/libgcc_eh.a"
    if [ -f "${libgcc_eh_source}" ]; then
        log "  Copying libgcc_eh.a into staging..."
        cp "${libgcc_eh_source}" "${staging_destination}${PREFIX}/lib/libgcc_eh.a"
    fi

    # Shared libgcc lives under the target subtree, not the per-version
    # lib/gcc/ dir.  cp -P preserves the symlink from libgcc_s.so -> .so.1.
    local shared_source_dir="${CROSS_PREFIX}/sparc-sun-solaris2.7/lib"
    if [ -f "${shared_source_dir}/libgcc_s.so.1" ]; then
        log "  Copying libgcc_s.so.1 + libgcc_s.so symlink into staging..."
        cp -P "${shared_source_dir}/libgcc_s.so.1" "${staging_destination}${PREFIX}/lib/"
        # cp -P the symlink too when present, otherwise create it fresh.
        if [ -L "${shared_source_dir}/libgcc_s.so" ]; then
            cp -P "${shared_source_dir}/libgcc_s.so" "${staging_destination}${PREFIX}/lib/"
        else
            ln -sf libgcc_s.so.1 "${staging_destination}${PREFIX}/lib/libgcc_s.so"
        fi
    fi

    pkg_staging "${PKG_CODE}" "${VERSION}" "${staging_destination}" "${PACKAGES_DIR}/libgcc"
}
