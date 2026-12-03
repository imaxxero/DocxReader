"""Exercise the debug Plugins Admin UI in a disposable portable profile."""
import argparse
import ctypes as C
from ctypes import wintypes as W
from hashlib import sha256
from http.server import BaseHTTPRequestHandler, HTTPServer
import json
from pathlib import Path
import shutil
import subprocess as sp
import sys
import tempfile
import threading
import time
from uuid import uuid4
from zipfile import ZipFile
parser = argparse.ArgumentParser(description=__doc__)
for name in ('work', 'portable', 'debug', 'updater', 'seed', 'catalog', 'zip'):
    parser.add_argument('--' + name, type=Path, required=True)
parser.add_argument('--desktop')
args = parser.parse_args()
if not __debug__:
    raise RuntimeError('Run with Python assertions enabled')
pack = args.zip.resolve()
U = C.WinDLL('user32', use_last_error=True)
U.CreateDesktopW.argtypes = [W.LPCWSTR, W.LPCWSTR, C.c_void_p, W.DWORD, W.DWORD, C.c_void_p]
U.CreateDesktopW.restype = W.HANDLE
U.CloseDesktop.argtypes = [W.HANDLE]
if not args.desktop:
    desktop = 'DocxAdmin' + uuid4().hex
    handle = U.CreateDesktopW(desktop, None, None, 0, 511, None)
    if not handle:
        raise C.WinError(C.get_last_error())
    startup = sp.STARTUPINFO()
    startup.lpDesktop = desktop
    try:
        sys.exit(sp.run([sys.executable, '-u', __file__, *sys.argv[1:], '--desktop', desktop], startupinfo=startup).returncode)
    finally:
        U.CloseDesktop(handle)
U.OpenDesktopW.argtypes = [W.LPCWSTR, W.DWORD, W.BOOL, W.DWORD]
U.OpenDesktopW.restype = W.HANDLE
U.SetThreadDesktop.argtypes = [W.HANDLE]
private = U.OpenDesktopW(args.desktop, 0, False, 511)
if not private or not U.SetThreadDesktop(private):
    raise C.WinError(C.get_last_error())
base = Path(tempfile.mkdtemp(prefix='admin-', dir=args.work.resolve()))
portable = base / 'portable'
portable.mkdir()
src = args.portable
for name in ('langs.model.xml', 'stylers.model.xml'):
    shutil.copyfile(src / name, portable / name)
for name in ('doLocalConf.xml', 'disableNppAutoUpdate.xml'):
    (portable / name).touch()
# WinGUp supplies the executable path when restarting, without the initial
# -multiInst argument. Keep that restart in this disposable installation.
(portable / 'config.xml').write_text(
    '<NotepadPlus><GUIConfigs><GUIConfig name="multiInst" setting="2" />'
    '<GUIConfig name="RememberLastSession">no</GUIConfig></GUIConfigs></NotepadPlus>',
    encoding='utf-8',
)
shutil.copytree(src / 'updater', portable / 'updater')
exe = portable / 'notepad++.exe'
shutil.copyfile(args.debug, exe)
shutil.copyfile(args.updater, portable / 'updater/GUP.exe')
conf = portable / 'plugins/Config'
conf.mkdir(parents=True)
shutil.copyfile(src / 'plugins/Config/nppPluginList.dll', conf / 'nppPluginList.dll')
cat = json.loads(args.catalog.read_text(encoding='utf-8-sig'))
item, = [entry for entry in cat['npp-plugins'] if entry['folder-name'] == 'DocxReader']
blob = pack.read_bytes()
assert sha256(blob).hexdigest() == item['id']
with ZipFile(pack) as archive:
    expected = sha256(archive.read('DocxReader.dll')).hexdigest()

class Handler(BaseHTTPRequestHandler):

    def do_GET(self):
        if self.path != '/' + pack.name:
            return self.send_error(404)
        self.send_response(200)
        self.send_header('Content-Length', str(len(blob)))
        self.end_headers()
        self.wfile.write(blob)
server = HTTPServer(('127.0.0.1', 0), Handler)
threading.Thread(target=server.serve_forever, daemon=True).start()
item['repository'] = f'http://127.0.0.1:{server.server_port}/{pack.name}'
(conf / 'nppPluginList.json').write_text(json.dumps(cat), encoding='utf-8')
CB = C.WINFUNCTYPE(W.BOOL, W.HWND, W.LPARAM)
U.GetSubMenu.argtypes = [W.HMENU, C.c_int]
U.GetSubMenu.restype = W.HMENU
U.GetMenu.argtypes = [W.HWND]
U.GetMenu.restype = W.HMENU
U.GetMenuItemCount.argtypes = [W.HMENU]
U.GetMenuItemID.argtypes = [W.HMENU, C.c_int]
U.GetMenuItemID.restype = W.UINT
U.GetMenuStringW.argtypes = [W.HMENU, W.UINT, W.LPWSTR, C.c_int, W.UINT]
U.PostMessageW.argtypes = [W.HWND, W.UINT, W.WPARAM, W.LPARAM]
U.SendMessageW.argtypes = [W.HWND, W.UINT, W.WPARAM, W.LPARAM]
U.SendMessageW.restype = W.LPARAM
U.EnumChildWindows.argtypes = [W.HWND, CB, W.LPARAM]
U.EnumWindows.argtypes = [CB, W.LPARAM]
U.GetClassNameW.argtypes = [W.HWND, W.LPWSTR, C.c_int]
U.GetWindowTextW.argtypes = [W.HWND, W.LPWSTR, C.c_int]
U.IsWindowVisible.argtypes = [W.HWND]
U.GetDlgCtrlID.argtypes = [W.HWND]
U.GetDlgItem.argtypes = [W.HWND, C.c_int]
U.GetDlgItem.restype = W.HWND
# WinGUp can restart the disposable process on the default desktop. Filter by executable path.
default = U.OpenDesktopW('Default', 0, False, 65)
U.EnumDesktopWindows.argtypes = [W.HANDLE, CB, W.LPARAM]
K = C.WinDLL('kernel32', use_last_error=True)
K.OpenProcess.argtypes = [W.DWORD, W.BOOL, W.DWORD]
K.OpenProcess.restype = W.HANDLE
K.QueryFullProcessImageNameW.argtypes = [W.HANDLE, W.DWORD, W.LPWSTR, C.POINTER(W.DWORD)]
K.CloseHandle.argtypes = [W.HANDLE]

def owned(w):
    pid = W.DWORD()
    U.GetWindowThreadProcessId(W.HWND(w), C.byref(pid))
    h = K.OpenProcess(4096, False, pid)
    if not h:
        return False
    try:
        n = W.DWORD(32768)
        buf = C.create_unicode_buffer(n.value)
        return bool(K.QueryFullProcessImageNameW(h, 0, buf, C.byref(n))) and Path(buf.value) in (exe, portable / 'updater/GUP.exe')
    finally:
        K.CloseHandle(h)

def windows(parent=None):
    out = []
    cb = CB(lambda w, _: out.append(w) or True)
    if parent:
        U.EnumChildWindows(parent, cb, 0)
    else:
        U.EnumDesktopWindows(private, cb, 0)
        if default:
            U.EnumDesktopWindows(default, cb, 0)
        out = [w for w in set(out) if owned(w)]
    return [w for w in out if U.IsWindowVisible(w)]

def label(w, cls=False):
    buf = C.create_unicode_buffer(512)
    (U.GetClassNameW if cls else U.GetWindowTextW)(w, buf, 512)
    return buf.value

def status():
    return [(label(w, True), label(w)) for w in windows()]

def wait(f, what, secs=30):
    end = time.monotonic() + secs
    while time.monotonic() < end:
        x = f()
        if x:
            return x
        time.sleep(0.15)
    raise RuntimeError(f'{what}: {status()}')

def message(w, m, l=0, r=0):
    return U.SendMessageW(w, m, l, r)

def main():
    return next((w for w in windows() if label(w, True) == 'Notepad++'), None)

def menu(h):
    for i in range(U.GetMenuItemCount(h)):
        name = C.create_unicode_buffer(256)
        U.GetMenuStringW(h, i, name, 256, 1024)
        if 'Plugins Admin' in name.value:
            return U.GetMenuItemID(h, i)
        sub = U.GetSubMenu(h, i)
        if sub:
            found = menu(sub)
            if found:
                return found

def admin():
    w = wait(main, 'host')
    mid = wait(lambda: menu(U.GetMenu(w)), 'admin menu')
    U.PostMessageW(w, 273, mid, 0)
    return wait(lambda: next((h for h in windows() if U.GetDlgItem(h, 5502)), None), 'admin dialog')

def control(d, cls):
    return next((w for w in windows(d) if label(w, True) == cls), None)

def search(d):
    text = C.create_unicode_buffer('DocxReader')
    message(U.GetDlgItem(d, 5502), 12, 0, C.addressof(text))
    time.sleep(0.4)

def select(tabs, tab):
    active = message(tabs, 4875)
    assert 0 <= active <= 4
    for _ in range(abs(active - tab)):
        message(tabs, 256, 39 if active < tab else 37)
        time.sleep(0.25)
    assert message(tabs, 4875) == tab

def apply(action, tab):
    d = admin()
    tabs = control(d, 'SysTabControl32')
    if not tabs:
        raise RuntimeError('missing tab control')
    select(tabs, tab)
    search(d)
    lis = control(d, 'SysListView32')
    if not lis:
        raise RuntimeError('missing list')
    idx = message(lis, 4108, -1, 2)
    details = C.create_unicode_buffer(4096)
    message(U.GetDlgItem(d, 5507), 13, 4096, C.addressof(details))
    print(action, 'tab', message(tabs, 4875), 'list', message(lis, 4100), 'index', idx, details.value[:170], flush=True)
    if idx & 0xFFFFFFFF == 0xFFFFFFFF or not ('DocxReader' in details.value or 'Open local Word DOCX' in details.value):
        raise RuntimeError('wrong selection')
    message(lis, 256, 32)
    message(lis, 257, 32)
    checks = [i for i in range(message(lis, 4100)) if message(lis, 4140, i, 0xF000) & 0xF000 == 0x2000]
    assert checks == [idx], checks
    button = U.GetDlgItem(d, {'Install': 5503, 'Update': 5504, 'Remove': 5505}[action])
    assert button and U.IsWindowEnabled(W.HWND(button))
    U.PostMessageW(button, 245, 0, 0)
    messagebox = wait(lambda: next((w for w in windows() if label(w) == 'Notepad++ is about to exit' and U.GetDlgItem(w, 6)), None), 'confirmation')
    U.PostMessageW(U.GetDlgItem(messagebox, 6), 245, 0, 0)
actual = portable / 'plugins/DocxReader/DocxReader.dll'

def correct():
    return actual.is_file() and sha256(actual.read_bytes()).hexdigest() == expected

def launch():
    startup = sp.STARTUPINFO()
    startup.lpDesktop = args.desktop
    sp.Popen([str(exe), '-multiInst', '-nosession'], cwd=portable, startupinfo=startup)
    wait(main, 'debug host')

def pid():
    result = W.DWORD()
    w = main()
    if w:
        U.GetWindowThreadProcessId(W.HWND(w), C.byref(result))
    return result.value

def operation(action, tab, state, check_files):
    previous = pid()
    assert previous
    apply(action, tab)
    wait(check_files, action + ' filesystem state', 60)
    wait(lambda: pid() not in (0, previous), action + ' host restart', 60)
    assert_catalog_state(state)
    print('PASS', action, 'restart and catalog', flush=True)

def stop():
    w = main()
    if w:
        U.PostMessageW(w, 16, 0, 0)
        wait(lambda: not main(), 'host close')
        time.sleep(0.7)

def assert_catalog_state(tab):
    d = admin()
    tabs = control(d, 'SysTabControl32')
    select(tabs, tab)
    search(d)
    lst = control(d, 'SysListView32')
    assert lst and message(lst, 4108, -1, 2) & 0xFFFFFFFF != 0xFFFFFFFF
    details = C.create_unicode_buffer(4096)
    message(U.GetDlgItem(d, 5507), 13, 4096, C.addressof(details))
    assert 'Open local Word DOCX' in details.value
    U.PostMessageW(d, 16, 0, 0)
    time.sleep(0.3)
try:
    launch()
    operation('Install', 0, 2, correct)
    stop()
    shutil.copyfile(args.seed, actual)
    assert not correct()
    launch()
    operation('Update', 1, 2, correct)
    operation('Remove', 2, 0, lambda: not actual.parent.exists())
finally:
    for w in windows():
        U.PostMessageW(w, 16, 0, 0)
    server.shutdown()
    server.server_close()
