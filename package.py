"""Create a source-only archive from enumerated regular files."""
from pathlib import Path
import plistlib
import re
import stat
from zipfile import ZipFile, ZipInfo, ZIP_DEFLATED

root = Path(__file__).resolve().parent
manifest = (
    '.gitignore', 'Icon.swift', 'Info.plist', 'README.md', 'README_zh.md', 'LICENSE', 'PRIVACY.md', 'SECURITY.md',
    'RELEASE.md', 'release.sh',
    'Assets/Artwork.swift', 'Assets/render.sh', 'Assets/cover.png', 'Assets/cover_en.png', 'Assets/logo.png',
    'Sources/Brand.swift', 'Sources/Brief.swift', 'Sources/Card.swift', 'Sources/ChildOutput.swift',
    'Sources/Desktop.swift', 'Sources/Remote.swift', 'Sources/Session.swift', 'Sources/main.swift',
    'Tests/BriefTests.swift', 'Tests/Layout.swift', 'Tests/RemoteTests.py', 'Tests/SessionTests.swift',
    'brief.schema.json', 'build.sh', 'remote.py', 'test.sh', 'package.py',
)
version = plistlib.loads((root / 'Info.plist').read_bytes())['CFBundleShortVersionString']
if not re.fullmatch(r'[0-9]+(?:\.[0-9]+){2}', version):
    raise ValueError("Invalid version")
name = 'ThreadCue-' + version
archive = root / (name + '-source.zip')
if archive.is_symlink():
    raise ValueError('Unexpected archive link')
files = {}
for item in manifest:
    file = root / item
    if not file.is_file() or file.resolve() != file or file.stat().st_size > 1_000_000:
        raise ValueError(f'Unexpected source file: {item}')
    files[item] = file.read_bytes()
with ZipFile(archive, 'w') as z:
    for item, contents in files.items():
        info = ZipInfo(name + '/' + item)
        info.create_system = 3
        info.external_attr = (stat.S_IFREG | (0o755 if item.endswith('.sh') else 0o644)) << 16
        z.writestr(info, contents, compress_type=ZIP_DEFLATED)
print(archive.name, len(files), 'files')
