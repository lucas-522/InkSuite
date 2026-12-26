"""Windows x64 build. All large downloads are pinned in the two SHA-256 manifests."""
from pathlib import Path
import hashlib
import json
import os
import shutil
import subprocess
import sys
import tarfile
import tempfile
import zipfile

ROOT = Path(__file__).resolve().parents[1]
WIN = ROOT / 'windows'
BUILD = ROOT / '.build' / 'win'
CACHE = BUILD / 'downloads'
DIST = ROOT / 'dist'
APP = DIST / 'InkSuite-Windows-x64'
VERSION = (WIN / 'VERSION').read_text().strip()
NAME = f'InkSuite-{VERSION}-x64'
GUIDE = f'InkSuite-{VERSION}-Windows-Guide-zh-CN.html'
CSC = Path(os.environ['WINDIR']) / 'Microsoft.NET/Framework64/v4.0.30319/csc.exe'
INK = Path(os.environ.get('CommonProgramW6432', r'C:\Program Files\Common Files')) / 'microsoft shared/ink/Microsoft.Ink.dll'
PY = BUILD / 'python/python.exe'
TEST = BUILD / 'test'
FLAGS = ['-I', '-B', '-X', 'utf8']
SIGN = sys.argv[2] if len(sys.argv) > 2 else ''
os.chdir(ROOT)


def run(*args, cwd=ROOT, **kwargs):
    return subprocess.run(list(map(str, args)), cwd=cwd, check=True, **kwargs)


def digest(path):
    with path.open('rb') as f:
        return hashlib.file_digest(f, 'sha256').hexdigest()


def copy(source, target):
    target.parent.mkdir(exist_ok=True, parents=True)
    shutil.copy2(source, target)


def checked():
    for manifest, folder in [(WIN / 'dependencies.sha256', CACHE), (ROOT / 'scripts/model.sha256', ROOT / '.build/model')]:
        for line in manifest.read_text().splitlines():
            sha, url = line.split()
            name = url.rsplit('/', 1)[-1]
            if folder == CACHE and name in ('LICENSE', 'NOTICE'):
                name = 'codex.' + name
            path = folder / name
            if not path.is_file() or digest(path) != sha:
                raise ValueError(f'Bad SHA-256, rerun Setup: {name}')
            yield path


def extract_runtime(paths, base):
    # Build from pinned archives. Never ship arbitrary files next to extracted tools.
    shipping = base != BUILD
    res = base / 'resources' if shipping else base
    for path in paths:
        if path.name.startswith('python-') and shipping:
            with zipfile.ZipFile(path) as z:
                z.extractall(res / 'python')
            (res / 'python/python313._pth').write_text('python313.zip\n.\n../py\n..\n../tutor\n', encoding='ascii')
        elif path.suffix == '.whl':
            with zipfile.ZipFile(path) as z:
                for name in z.namelist():
                    if shipping and (name.endswith('.pyc') or
                        set(name.split('/')) & {'tests', 'test', '__pycache__', 'transformers', 'tools'}):
                        continue
                    z.extract(name, res / 'py')
        elif path.suffix == '.nupkg':
            with zipfile.ZipFile(path) as z:
                for member in ['lib/net462/Microsoft.Web.WebView2.Core.dll',
                               'lib/net462/Microsoft.Web.WebView2.WinForms.dll',
                               'runtimes/win-x64/native/WebView2Loader.dll', 'LICENSE.txt', 'NOTICE.txt']:
                    folder = BUILD / 'webview'
                    if shipping:
                        folder = base if member.endswith('.dll') else base / 'licenses/WebView2'
                    target = folder / Path(member).name
                    target.parent.mkdir(exist_ok=True, parents=True)
                    target.write_bytes(z.read(member))
        elif path.name.startswith('nsis-'):
            with zipfile.ZipFile(path) as z:
                if shipping:
                    (base / 'licenses').mkdir(exist_ok=True, parents=True)
                    (base / 'licenses/NSIS.txt').write_bytes(z.read('nsis-3.13/COPYING'))
                else:
                    z.extractall(BUILD)
        elif path.name.startswith('codex-'):
            with tarfile.open(path) as tar:
                prefix = 'package/vendor/x86_64-pc-windows-msvc/'
                for name in ['bin/codex.exe', 'codex-resources/codex-command-runner.exe',
                             'codex-resources/codex-windows-sandbox-setup.exe', 'codex-package.json']:
                    dest = res / ('tutor/codex' if shipping else 'codex') / name
                    dest.parent.mkdir(exist_ok=True, parents=True)
                    with tar.extractfile(prefix + name) as src, dest.open('wb') as output:
                        shutil.copyfileobj(src, output)


def setup():
    extract_runtime(checked(), BUILD)
    if not CSC.exists() or not INK.exists():
        raise FileNotFoundError('Build host needs .NET Framework 4.8 and Microsoft.Ink')
    run(PY, *FLAGS, '-c', 'import numpy,PIL,onnxruntime,ssl; print(numpy.__version__,PIL.__version__,onnxruntime.__version__);assert ssl.create_default_context().get_ca_certs()')
    run(BUILD / 'codex/bin/codex.exe', '--version')
    print('Windows dependencies verified.')


def prepare_ui(target):
    src = ROOT / 'apps/InkTeX/src/ui'
    target.mkdir(parents=True, exist_ok=True)
    for path in src.iterdir():
        if path.suffix not in ('.css', '.js', '.html'):
            continue
        body = path.read_text()
        # Translate display strings only. Windows key dispatch lives in editor-win.js.
        for old, new in [('⌘⇧', 'Ctrl+Shift+'), ('⇧⌘', 'Ctrl+Shift+'), ('⌘↵', 'Ctrl+Enter'),
                         ('⌘', 'Ctrl+'), ('按住 Option', '按住 Alt'), ('和 WebKit', '和 WebView2'),
                         ('-apple-system', '"Segoe UI"'), ('PingFang SC', 'Microsoft YaHei UI'),
                         ('Songti SC', 'SimSun'), ('M6 按键速查', '板键映射示例'),
                         ('>M6</button>', '>数位笔</button>'),
                         ('按 M6 第四排左键或 ', '按 '), (' 或 M6 左上键恢复', ' 恢复'),
                         ('按 M6 最右下键或 ', '按 F10 或 '), ('第三排左键加入作业', '按 Ctrl+Enter 加入作业'),
                         ('回车或第三排左键确认', '回车确认'), ('圆环的 Ctrl+=', 'Ctrl+='),
                         ('圆环朝上，按实际位置从上往下看。',
                          '以高漫 M6 为例。其他型号按需选用即可，也可在驱动中绑定 Ctrl+Z、Ctrl+Y、Ctrl+Enter、Ctrl+B 和 Ctrl+S。')]:
            body = body.replace(old, new)
        if path.name == 'index.html':
            assert '<script src="katex/' in body
            body = body.replace('</head>', '<link rel="stylesheet" href="editor-win.css"></head>')
            body = body.replace('<script src="katex/', '<script src="bridge-win.js"></script><script src="editor-win.js"></script><script src="katex/', 1)
        if path.name == 'print.html':
            body = body.replace('</head>', '<link rel="stylesheet" href="print-win.css"><script defer src="print-win.js"></script></head>')
        (target / path.name).write_text(body, newline='\n')
    for path in (WIN / 'ui').iterdir():
        if path.suffix in ('.js', '.css', '.html'):
            copy(path, target / path.name)
    katex = ROOT / 'node_modules/katex'
    for name in ('katex.min.css', 'katex.min.js'):
        copy(katex / 'dist' / name, target / 'katex' / name)
    for font in (katex / 'dist/fonts').glob('KaTeX_*'):
        if font.suffix in ('.woff', '.woff2', '.ttf'):
            copy(font, target / 'katex/fonts' / font.name)
    copy(katex / 'LICENSE', target / 'katex/LICENSE')


def assembly(name):
    info = BUILD / (name + '.version.cs')
    info.write_text('using System.Reflection;\n' + '\n'.join(
        f'[assembly: Assembly{k}("{v}")]' for k, v in {
            'Title': name, 'Product': 'InkSuite', 'Description': name + ' for Windows',
            'Company': 'lucas-522', 'Copyright': 'Copyright © 2026 lucas-522',
            'InformationalVersion': VERSION, 'Version': '1.0.0.8', 'FileVersion': '1.0.0.8'
        }.items()))
    return info


def compile_host(dest, test=False):
    from PIL import Image
    flags = ['/nologo', '/platform:x64', '/optimize+', '/codepage:65001',
             '/win32manifest:' + str(WIN / 'InkSuite.manifest')]
    refs = ['/r:' + str(x) for x in [INK, 'System.Web.Extensions.dll', 'System.Security.dll',
        dest / 'Microsoft.Web.WebView2.Core.dll', dest / 'Microsoft.Web.WebView2.WinForms.dll']]
    if test:
        run(CSC, *flags, *refs, '/t:exe', '/d:TEST', '/main:InkSuite.Smoke', '/out:' + str(dest / 'Smoke.exe'),
            assembly('Smoke'), *sorted((WIN / 'host').glob('*.cs')), *sorted((WIN / 'tests').glob('*.cs')))
        copy(WIN / 'InkTeX.exe.config', dest / 'Smoke.exe.config')
        return
    for name in ['InkTeX', 'InkBoard', 'InkTutor']:
        ico = BUILD / (name + '.ico')
        with Image.open(ROOT / 'docs/icons' / (name + '.png')) as img:
            img.save(ico, sizes=[(n, n) for n in (16, 24, 32, 48, 64, 128, 256)])
        files = [*refs, *sorted((WIN / 'host').glob('*.cs'))] if name == 'InkTeX' else [
            '/d:' + ('BOARD' if name == 'InkBoard' else 'TUTOR'), WIN / 'Launcher.cs']
        exe = dest / (name + '.exe')
        run(CSC, *flags, '/t:winexe', '/out:' + str(exe), '/win32icon:' + str(ico), assembly(name), *files)
        if SIGN:
            sign(exe)
    copy(WIN / 'InkTeX.exe.config', dest / 'InkTeX.exe.config')


def sign(path):
    import re
    if not re.fullmatch('[a-fA-F0-9]{40}', SIGN):
        raise ValueError('Expected certificate thumbprint from CurrentUser/My')
    run('signtool.exe', 'sign', '/sha1', SIGN, '/fd', 'SHA256', '/tr', 'http://timestamp.digicert.com', '/td', 'SHA256', path)
    run('signtool.exe', 'verify', '/pa', '/all', path)


def build(dest=APP):
    print('Building', VERSION, flush=True)
    res = dest / 'resources'
    legal = dest / 'licenses'
    manifest = list(checked())
    extract_runtime(manifest, dest)
    copy(ROOT / 'LICENSE', dest / 'LICENSE.txt')
    copy(ROOT / 'packaging/Ratatui.LICENSE', legal / 'Ratatui.LICENSE')
    for name in ['codex.NOTICE', 'codex.LICENSE']:
        copy(CACHE / name, legal / name)
    for path in manifest:
        if path.parent.name == 'model':
            copy(path, res / 'model' / path.name)
    for name in ('anchors', 'bias', 'export', 'limits', 'limittext', 'mixed', 'recognize', 'rows'):
        copy(ROOT / 'apps/InkTeX/src' / (name + '.py'), res / (name + '.py'))
    for name in ['ai_worker.py', 'answer_text.py', 'bridge.py', 'history.py', 'notice_log.py', 'observe.py',
                 'antigravity_cli.py', 'chat_payload.py', 'ink_mcp.py', 'stream_result.py', 'win_pipe.py']:
        copy(ROOT / 'apps/InkTutor' / name, res / 'tutor' / name)
    copy(WIN / 'worker.py', res / 'worker.py')
    copy(WIN / 'runtime_check.py', res / 'runtime_check.py')
    for filename in ['README.txt', 'THIRD-PARTY.txt']:
        copy(WIN / filename, dest / filename)
    prepare_ui(dest / 'ui')
    run('node.exe', WIN / 'guide.mjs', dest / 'ui/guide.html')
    compile_host(dest)
    (dest / 'VERSION').write_text(VERSION + '\n')
    bill_of_materials(dest)
    run(res / 'python/python.exe', *FLAGS, res / 'runtime_check.py')
    print('Built', dest, flush=True)


def tests():
    src = ROOT / 'apps/InkTeX'
    (src / 'work').mkdir(exist_ok=True)
    run('node.exe', '--test', *sorted((src / 'test').glob('*.test.js')), cwd=src)
    run('node.exe', 'test/doc.js', cwd=src)
    run(PY, *FLAGS, '-m', 'unittest', 'discover', '-s', 'test', '-p', 'test_*.py', cwd=src)
    for item in ('export_test.py', 'symbol_preference.py', 'ink.py'):
        run(PY, *FLAGS, 'test/' + item, cwd=src)
    run(PY, *FLAGS, '-m', 'unittest', 'discover', '-s', ROOT / 'apps/InkTutor')
    for path in sorted((WIN / 'ui').glob('*.js')):
        run('node.exe', '--check', path)


def check_bridge(dest, out):
    # Process exactly the two pending requests produced by the isolated C# smoke app.
    if out.parent.resolve() != TEST.resolve() or not (out / 'Smoke.exe').is_file():
        raise ValueError('Expected an isolated smoke profile')
    res = dest / 'resources'
    env = dict(os.environ, LOCALAPPDATA=str(out))

    def bridge(*args, body=''):
        reply = run(res / 'python/python.exe', *FLAGS, res / 'tutor/bridge.py', *args,
                    input=body.encode(), stdout=subprocess.PIPE, env=env, timeout=15)
        return reply.stdout.decode().strip()

    pending = json.loads(bridge('check', '0'))
    assert len(pending) == 2 and pending[0]['type'] == 'look'
    assert pending[1]['text'] == '为什么要换元？'
    look, question = [request['id'] for request in pending]
    assert bridge('ok', look) == 'updated'
    assert bridge('send', '换元法', question, body='检查积分上下限。') == 'updated'
    assert json.loads(bridge('check', '0')) == []
    data = out / 'InkSuite/Tutor'
    items = json.loads((data / 'notes.json').read_text())['items']
    assert items[-2]['request_id'] == look and items[-1]['body'] == '检查积分上下限。'
    assert (data / 'questions' / (question + '.answered')).exists()
    assert not (data / 'reviews' / (look + '.png')).exists()
    bridge('stop')
    assert not (data / 'pulse').exists()
    print('PASS packaged local tutor bridge: check, acknowledge, reply, history, stop', flush=True)


def smoke(dest=APP):
    from datetime import datetime
    if not (dest / 'InkTeX.exe').exists():
        raise FileNotFoundError('Run Build first')
    TEST.mkdir(exist_ok=True)
    out = Path(tempfile.mkdtemp(prefix='验收 ' + datetime.now().strftime('%H%M%S-'), dir=TEST))
    (BUILD / 'last-smoke.txt').write_text(str(out))
    for path in dest.glob('*.dll'):
        copy(path, out / path.name)
    compile_host(out, test=True)
    env = dict(os.environ, INK_TEST_APP=str(dest))
    print('Smoke output', out, flush=True)
    run(dest / 'InkTeX.exe', '--check', timeout=12)
    run(dest / 'resources/tutor/codex/bin/codex.exe', '--version', timeout=15)
    run(out / 'Smoke.exe', ROOT, env=env, timeout=220)
    check_bridge(dest, out)
    for filename in ('sample.pdf', 'long.pdf'):
        path = out / filename
        print(filename, path.stat().st_size, 'bytes', flush=True)
        if shutil.which('pdfinfo'):
            info = run('pdfinfo.exe', path, stdout=subprocess.PIPE).stdout
            assert b'(A4)' in info, 'Expected A4 page size'
            print('PASS A4 page dimensions', filename, flush=True)
        if shutil.which('pdftotext'):
            data = run('pdftotext.exe', '-enc', 'UTF-8', path, '-', stdout=subprocess.PIPE).stdout.decode()
            assert '导数与切线' in data and '切线的斜率' in data
            (out / (filename + '.txt')).write_text(data)
        if shutil.which('pdftoppm'):
            run('pdftoppm.exe', '-f', '1', '-singlefile', '-scale-to', '1080', '-png', path, out / filename[:-4])


def main(task):
    if task in ('Setup', 'Release'):
        setup()
    if task in ('Test', 'Release'):
        tests()
    if task == 'Build':
        build()
    if task == 'Smoke':
        smoke()
    if task in ('Package', 'Release'):
        # A local run folder can contain files added after a previous build.
        # A release always starts empty and only the tested stage is distributed.
        DIST.mkdir(exist_ok=True)
        with tempfile.TemporaryDirectory(prefix='release-', dir=BUILD) as tmp:
            stage = Path(tmp) / 'InkSuite'
            build(stage)
            if task == 'Release':
                smoke(stage)
            package(stage)
            shutil.copytree(stage, APP, dirs_exist_ok=True)
    if task in ('Verify', 'Release'):
        verify()


def bill_of_materials(dest):
    entries = []
    for line in (WIN / 'dependencies.sha256').read_text().splitlines():
        sha, url = line.split()
        entries.append({'file': url.rsplit('/', 1)[1], 'source': url, 'sha256': sha})
    for line in (ROOT / 'scripts/model.sha256').read_text().splitlines():
        sha, name = line.split()
        entries.append({'file': 'model/' + name, 'sha256': sha, 'source':
            'https://huggingface.co/wei2hu0/screen2tex-student-104m/resolve/3319cbf24023f005d076999c6cc39e9e6ab71a3a/' + name})
    katex = json.loads((ROOT / 'package-lock.json').read_text())['packages']['node_modules/katex']
    entries.append({'file': 'katex', 'source': katex['resolved'], 'integrity': katex['integrity']})
    (dest / 'dependencies.json').write_text(json.dumps({'version': VERSION, 'dependencies': entries}, indent=2)+'\n', newline='\n')
    paths = sorted(f for f in dest.rglob('*') if f.is_file() and f.name != 'FILES.sha256')
    (dest / 'FILES.sha256').write_text(''.join(f'{digest(p)}  {p.relative_to(dest).as_posix()}\n' for p in paths), newline='\n')


def nsis_include(paths):
    # Exact names only. Never recursively delete the installation directory.
    dirs = set()
    lines = ['!macro RemoveOwned base', '  ${If} "${base}" != ""']
    for p in paths + [Path('Uninstall.exe'), Path('.inksuite-install')]:
        if p.is_absolute() or '..' in p.parts or any(c in str(p) for c in '$"\r\n'):
            raise ValueError(p)
        lines.append('    Delete "${base}\\' + str(p) + '"')
        dirs.update(p.parents)
    for p in sorted(dirs, key=lambda d: (-len(d.parts), str(d))):
        if p.parts:
            lines.append('    RMDir "${base}\\' + str(p) + '"')
    lines.extend(['    RMDir "${base}"', '  ${EndIf}', '!macroend'])
    (BUILD / 'payload.nsh').write_text('\n'.join(lines) + '\n', encoding='utf-8-sig')


def package(dest=APP):
    paths = sorted(p.relative_to(dest) for p in dest.rglob('*') if p.is_file())
    nsis_include(paths)
    notice = (dest / 'THIRD-PARTY.txt').read_text() + '\n\n' + (dest / 'LICENSE.txt').read_text()
    (BUILD / 'notice.txt').write_text(notice, encoding='utf-16')
    total = sum((dest / p).stat().st_size for p in paths)
    setup = DIST / (NAME + '-Setup.exe')
    archive = DIST / (NAME + '-Portable.zip')
    print('Creating installer', setup.name, flush=True)
    run(BUILD / 'nsis-3.13/makensis.exe', '/V2', '/INPUTCHARSET', 'UTF8',
        '/DBUILD=' + str(BUILD), '/DOUTPUT=' + str(setup), '/DPAYLOAD=' + str(dest),
        '/DVERSION=' + VERSION, '/DSIZE_KB=' + str(total//1024),
        *(['/DSIGN_CERT=' + SIGN] if SIGN else []), WIN / 'installer.nsi')
    if SIGN:
        sign(setup)
    print('Creating ZIP', archive.name, flush=True)
    with zipfile.ZipFile(archive, 'w', compression=zipfile.ZIP_DEFLATED, compresslevel=6) as z:
        for path in paths:
            z.write(dest / path, 'InkSuite/' + path.as_posix())
    copy(dest / 'ui/guide.html', DIST / GUIDE)
    (DIST / 'SHA256SUMS-Windows.txt').write_text(
        ''.join(digest(p) + '  ' + p.name + '\n' for p in (setup, archive, DIST / GUIDE)), newline='\n')
    print('Installer and zip complete.', flush=True)


def verify():
    sums = (DIST / 'SHA256SUMS-Windows.txt').read_text().splitlines()
    deliverables = {NAME + '-Setup.exe', NAME + '-Portable.zip', GUIDE}
    if len(sums) != len(deliverables) or {line.split()[-1] for line in sums} != deliverables:
        raise ValueError('Incomplete Windows release')
    for line in sums:
        sha, name = line.split()
        assert name in deliverables
        assert digest(DIST / name) == sha, name
        print('OK', name, sha)
    with zipfile.ZipFile(DIST / (NAME + '-Portable.zip')) as z:
        assert z.testzip() is None
        assert z.read('InkSuite/ui/guide.html') == (DIST / GUIDE).read_bytes()
        items = set(z.namelist())
        assert len(items) == len(z.infolist())
        assert all(name.startswith('InkSuite/') and '..' not in name.split('/') for name in items)
        manifest = z.read('InkSuite/FILES.sha256').decode().splitlines()
        expected = set(['InkSuite/FILES.sha256'])
        for line in manifest:
            sha, name = line.split('  ', 1)
            expected.add('InkSuite/' + name)
            with z.open('InkSuite/' + name) as f:
                assert hashlib.file_digest(f, 'sha256').hexdigest() == sha, name
        assert expected == items
        for bad in ('draft.json','scratch.json','notes.json','auth.json','settings.json','.env','Smoke.exe',
                    'LocalBridge.json','session.json','activity.json','lessons.json','candidate.json','pulse','agy.exe'):
            assert all(Path(name).name != bad for name in items)
        assert all('InkSuite/' + file in items for file in ['InkTeX.exe', 'InkBoard.exe', 'InkTutor.exe',
            'resources/model/LICENSE', 'ui/katex/LICENSE','licenses/codex.LICENSE','README.txt','THIRD-PARTY.txt',
            'resources/tutor/ink_mcp.py','resources/tutor/win_pipe.py','resources/tutor/stream_result.py',
            'resources/tutor/chat_payload.py','resources/tutor/antigravity_cli.py'])
        print('Verified',len(items),'package entries; no personal data files.')


if __name__ == '__main__':
    main(sys.argv[1])
