#!/bin/zsh
# Renders every screen of Mailroom to PNGs, offscreen.
#
#   ./snapshot.sh <folder>   render into a folder to look at
#   ./snapshot.sh check      compare with the saved references in Snapshots/, and fail on any visual change
#   ./snapshot.sh update     replace the references after an intended visual change, then commit Snapshots/
set -e
cd "$(dirname "$0")"
swift build --product Mailroom 2>&1 | grep -E "error|Compiling|complete" | tail -20
BIN="$(swift build --show-bin-path)/Mailroom"
case "${1:-}" in
  check) "$BIN" --snapshot-check Snapshots ;;
  update)
    rm -rf Snapshots && mkdir Snapshots
    "$BIN" --snapshot Snapshots
    rm -f Snapshots/*.gif
    echo "References updated in $PWD/Snapshots. Look over the changes, then commit them." ;;
  "") echo "Usage: ./snapshot.sh <folder> | check | update"; exit 1 ;;
  *) "$BIN" --snapshot "$1" ;;
esac
