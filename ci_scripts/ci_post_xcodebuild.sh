#!/bin/sh
set -eu

if [ "${CI_XCODEBUILD_ACTION:-}" != archive ] ||
   [ "${CI_XCODEBUILD_EXIT_CODE:-}" != 0 ] ||
   [ -n "${CI_PULL_REQUEST_NUMBER:-}" ]; then
    exit 0
fi

if [ -z "${SENTRY_AUTH_TOKEN:-}" ]; then
    printf '%s\n' 'warning: Set SENTRY_AUTH_TOKEN to upload archive dSYMs to Sentry.' >&2
    exit 0
fi

dsym_dir="${CI_ARCHIVE_PATH:-}/dSYMs"
set -- "$dsym_dir/"*.dSYM
if [ -z "${CI_ARCHIVE_PATH:-}" ] || [ ! -d "$1" ]; then
    printf '%s\n' 'warning: Xcode Cloud did not produce archive dSYMs for Sentry.' >&2
    exit 0
fi

upload_dsyms() {
    cd "${CI_PRIMARY_REPOSITORY_PATH:?}" || return
    if ! command -v mise >/dev/null 2>&1; then
        env -u SENTRY_AUTH_TOKEN brew install mise || return
        mise_prefix=$(brew --prefix mise) || return
        PATH="$mise_prefix/bin:$PATH"
        export PATH
    fi

    env -u SENTRY_AUTH_TOKEN mise trust ./mise.toml || return
    env -u SENTRY_AUTH_TOKEN mise install http:sentry || return
    sentry_install_dir=$(env -u SENTRY_AUTH_TOKEN mise where http:sentry) || return
    SENTRY_ORG=hackerspub SENTRY_PROJECT=apple SENTRY_CONFIG_DIR="$PWD/.sentry-local" \
        "$sentry_install_dir/sentry" debug-files upload --type dsym --wait=120 "$dsym_dir"
}

if ! upload_dsyms; then
    printf '%s\n' 'warning: Sentry dSYM upload failed. Upload the dSYMs from the archive manually.' >&2
fi
