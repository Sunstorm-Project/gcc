PKG_CODE="SSTlstdc"
VERSION="15.3.0"
URL=""
SHA256=""

# libstdc++ — extracted from the cross-toolchain.
# Ships the C++ standard library so that programs compiled with
# GCC 15 g++ can run on Solaris 7 without needing the full compiler.
build_libstdcxx() {
    banner "Building: libstdc++ ${VERSION} (extracted from cross-toolchain)"
    local compiler="${CROSS_PREFIX}/bin/sparc-sun-solaris2.7-gcc"
    local cross_gcc_version cross_gcc_target
    cross_gcc_version=$("${compiler}" -dumpfullversion -dumpversion) || die "Cannot query GCC runtime version"
    cross_gcc_target=$("${compiler}" -dumpmachine) || die "Cannot query GCC runtime target"
    [ "${cross_gcc_version}" = "${VERSION}" ] || die "GCC runtime version ${cross_gcc_version} does not match package ${VERSION}"
    [ "${cross_gcc_target}" = "sparc-sun-solaris2.7" ] || die "GCC runtime target ${cross_gcc_target} is not Solaris 7 SPARC"
    local cross_target_lib="${CROSS_PREFIX}/sparc-sun-solaris2.7/lib"
    local cxx_header_dir="${CROSS_PREFIX}/sparc-sun-solaris2.7/include/c++/${VERSION}"
    [ -s "${cross_target_lib}/libstdc++.so" ] || die "Matching shared libstdc++ is missing"
    [ -s "${cross_target_lib}/libstdc++.a" ] || die "Matching static libstdc++ is missing"
    [ -s "${cxx_header_dir}/vector" ] || die "Matching C++ ${VERSION} headers are missing"
    [ -s "${cxx_header_dir}/sparc-sun-solaris2.7/bits/c++config.h" ] || die "Matching target C++ configuration header is missing"
    local versioned_so
    versioned_so=$(readlink -f "${cross_target_lib}/libstdc++.so") || die "Cannot resolve shared libstdc++"
    case "${versioned_so}" in
        "${cross_target_lib}"/libstdc++.so.6.*) ;;
        *) die "libstdc++ resolves outside the matching target runtime directory" ;;
    esac
    local dest="${STAGING}/libstdcxx"
    rm -rf "${dest}"
    mkdir -p "${dest}${PREFIX}/lib" "${dest}${PREFIX}/include/c++"
    cp "${versioned_so}" "${dest}${PREFIX}/lib/"
    ln -sf "$(basename "${versioned_so}")" "${dest}${PREFIX}/lib/libstdc++.so.6"
    ln -sf libstdc++.so.6 "${dest}${PREFIX}/lib/libstdc++.so"
    cp "${cross_target_lib}/libstdc++.a" "${dest}${PREFIX}/lib/"
    cp -r "${cxx_header_dir}" "${dest}${PREFIX}/include/c++/"

    # Stage headers and libs for downstream (C++ packages need these)
    cp -rP "${dest}${PREFIX}/lib"/libstdc++.* "${SYSROOT}${PREFIX}/lib/"
    if [ -d "${dest}${PREFIX}/include/c++" ]; then
        mkdir -p "${SYSROOT}${PREFIX}/include"
        cp -r "${dest}${PREFIX}/include/c++" "${SYSROOT}${PREFIX}/include/"
    fi

    pkg_staging "${PKG_CODE}" "${VERSION}" "${dest}" "${PACKAGES_DIR}/libstdcxx"
}
