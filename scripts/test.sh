#!/bin/zsh
set -eu
cd "${0:A:h:h}"
# Some standalone Command Line Tools releases keep Testing macros in a subfolder.
plugin="$(xcode-select -p)/usr/lib/swift/host/plugins/testing/libTestingMacros.dylib"
if [[ -f "$plugin" ]]; then
    exec swift test -Xswiftc -load-plugin-library -Xswiftc "$plugin"
fi
exec swift test
