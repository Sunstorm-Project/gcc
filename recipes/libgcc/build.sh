PKG_CODE="SSTlgcc"
VERSION="15.3.0"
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
    local compiler="${CROSS_PREFIX}/bin/sparc-sun-solaris2.7-gcc"
    local cross_gcc_version cross_gcc_target
    cross_gcc_version=$("${compiler}" -dumpfullversion -dumpversion) || die "Cannot query GCC runtime version"
    cross_gcc_target=$("${compiler}" -dumpmachine) || die "Cannot query GCC runtime target"
    [ "${cross_gcc_version}" = "${VERSION}" ] || die "GCC runtime version ${cross_gcc_version} does not match package ${VERSION}"
    [ "${cross_gcc_target}" = "sparc-sun-solaris2.7" ] || die "GCC runtime target ${cross_gcc_target} is not Solaris 7 SPARC"
    local archive_source_dir="${CROSS_PREFIX}/lib/gcc/sparc-sun-solaris2.7/${cross_gcc_version}"
    local libgcc_archive_source="${archive_source_dir}/libgcc.a"
    [ -s "${libgcc_archive_source}" ] || die "libgcc.a not found at ${libgcc_archive_source}"

    local libgcc_eh_source="${archive_source_dir}/libgcc_eh.a"
    local shared_source_dir="${CROSS_PREFIX}/sparc-sun-solaris2.7/lib"
    [ -s "${libgcc_eh_source}" ] || die "Matching libgcc_eh.a is missing"
    [ -s "${shared_source_dir}/libgcc_s.so.1" ] || die "Matching shared libgcc runtime is missing"
    local staging_destination="${STAGING}/libgcc"
    rm -rf "${staging_destination}"
    mkdir -p "${staging_destination}${PREFIX}/lib"

    log "  Copying libgcc.a (cross-GCC ${cross_gcc_version}) into staging..."
    cp "${libgcc_archive_source}" "${staging_destination}${PREFIX}/lib/libgcc.a"

    if [ -f "${libgcc_eh_source}" ]; then
        log "  Copying libgcc_eh.a into staging..."
        cp "${libgcc_eh_source}" "${staging_destination}${PREFIX}/lib/libgcc_eh.a"
    fi

    # Shared libgcc lives under the target subtree, not the per-version
    # lib/gcc/ dir.  cp -P preserves the symlink from libgcc_s.so -> .so.1.
    if [ -f "${shared_source_dir}/libgcc_s.so.1" ]; then
        log "  Copying libgcc_s.so.1 + libgcc_s.so symlink into staging..."
        cp -L "${shared_source_dir}/libgcc_s.so.1" "${staging_destination}${PREFIX}/lib/"
        ln -sf libgcc_s.so.1 "${staging_destination}${PREFIX}/lib/libgcc_s.so"
    fi

    pkg_staging "${PKG_CODE}" "${VERSION}" "${staging_destination}" "${PACKAGES_DIR}/libgcc"
}
