PKG_CODE="SSTlstdc"
VERSION="15.2.0"
URL=""
SHA256=""

# libstdc++ — extracted from the cross-toolchain.
# Ships the C++ standard library so that programs compiled with
# GCC 15 g++ can run on Solaris 7 without needing the full compiler.
build_libstdcxx() {
    banner "Building: libstdc++ ${VERSION} (extracted from cross-toolchain)"
    local dest="${STAGING}/libstdcxx"
    rm -rf "$dest"
    mkdir -p "${dest}${PREFIX}/lib"

    local cross_target_lib="${CROSS_PREFIX}/sparc-sun-solaris2.7/lib"
    local cross_target_include="${CROSS_PREFIX}/sparc-sun-solaris2.7/include"

    log "  Copying libstdc++ from cross-toolchain..."

    # Shared library
    if [ -f "${cross_target_lib}/libstdc++.so" ]; then
        # Find the versioned .so (e.g. libstdc++.so.6.0.34)
        local versioned_so
        versioned_so=$(ls "${cross_target_lib}"/libstdc++.so.*.*.* 2>/dev/null | head -1)
        if [ -n "${versioned_so}" ]; then
            cp "${versioned_so}" "${dest}${PREFIX}/lib/"
            local versioned_name
            versioned_name=$(basename "${versioned_so}")
            # Create major version symlink (e.g. libstdc++.so.6)
            local major_so
            major_so=$(ls "${cross_target_lib}"/libstdc++.so.[0-9] 2>/dev/null | head -1)
            if [ -n "${major_so}" ]; then
                local major_name
                major_name=$(basename "${major_so}")
                ln -sf "${versioned_name}" "${dest}${PREFIX}/lib/${major_name}"
            fi
            ln -sf "${versioned_name}" "${dest}${PREFIX}/lib/libstdc++.so"
            log "  Copied ${versioned_name}"
        else
            cp "${cross_target_lib}/libstdc++.so" "${dest}${PREFIX}/lib/"
            log "  Copied libstdc++.so (no versioned variant found)"
        fi
    else
        log "  WARNING: libstdc++.so not found at ${cross_target_lib}"
        log "  The Canadian cross build may provide this later."
    fi

    # Static library
    if [ -f "${cross_target_lib}/libstdc++.a" ]; then
        cp "${cross_target_lib}/libstdc++.a" "${dest}${PREFIX}/lib/"
        log "  Copied libstdc++.a"
    fi

    # C++ headers
    local cxx_header_dir="${cross_target_include}/c++/${VERSION}"
    if [ -d "${cxx_header_dir}" ]; then
        mkdir -p "${dest}${PREFIX}/include"
        cp -r "${cxx_header_dir}" "${dest}${PREFIX}/include/c++/"
        log "  Copied C++ headers from ${cxx_header_dir}"
    else
        # Try GCC internal include path
        local gcc_cxx_headers="${CROSS_PREFIX}/${TARGET}/include/c++/${VERSION}"
        if [ -d "${gcc_cxx_headers}" ]; then
            mkdir -p "${dest}${PREFIX}/include"
            cp -r "${gcc_cxx_headers}" "${dest}${PREFIX}/include/c++/"
            log "  Copied C++ headers from ${gcc_cxx_headers}"
        else
            log "  WARNING: C++ headers not found for version ${VERSION}"
        fi
    fi

    # Stage headers and libs for downstream (C++ packages need these)
    cp -rP "${dest}${PREFIX}/lib"/libstdc++.* "${SYSROOT}${PREFIX}/lib/" 2>/dev/null || true
    if [ -d "${dest}${PREFIX}/include/c++" ]; then
        mkdir -p "${SYSROOT}${PREFIX}/include"
        cp -r "${dest}${PREFIX}/include/c++" "${SYSROOT}${PREFIX}/include/" 2>/dev/null || true
    fi

    pkg_staging "${PKG_CODE}" "${VERSION}" "${dest}" "${PACKAGES_DIR}/libstdcxx"
}
