#!/usr/bin/env python3
"""Tests wxoffice-mcp with a wxoffice made up here.

Usage: python3 helper/test_helper.py helper/build/wxoffice-mcp
"""
import json, os, socket, subprocess, sys, tempfile, threading, queue

folder = tempfile.mkdtemp(prefix='wxoffice_mcp_')
CONNECTION, TOOLS = (os.path.join(folder, n) for n in ('agent-connection.json', 'agent-tools.json'))


class Office:
    """Answers tools/call with the name of the tool; "slow" never; "big" with 3 MB."""

    def __init__(self, token='t1'):
        self.listener = socket.create_server(('127.0.0.1', 0))
        self.token, self.seen, self.connections = token, [], []
        with open(CONNECTION, 'w') as f:
            json.dump({'port': self.listener.getsockname()[1], 'pid': os.getpid(), 'token': 't1'}, f)
        threading.Thread(target=self.run, daemon=True).start()

    def run(self):
        while True:
            try:
                connection = self.listener.accept()[0]
            except OSError:
                return
            threading.Thread(target=self.serve, args=(connection,), daemon=True).start()

    def serve(self, connection):
        lines = connection.makefile('rb')
        if json.loads(lines.readline() or b'{}').get('token') != self.token:
            connection.close()
            return
        self.connections.append(connection)
        connection.sendall(b'ok\n')
        for line in lines:
            m = json.loads(line)
            self.seen.append(m)
            name = m['params'].get('name') if m.get('params') else 'list'
            if name == 'slow':
                continue
            text = 'x' * 3000000 if name == 'big' else name
            connection.sendall(json.dumps({'jsonrpc': '2.0', 'id': m['id'], 'result': {'text': text}}).encode() + b'\n')

    def close(self):
        os.remove(CONNECTION)
        self.listener.close()
        for c in self.connections:
            c.shutdown(socket.SHUT_RDWR)


class Agent:
    def __init__(self):
        self.p = subprocess.Popen([sys.argv[1], '--data', folder], stdin=subprocess.PIPE, stdout=subprocess.PIPE)
        self.q = queue.Queue()
        threading.Thread(target=lambda: [self.q.put(json.loads(l)) for l in self.p.stdout], daemon=True).start()

    def raw(self, text):
        self.p.stdin.write(text.encode() + b'\n')
        self.p.stdin.flush()

    def send(self, method, id=None, params=None):
        self.raw(json.dumps({'jsonrpc': '2.0', **({} if id is None else {'id': id}), 'method': method,
                             **({} if params is None else {'params': params})}, ensure_ascii=False))

    def get(self, timeout=6):
        return self.q.get(timeout=timeout)

    def ask(self, method, id, params=None):
        self.send(method, id, params)
        m = self.get()
        assert m['id'] == id, m
        return m

    def start(self, version='2025-06-18'):
        r = self.ask('initialize', 0, {'capabilities': {'x': ['}"', {'id': 9}]}, 'protocolVersion': version})
        self.send('notifications/initialized')
        return r['result']


# without wxoffice
a = Agent()
assert a.start()['protocolVersion'] == '2025-06-18'
assert Agent().start('1999-01-01')['protocolVersion'] == '2025-11-25'
assert a.ask('ping', 'p"1')['result'] == {}
assert a.ask('tools/list', 1)['result'] == {'tools': []}
assert a.ask('tools/call', 2, {'name': 'x'})['result']['isError']
assert a.ask('resources/list', 3)['error']['code'] == -32601
a.raw('nonsense')
assert a.get()['error']['code'] == -32700
a.raw('')
with open(TOOLS, 'w') as f:
    json.dump({'tools': [{'name': 'known'}]}, f)
assert a.ask('tools/list', 4)['result']['tools'][0]['name'] == 'known'

# wxoffice opens: the agent is told
office = Office()
assert a.get()['method'] == 'notifications/tools/list_changed'
# only the outermost members count
r = a.ask('tools/call', 5, {'id': 77, 'method': 'ping', 'name': 'é"}\\', 'arguments': {}})
assert r['result']['text'] == 'é"}\\', r
assert len(a.ask('tools/call', 6, {'name': 'big'})['result']['text']) == 3000000
assert a.ask('tools/call', 7, {'name': 'x' * 3000000})['result']['text'] == 'x' * 3000000
# a message of wxoffice passes
for c in office.connections:  # (the second agent above has one, too)
    c.sendall(b'{"jsonrpc":"2.0","method":"notifications/tools/list_changed"}\n')
assert a.get()['method'] == 'notifications/tools/list_changed'

# it closes while a request runs, and comes back
a.send('tools/call', 8, {'name': 'slow'})
while not any(m['id'] == 8 for m in office.seen):
    pass
office.close()
r = a.get()
assert r['id'] == 8 and r['result']['isError'], r
assert a.ask('tools/call', 9, {'name': 'x'})['result']['isError']
office = Office()
assert a.get()['method'] == 'notifications/tools/list_changed'
assert a.ask('tools/call', 10, {'name': 'again'})['result']['text'] == 'again'
office.close()

# another program at the port: nothing is sent to it; and a dead process
impostor = Office(token='another')
assert a.ask('tools/call', 11, {'name': 'secret'})['result']['isError']
assert impostor.seen == []
impostor.close()
office = Office()
c = json.load(open(CONNECTION))
with open(CONNECTION, 'w') as f:
    json.dump({**c, 'pid': 99999999}, f)
b = Agent()
b.start()
assert b.ask('tools/call', 1, {'name': 'x'})['result']['isError']

# the end: the last answer still comes, then it exits
office.close()
office = Office()
d = Agent()
d.send('tools/call', 1, {'name': 'last'})
d.p.stdin.close()
assert d.get()['result']['text'] == 'last'
assert d.p.wait(5) == 0
a.p.stdin.close()
assert a.p.wait(5) == 0
print('all tests passed')
