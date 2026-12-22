#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
export MACOSX_DEPLOYMENT_TARGET=14.0
stage=$(mktemp -d "$PWD/.threadcue-build.XXXXXXXX")
old="$stage/old.app"
cleanup() {
  if [[ -e "$old" && ! -e ThreadCue.app ]]; then mv "$old" ThreadCue.app || return; fi
  rm -rf -- "$stage"
}
trap cleanup EXIT
app="$stage/ThreadCue.app"
mkdir -p .build/cache "$app/Contents/MacOS" "$app/Contents/Resources"
common=(-module-cache-path "$PWD/.build/cache" -O)
sources=(Sources/Session.swift Sources/Brief.swift Sources/ChildOutput.swift Sources/Remote.swift)
swiftc "${common[@]}" "${sources[@]}" Tests/SessionTests.swift -o "$stage/tests"
"$stage/tests"
swiftc "${common[@]}" Sources/Brand.swift Icon.swift -o "$stage/icon"
(cd "$stage" && ./icon)
install -m 644 Info.plist "$app/Contents/Info.plist"
install -m 644 remote.py brief.schema.json "$app/Contents/Resources/"
swiftc "${common[@]}" -whole-module-optimization "${sources[@]}" Sources/Brand.swift Sources/Card.swift Sources/Desktop.swift Sources/main.swift -o "$app/Contents/MacOS/ThreadCue"
python3 - "$app" <<'PY'
from pathlib import Path
import sys
app = Path(sys.argv[1])
expected = {'Contents/Info.plist','Contents/MacOS/ThreadCue','Contents/Resources/ThreadCue.icns',
            'Contents/Resources/remote.py','Contents/Resources/brief.schema.json'}
if any(p.is_symlink() for p in app.rglob('*')) or {p.relative_to(app).as_posix() for p in app.rglob('*') if p.is_file()} != expected:
    raise SystemExit("Unexpected release resources")
PY
codesign --force --sign - "$app"
codesign --verify --deep --strict "$app"
if [[ -e ThreadCue.app ]]; then
  [[ ! -L ThreadCue.app && "$(plutil -extract CFBundleIdentifier raw ThreadCue.app/Contents/Info.plist)" == local.threadcue.codex ]] || exit 1
  mv ThreadCue.app "$old"
fi
mv "$app" ThreadCue.app
