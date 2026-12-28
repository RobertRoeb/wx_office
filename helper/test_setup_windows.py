#!/usr/bin/env python3
"""Tests on Windows where wxoffice-mcp finds the settings of Claude Desktop, in folders made up here.

The formats of the settings are tested by test_setup.py (macOS, Linux).

Usage: python helper/test_setup_windows.py helper_mcp/build/wxoffice-mcp.exe
"""
import json, os, shutil, subprocess, sys, tempfile

# (the Python of MSYS2 writes paths with /)
HELPER = os.path.realpath(sys.argv[1]).replace('/', '\\')
home = os.path.realpath(tempfile.mkdtemp(prefix='wxoffice_setup_')).replace('/', '\\')
LOCAL = os.path.join(home, 'AppData', 'Local')
ROAMING = os.path.join(home, 'AppData', 'Roaming')
SYSTEM = os.environ['SYSTEMROOT']
ENV = {'USERPROFILE': home, 'LOCALAPPDATA': LOCAL, 'APPDATA': ROAMING, 'SYSTEMROOT': SYSTEM,
       'PATH': os.path.join(SYSTEM, 'System32')}
PACKAGE = os.path.join(LOCAL, 'Claude-Data', 'claude_abc123')
OLD_PACKAGE = os.path.join(LOCAL, 'Packages', 'Claude_abc123', 'LocalCache', 'Roaming', 'Claude')
USUAL = os.path.join(ROAMING, 'Claude')
CONFIG = 'claude_desktop_config.json'


def run(*args, ok=True):
    p = subprocess.run([HELPER, *args], env=ENV, capture_output=True, encoding='utf-8', timeout=20)
    assert (p.returncode == 0) == ok, (args, p)
    return json.loads(p.stdout)


def desktop():
    return {a['id']: a for a in run('--status')['agents']}['claude-desktop']


def used(folder, time):
    """Claude Desktop ran in this folder at this time."""
    os.makedirs(folder, exist_ok=True)
    path = os.path.join(folder, 'Local State')
    open(path, 'w').close()
    os.utime(path, (time, time))


def finds(folder):
    s = desktop()
    assert s['found'] and s['settings'].replace('/', '\\') == os.path.join(folder, CONFIG).replace('/', '\\'), (folder, s)


def cycle(folder, text):
    """Sets up and takes back in this folder; the rest stays."""
    path = os.path.join(folder, CONFIG)
    if text is not None:
        with open(path, 'w', encoding='utf-8', newline='') as f:
            f.write(text)
    old = json.loads(text or '{}')
    assert desktop()['state'] == 'none'
    assert run('--install', 'claude-desktop')['state'] == 'ready'
    with open(path, encoding='utf-8') as f:
        new = json.load(f)
    assert {k: v.lower() for k, v in new['mcpServers'].pop('wxoffice').items()} == {'command': HELPER.lower()}
    assert new == {'mcpServers': {}, **old}
    assert run('--uninstall', 'claude-desktop')['state'] == 'none'
    with open(path, encoding='utf-8') as f:
        assert json.load(f) == {'mcpServers': {}, **old}


# not there: nothing is made
os.makedirs(LOCAL)
os.makedirs(ROAMING)
assert not desktop()['found']
assert run('--install', 'claude-desktop', ok=False)['error'] == 'not_found'
assert os.listdir(LOCAL) == [] and os.listdir(ROAMING) == []
# other packages and folders are not Claude Desktop
os.makedirs(os.path.join(LOCAL, 'Packages', 'Other_abc123', 'LocalCache', 'Roaming', 'Claude'))
os.makedirs(os.path.join(LOCAL, 'Claude-Data', 'other'))
assert not desktop()['found']

# each kind of installation alone, with settings and without
for folder in (PACKAGE, OLD_PACKAGE, USUAL):
    os.makedirs(folder)
    finds(folder)
    cycle(folder, None)
    cycle(folder, '{\r\n  "preferences": {"a": "C:\\\\x"},\r\n  "mcpServers": {"x": {"command": "y"}}\r\n}')
    shutil.rmtree(folder)

# what is left of others does not count: not run, or run before
os.makedirs(USUAL)
os.makedirs(OLD_PACKAGE)
used(PACKAGE, 2000)
finds(PACKAGE)
used(USUAL, 1000)
finds(PACKAGE)
used(USUAL, 3000)
finds(USUAL)
used(OLD_PACKAGE, 4000)
finds(OLD_PACKAGE)
cycle(OLD_PACKAGE, '{}')
assert not os.path.exists(os.path.join(PACKAGE, CONFIG)) and not os.path.exists(os.path.join(USUAL, CONFIG))

shutil.rmtree(home)
print('all tests passed')
