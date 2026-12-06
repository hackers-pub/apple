#!/bin/sh
set -eu

if [ "${CI_XCODEBUILD_ACTION:-}" != archive ]; then
    exit 0
fi

if [ -z "${SENTRY_DSN:-}" ] && [ -z "${CI_COMMIT:-}" ]; then
    exit 0
fi

case "${SENTRY_DSN:-}" in
    '') ;;
    https://?*) ;;
    *) printf '%s\n' 'error: SENTRY_DSN must be an HTTPS URL.' >&2; exit 1 ;;
esac

{
    if [ -n "${SENTRY_DSN:-}" ]; then
        # An xcconfig treats // as a comment. Insert an empty build setting between the slashes.
        # shellcheck disable=SC2016
        printf 'SENTRY_DSN = https:/$()/%s\n' "${SENTRY_DSN#https://}"
    fi
    if [ -n "${CI_COMMIT:-}" ]; then
        printf 'SENTRY_GIT_COMMIT = %s\n' "$CI_COMMIT"
    fi
} > "${CI_PRIMARY_REPOSITORY_PATH:?}/Sentry.local.xcconfig"
