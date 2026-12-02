#!/bin/zsh
# Renders the office and every character part to PNGs in the given folder.
set -e
cd "$(dirname "$0")"
swift build --product Mailroom 2>&1 | grep -E "error|Compiling|complete" | tail -20
"$(swift build --show-bin-path)/Mailroom" --snapshot "$1"
