"""Check native dependencies in the distribution, including packaged Python extensions."""
import pathlib
import re
import subprocess
import sys

root = pathlib.Path(sys.argv[1])
count = 0
for binary in root.rglob('*'):
    if not binary.is_file():
        continue
    if (binary.suffix not in ('.dylib', '.so') and binary.parent.name != 'MacOS'
            and binary.name not in ('python3.13', 'codex')):
        continue
    info = subprocess.check_output(['otool', '-arch', 'arm64', '-l', str(binary)], text=True)
    minimum = re.search(r'\bminos\s+([0-9.]+)', info)
    if not minimum or tuple(map(int, minimum[1].split('.')[:2])) > (14, 0):
        raise SystemExit(f'Unsupported macOS requirement in {binary.name}')
    # A library's own install name (LC_ID_DYLIB) is not a dependency.
    for cmd in info.split("Load command "):
        if not re.search(r'cmd LC_(?:LOAD|LOAD_WEAK|REEXPORT|LOAD_UPWARD)_DYLIB\b', cmd):
            continue
        lib = re.search(r'\bname (.+?) \(offset', cmd)[1]
        if lib.startswith('@loader_path/') and not (binary.parent / lib[len('@loader_path/'):]).is_file():
            raise SystemExit(f'Missing bundled dependency in {binary.name}: {lib}')
        if lib.startswith('/') and not lib.startswith(('/System/Library/', '/usr/lib/')):
            raise SystemExit(f'External runtime dependency in {binary.name}: {lib}')
    count += 1
if count < 7:
    raise SystemExit('Missing native runtime files')
print(f'{count} arm64 binaries checked, macOS deployment target <= 14.0')
