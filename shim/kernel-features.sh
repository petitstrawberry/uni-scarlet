#!/bin/sh
# The kernel features an application needs, one per line.
#
# Usage: kernel-features.sh <application> <kernel Cargo.toml>
#
# The application is what `uk-cc` links. Its undefined symbols are the kernel's
# entries it calls, and the kernel's manifest says which feature each needs
# ([package.metadata.scarlet.link-features]). `cargo scarlet build` finds the
# same features in the linked image; this needs no image.
set -eu

app=${1:?application}
manifest=${2:?kernel Cargo.toml}

llvm-nm -u "$app" | awk '
    FNR == NR { if ($1 == "U") needed[$2] = 1; next }
    /^\[/ { rules = ($0 == "[package.metadata.scarlet.link-features]"); next }
    rules && /^[a-z0-9-]+ *= *\[.*\]/ {
        feature = $1
        sub(/^[^\[]*\[/, ""); sub(/\].*/, ""); gsub(/[" ]/, "")
        count = split($0, symbols, ",")
        for (i = 1; i <= count; i++)
            if (symbols[i] in needed) { print feature; break }
    }
' - "$manifest"
