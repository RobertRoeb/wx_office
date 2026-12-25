#!/usr/bin/env python3
"""Tests the setup of agents by wxoffice-mcp in a home folder made up here (macOS, Linux).

Usage: python3 helper/test_setup.py helper/build/wxoffice-mcp
"""
import json, os, stat, subprocess, sys, tempfile

HELPER = os.path.realpath(sys.argv[1])
home = os.path.realpath(tempfile.mkdtemp(prefix='wxoffice_setup_'))
ENV = {'HOME': home, 'PATH': '/usr/bin:/bin'}
MAC = sys.platform == 'darwin'
DESKTOP = os.path.join(home, 'Library/Application Support' if MAC else '.config', 'Claude/claude_desktop_config.json')
COPILOT = os.path.join(home, '.copilot/mcp-config.json')
CODE = os.path.join(home, '.claude.json')


def run(*args, ok=True, helper=HELPER, **env):
    p = subprocess.run([helper, *args], env={**ENV, **env}, capture_output=True, text=True, timeout=20)
    assert (p.returncode == 0) == ok, (args, p)
    return json.loads(p.stdout)


def status(**env):
    return {a['id']: a for a in run('--status', **env)['agents']}


def write(path, text, mode=0o600):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, 'w', newline='') as f:
        f.write(text)
    os.chmod(path, mode)


def read(path):
    with open(path, newline='') as f:
        return f.read()


# nothing there: nothing is made
s = status()
assert not s['claude-desktop']['found'] and not s['copilot']['found']
assert run('--install', 'copilot', ok=False)['error'] == 'not_found'
assert run('--install', 'nobody', ok=False)['error'] == 'unknown'
assert os.listdir(home) == []

# all kinds of files: the rest stays, --uninstall gives the same servers back
FILES = [
    '',
    '{}',
    '{ }\n',
    '{"a":1}',
    '{"mcpServers":{}}',
    '{"mcpServers":{"x":{"command":"y"}}}',
    '{\n  "mcpServers": {\n  }\n}\n',
    '{\n    "mcpServers": {\n        "x": {\n            "command": "y",\n            "env": {"KEY": "s\\u00e9cret } , \\" {"}\n        }\n    },\n    "z": [1, -2.5e3, {"mcpServers": 1}]\n}\n',
    '{\r\n\t"b": null,\r\n\t"mcpServers": {\r\n\t\t"x": {}\r\n\t}\r\n}',
    '\ufeff{"mcpServers": {"x": {"command": "y"}}, "umlaut": "ä€😀"}',
    '{"other": {"wxoffice": {"command": "z"}}}',
    '{"mcp\\u0053ervers": {"x": {}}}',
]
for text in FILES:
    for agent, path in (('claude-desktop', DESKTOP), ('copilot', COPILOT)):
        write(path, text, 0o640)
        old = json.loads(text.lstrip('\ufeff') or '{}')
        assert status()[agent]['state'] == 'none', text
        assert run('--install', agent)['state'] == 'ready'
        new = json.loads(read(path).lstrip('\ufeff'))
        entry = new['mcpServers'].pop('wxoffice')
        assert entry['command'] == HELPER
        assert (entry.get('type'), entry.get('tools')) == (('stdio', ['*']) if agent == 'copilot' else (None, None))
        assert new == {'mcpServers': {}, **old}, (text, read(path))
        assert stat.S_IMODE(os.stat(path).st_mode) == 0o640
        if text:
            assert read(path + '.before-wxoffice') == text
            assert stat.S_IMODE(os.stat(path + '.before-wxoffice').st_mode) == 0o640
        assert not os.path.exists(path + '.wxoffice-new')
        with_entry = read(path)
        run('--install', agent)                                     # once more: nothing
        assert read(path) == with_entry
        assert run('--uninstall', agent)['state'] == 'none'
        assert json.loads(read(path).lstrip('\ufeff')) == {'mcpServers': {}, **old}, text
        if '"x"' in text and '\n' in text:
            assert read(path) == text                               # to the letter
        run('--uninstall', agent)

# among others: first and in the middle
for text in ('{"mcpServers": {"wxoffice": {"command": "/old"}, "x": {}}}',
             '{"mcpServers": {"a": {}, "wxoffice": {"command": "/old", "env": {"K": "v"}}, "x": {}}}'):
    write(DESKTOP, text)
    s = status()['claude-desktop']
    assert (s['state'], s['program']) == ('other', '/old')
    run('--install', 'claude-desktop')                              # the new place
    assert read(DESKTOP) == text.replace('/old', HELPER)
    run('--uninstall', 'claude-desktop')
    left = json.loads(text)
    del left['mcpServers']['wxoffice']
    assert json.loads(read(DESKTOP)) == left

# what is not understood is not touched
for text in ('{"a": 1,}', '{"a": 1} // mine', '{/* mine */}', '[]', '1', '{"mcpServers": []}', '{"mcpServers": 1}',
             '{"mcpServers": {}, "mcpServers": {}}', '{"a": "', '{"a" 1}', '{"a": 1', '{"a": nul}', '{"a": "\\x"}',
             '{"a": 1}}', '{"mcpServers": {"wxoffice": {"url": "http://x"}}}', '{"mcpServers": {"wxoffice": 1}}',
             '[' * 100000):
    write(DESKTOP, text)
    assert run('--install', 'claude-desktop', ok=False)['error'] in ('not_understood', 'other_entry'), text
    assert read(DESKTOP) == text

# a link stays one; a folder that cannot be written
real = os.path.join(home, 'dotfiles/desktop.json')
write(real, '{}')
os.remove(DESKTOP)
os.symlink(real, DESKTOP)
run('--install', 'claude-desktop')
assert os.path.islink(DESKTOP) and 'wxoffice' in read(real)
os.remove(DESKTOP)
write(DESKTOP, '{}')
os.chmod(os.path.dirname(DESKTOP), 0o500)
assert run('--install', 'claude-desktop', ok=False)['error'] == 'not_writable'
os.chmod(os.path.dirname(DESKTOP), 0o700)
assert read(DESKTOP) == '{}'

# another folder for Copilot
other = os.path.join(home, 'my copilot')
os.mkdir(other)
run('--install', 'copilot', COPILOT_HOME=other)
assert 'wxoffice' in read(os.path.join(other, 'mcp-config.json'))

# Claude Code: by its own command, here one made up
write(CODE, '{"numStartups": 3}')
s = status()['claude-code']
if 'command' in s:                                                  # (none in /usr/local/bin etc.)
    assert s['command'] == f'claude mcp add --scope user wxoffice -- "{HELPER}"'
    assert run('--install', 'claude-code', ok=False)['error'] == 'no_claude'
    assert read(CODE) == '{"numStartups": 3}'
claude = os.path.join(home, '.local/bin/claude')
write(claude, f'''#!{sys.executable}
import json, sys
print("words that must not get into the answer")
c = json.load(open({CODE!r}))
servers = c.setdefault("mcpServers", {{}})
if c.get("fail"): sys.exit("it does not work")
if sys.argv[1:5] == ["mcp", "add", "--scope", "user"]:
    assert sys.argv[5:7] == ["wxoffice", "--"] and "wxoffice" not in servers
    servers["wxoffice"] = {{"type": "stdio", "command": sys.argv[7]}}
elif sys.argv[1:] == ["mcp", "remove", "--scope", "user", "wxoffice"]: del servers["wxoffice"]
else: sys.exit(2)
json.dump(c, open({CODE!r}, "w"))
''', 0o755)
assert run('--install', 'claude-code')['state'] == 'ready'
moved = json.loads(read(CODE))
moved['mcpServers']['wxoffice']['command'] = '/old'
write(CODE, json.dumps(moved))
assert status()['claude-code']['state'] == 'other'
assert run('--install', 'claude-code')['state'] == 'ready'
assert run('--uninstall', 'claude-code')['state'] == 'none'
write(CODE, '{"fail": 1}')
e = run('--install', 'claude-code', ok=False)
assert e['error'] == 'claude_failed' and 'does not work' in e['message']

write(CODE, '{}')
write(claude, '#!/bin/sh\nexec sleep 60\n', 0o755)
p = subprocess.run([HELPER, '--install', 'claude-code'], env=ENV, capture_output=True, timeout=30)
assert (p.returncode, p.stdout) == (3, b'')

# a place with spaces and signs; and one that will be gone
import shutil
for folder, ok in (('My "Apps" & ä', True), ('AppTranslocation/x', False)):
    place = os.path.join(home, folder)
    os.makedirs(place)
    copy = shutil.copy(HELPER, place)
    write(DESKTOP, '{}')
    r = run('--install', 'claude-desktop', ok=ok, helper=copy)
    if ok:
        # (macOS may write the ä in another way)
        assert os.path.samefile(json.loads(read(DESKTOP))['mcpServers']['wxoffice']['command'], copy)
    else:
        assert r['error'] == 'not_installed'

shutil.rmtree(home)
print('all tests passed')
