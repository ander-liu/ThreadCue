#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
version=$(plutil -extract CFBundleShortVersionString raw ThreadCue.app/Contents/Info.plist)
[[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]
archive="ThreadCue-$version-macOS-arm64.zip"
source="ThreadCue-$version-source.zip"
test "$(lipo -archs ThreadCue.app/Contents/MacOS/ThreadCue)" = arm64
codesign --verify --deep --strict ThreadCue.app
mkdir -p .build/release
stage=$(mktemp -d "$PWD/.build/release-check.XXXXXXXX")
trap 'rm -rf -- "$stage"' EXIT
# Include only the signed bundle's expected files. Omit macOS extended attributes.
python3 - "$stage/$archive" <<'PY'
from pathlib import Path
import stat, sys, zipfile
app = Path('ThreadCue.app')
expected = {'Info.plist', 'MacOS/ThreadCue', 'Resources/ThreadCue.icns',
            'Resources/remote.py', 'Resources/brief.schema.json', '_CodeSignature/CodeResources'}
paths = list(app.rglob('*'))
if any(p.is_symlink() for p in paths) or {str(p.relative_to(app/'Contents')) for p in paths if p.is_file()} != expected:
    raise SystemExit('Unexpected application contents')
with zipfile.ZipFile(sys.argv[1], 'w') as z:
    for path in sorted([app/'Contents'/name for name in expected] + [Path('LICENSE')]):
        info = zipfile.ZipInfo(str(path))
        info.create_system = 3
        info.external_attr = (stat.S_IFREG | (0o755 if path.name == 'ThreadCue' else 0o644)) << 16
        z.writestr(info, path.read_bytes(), compress_type=zipfile.ZIP_DEFLATED)
PY
unzip -q "$stage/$archive" -d "$stage"
codesign --verify --deep --strict "$stage/ThreadCue.app"
test -x "$stage/ThreadCue.app/Contents/MacOS/ThreadCue"
unzip -tq "$source"
cp "$stage/$archive" "$source" .build/release/
cd .build/release
shasum -a 256 "$archive" "$source" > SHA256SUMS
shasum -a 256 -c SHA256SUMS
