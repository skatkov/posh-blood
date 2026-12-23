#!/bin/sh
# Clang wrapper for Linux builds of posh-blood:
# Rewrites strict -std=c23 to -std=gnu23 and drops -fno-gnu-inline-asm for Clang 23 compatibility
# with pkg/ui's ELF .deplibs __asm__ macro.
n=$#
i=0
while [ "$i" -lt "$n" ]; do
    arg=$1
    shift
    i=$((i + 1))
    case "$arg" in
        -fno-gnu-inline-asm)
            ;;
        -std=c23)
            set -- "$@" -std=gnu23
            ;;
        *)
            set -- "$@" "$arg"
            ;;
    esac
done
exec clang "$@"
