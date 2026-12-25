#!/usr/bin/env python3
"""Tests the setup of agents by wxoffice-mcp in a home folder made up here (macOS, Linux).

Usage: python3 helper/test_setup.py helper/build/wxoffice-mcp
"""
import json, os, shutil, stat, subprocess, sys, tempfile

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

# ---- ChatGPT (TOML), Goose (YAML) and Jan ----
CHATGPT = os.path.join(home, '.codex/config.toml')
GOOSE = os.path.join(home, '.config/goose/config.yaml')
JAN = os.path.join(home, 'Library/Application Support' if MAC else '.local/share', 'Jan/data/mcp_config.json')


def toml(text):
    import tomllib
    return tomllib.loads(text)


def yaml(text):     # (Python has no YAML of its own; Ruby has)
    if not shutil.which('ruby'):
        return None
    p = subprocess.run(['ruby', '-ryaml', '-rjson', '-e', 'STDIN.set_encoding("UTF-8"); print((YAML.load(STDIN.read) || {}).to_json)'],
                       input=text, capture_output=True, text=True, check=True)
    return json.loads(p.stdout)


def cycle(agent, path, text, parse, table, expected):
    """Sets up and takes back: the rest means the same, and is the same if back is None."""
    write(path, text)
    old = parse(text)
    assert status()[agent]['state'] == 'none', text
    assert run('--install', agent)['state'] == 'ready'
    after = read(path)
    new = parse(after)
    if new is not None:
        assert new[table].pop('wxoffice') == expected, after
        assert {k: v for k, v in new.items() if v or k != table} == {k: v for k, v in old.items() if v or k != table}, after
    # nothing is lost: the old lines are all there, in their order
    lines = iter(after.splitlines())
    assert all(l in lines for l in text.splitlines() if not l.startswith('extensions:')), after
    run('--install', agent)
    assert read(path) == after
    # moved
    write(path, after.replace(HELPER, '/old place/it'))
    s = status()[agent]
    assert (s['state'], s['program']) == ('other', '/old place/it'), s
    run('--install', agent)
    assert read(path) == after
    assert run('--uninstall', agent)['state'] == 'none'
    back = parse(read(path))
    if back is not None:
        assert {k: v for k, v in back.items() if v or k != table} == {k: v for k, v in old.items() if v or k != table}, read(path)
    return read(path)


assert not status()['chatgpt']['found'] or MAC
TOML = [
    '',
    'model = "x"',
    '# mine\nmodel = "x" # why [not]\n\n[mcp_servers.a]\ncommand = "npx"\nargs = [\n  "-y", # [mcp_servers.wxoffice]\n  "b",\n]\n\n[mcp_servers.a.env]\nK = "v"\n',
    'text = """\n[mcp_servers.wxoffice]\ncommand = "no"\n"""\nraw = \'\'\'\n[x\n\'\'\'\none = "a # \\" [b"\n[[list]]\nn = 1\n[[list]]\nn = 2\n',
    '[projects."/a/b ] c"]\r\ntrust_level = "trusted"\r\n',
    '[mcp_servers]\nx = { command = "y" }\n\n[tui]\ntheme = "z"\n\n\n',
    '[other.wxoffice]\ncommand = "z"\n',
]
for text in TOML:
    left = cycle('chatgpt', CHATGPT, text, toml, 'mcp_servers', {'command': HELPER})
    assert left.rstrip() == text.rstrip()
# in the middle, with tables of its own, written in another way
text = 'a = 1\n\n[ "mcp_servers" . wxoffice ]\ncommand = \'/old\'\nenabled = true\n\n[mcp_servers.wxoffice.tools.doc_find]\napproval_mode = "approve"\n\n# for b\n[b]\nc = 2\n'
write(CHATGPT, text)
assert status()['chatgpt']['program'] == '/old'
run('--install', 'chatgpt')
assert read(CHATGPT) == text.replace("'/old'", f'"{HELPER}"')
run('--uninstall', 'chatgpt')
assert read(CHATGPT) == 'a = 1\n\n# for b\n[b]\nc = 2\n'
for text in ('mcp_servers = { x = { command = "y" } }\n', 'mcp_servers.x.command = "y"\n', '[mcp_servers]\nwxoffice = { command = "y" }\n',
             '[[mcp_servers]]\na = 1\n', 'a = """\n', 'a = [1,\n', 'nonsense\n', '[a\nb = 1\n', 'a = "x\n',
             '[mcp_servers.wxoffice]\ncommand = "a"\n[mcp_servers.wxoffice]\ncommand = "b"\n',
             '[mcp_servers.wxoffice]\nurl = "http://x"\n',
             '[mcp_servers.wxoffice]\n[mcp_servers.wxoffice.env]\nA = "b"\n\n[z]\ncommand = "c"\n'):
    write(CHATGPT, text)
    assert run('--install', 'chatgpt', ok=False)['error'] in ('not_understood', 'other_entry'), text
    assert read(CHATGPT) == text

write(GOOSE, '')
os.remove(GOOSE)
assert run('--install', 'goose', ok=False)['error'] == 'not_started'
ENTRY = {'enabled': True, 'type': 'stdio', 'name': 'wxoffice', 'description': 'Work in the document that is open in wxoffice',
         'cmd': HELPER, 'args': [], 'timeout': 300}
YAML = [
    '',
    'active_provider: ollama\n',
    'extensions: {}\nGOOSE_MODE: auto\n',
    '---\nextensions:\n  developer:\n    enabled: true\n    args:\n    - -y\n    - "a: b"\n    description: |\n      extensions:\n        wxoffice: no\n    type: builtin\n  # mine\n  wxoffice2:\n    cmd: x\nslash_commands:\n- name: a\n  text: b\n',
    'providers:\n  ollama:\n    model: x # why\nextensions:\n    memory:\n        enabled: false',
    'other:\n  wxoffice:\n    cmd: /no\nextensions:\r\n  a:\r\n    cmd: b\r\n',
]
for text in YAML:
    left = cycle('goose', GOOSE, text, yaml, 'extensions', ENTRY)
    if 'extensions:\n ' in text and text.endswith('\n'):
        assert left == text
# as Goose writes it itself, in the middle
text = 'extensions:\n  a:\n    cmd: b\n  wxoffice:\n    enabled: true\n    cmd: /old place/it\n    envs:\n      cmd: no\n\n  # for c\n  c:\n    cmd: d\nz: 1\n'
write(GOOSE, text)
assert status()['goose']['program'] == '/old place/it'
run('--install', 'goose')
assert read(GOOSE) == text.replace('/old place/it', f'"{HELPER}"')
run('--uninstall', 'goose')
assert yaml(read(GOOSE)) in (None, {'extensions': {'a': {'cmd': 'b'}, 'c': {'cmd': 'd'}}, 'z': 1})
for text in ('{"extensions": {}}\n', 'extensions: {a: {cmd: b}}\n', 'extensions: &x\n  a: {}\n', '"extensions":\n  a: {}\n',
             'extensions:\n  a: {}\nextensions:\n  b: {}\n', 'extensions:\n\ta: {}\n', 'extensions:\n  wxoffice: {cmd: a}\n',
             'extensions:\n  wxoffice:\n    uri: http://x\n', 'extensions:\n    a: {}\n  b: {}\n', 'a: 1\n---\nb: 2\n', '- a\nextensions\n',
             'extensions:\n  wxoffice:\n    cmd: a\n  wxoffice:\n    cmd: b\n'):
    write(GOOSE, text)
    assert run('--install', 'goose', ok=False)['error'] in ('not_understood', 'other_entry'), text
    assert read(GOOSE) == text

assert run('--install', 'jan', ok=False)['error'] in ('not_found', 'not_started')
write(JAN, '{\n  "mcpServers": {\n    "fetch": {"command": "uvx", "active": false}\n  },\n  "mcpSettings": {}\n}')
run('--install', 'jan')
assert json.loads(read(JAN))['mcpServers']['wxoffice'] == {'command': HELPER, 'args': [], 'env': {}, 'active': True}
moved = os.path.join(home, 'Jan ä')
write(os.path.join(moved, 'mcp_config.json'), '{"mcpServers": {}}')
write(os.path.join(os.path.dirname(os.path.dirname(JAN)), 'settings.json'), json.dumps({'data_folder': moved}))
assert status()['jan']['state'] == 'none'
run('--install', 'jan')
assert 'wxoffice' in read(os.path.join(moved, 'mcp_config.json'))

# a place with spaces and signs; and one that will be gone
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
