"""Exercise web sign-in dispatch and original-byte streaming with local fixtures.

Run through dev. No real website session, credentials, storage or media are used.
"""
import http.client
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import json
from pathlib import Path
import socket
import subprocess
import tempfile
import threading
import time

WEB = Path(__file__).resolve().parents[1] / 'web'
requests = []


class Backend(BaseHTTPRequestHandler):
    def log_message(self, *args):
        pass

    def do_HEAD(self):
        self.do_GET()

    def do_POST(self):
        self.do_GET()

    def do_PUT(self):
        self.do_GET()

    def do_GET(self):
        body = self.rfile.read(int(self.headers.get('Content-Length', '0')))
        requests.append((self.command, self.path, dict(self.headers), body))
        if self.path.startswith('/v1/fs/content'):
            data = b'0123456789'
            partial = self.headers.get('Range') == 'bytes=3-6'
            self.send_response(206 if partial else 200)
            self.send_header('Content-Type', 'video/mp4')
            self.send_header('Content-Length', '4' if partial else '10')
            self.send_header('Accept-Ranges', 'bytes')
            if partial:
                self.send_header('Content-Range', 'bytes 3-6/10')
            self.end_headers()
            if self.command != 'HEAD':
                self.wfile.write(data[3:7] if partial else data)
            return
        self.send_response(200)
        self.send_header('Content-Type', 'application/json')
        self.end_headers()
        self.wfile.write(json.dumps({'ok': True}).encode())


backend = ThreadingHTTPServer(('127.0.0.1', 0), Backend)
thread = threading.Thread(target=backend.serve_forever, daemon=True)
thread.start()
process = None
try:
    with tempfile.TemporaryDirectory(prefix='filebeans-web-proxy-') as directory:
        root = Path(directory)
        (root / 'bootstrap.php').write_text('''<?php
function vpsRequireUser() { if (($_SERVER['HTTP_COOKIE'] ?? '') !== 'fixture=authorized') { header('Location: /signin.php', true, 302); exit; } }
function vpsSameOrigin() { return ($_SERVER['HTTP_ORIGIN'] ?? '') === 'https://joe.coffeybean.com'; }
function vpsCsrf() { return 'fixture-csrf'; }
function vpsJsonError($code, $error, $status=403): never { http_response_code($status); echo json_encode(['error'=>$error]); exit; }
''')
        config = {'servers': {name: {'name': name, 'url': f'http://127.0.0.1:{backend.server_port}', 'token': name+'-fixture-token'} for name in ['vps', 'pi']}}
        (root / 'filebeans.json').write_text(json.dumps(config))
        (root / 'api.php').write_text((WEB / 'api.php').read_text())
        (root / 'index.php').write_text((WEB / 'index.php').read_text())
        source = (WEB / 'backend.php').read_text().replace('/opt/vps-auth/bootstrap.php', str(root / 'bootstrap.php')).replace('/run/site-private/filebeans.json', str(root / 'filebeans.json'))
        (root / 'backend.php').write_text(source)
        with socket.socket() as available:
            available.bind(('127.0.0.1', 0))
            port = available.getsockname()[1]
        process = subprocess.Popen(['php', '-S', f'127.0.0.1:{port}', '-t', str(root)], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)

        def request(route, method='GET', body=None, headers=None, authenticated=True, server='vps', extra=''):
            conn = http.client.HTTPConnection('127.0.0.1', port, timeout=5)
            conn.request(method, '/api.php?server='+server+'&route='+route+extra, body, {'Cookie': 'fixture=authorized' if authenticated else '', **(headers or {})})
            response = conn.getresponse()
            result = response.status, dict(response.getheaders()), response.read()
            conn.close()
            return result

        for _ in range(100):
            if process.poll() is not None:
                raise RuntimeError('PHP fixture exited')
            try:
                request('/fs/sources')
                break
            except OSError:
                time.sleep(.02)
        assert request('/fs/sources', authenticated=False)[0] == 302
        conn = http.client.HTTPConnection('127.0.0.1', port, timeout=5)
        conn.request('GET', '/index.php', headers={'Cookie': 'fixture=authorized'})
        response = conn.getresponse()
        page = response.read().decode()
        conn.close()
        assert response.status == 200 and '<title>fileBeans</title>' in page
        assert 'vps-fixture-token' not in page and 'pi-fixture-token' not in page
        assert 'fixture-csrf' in page
        assert 'id="lock"' in page and 'id="unlock"' in page
        assert 'id="unlock-key" type="password" autocomplete="off"' in page
        assert 'id="server"' not in page and 'id="destination-server"' not in page
        assert '<label for="source">Source</label>' in page
        for label, value in [('Pi', 'pi'), ('VPS', 'vps'), ('Drive', 'drive')]:
            assert '<option value="'+value+'"' in page and '>'+label+'</option>' in page
        before = len(requests)
        assert request('/protection/unlock', 'POST')[0] in [403, 404]
        assert len(requests) == before
        assert request('/fs/sources', server='pi')[0] == 200
        assert requests[-1][2]['Authorization'] == 'Bearer pi-fixture-token'
        before = len(requests)
        for route in ['/protection', '/protection/lock', '/protection/unlock', '/vaults', '/browser/events', '/datasets/events', '/drive/files/%2e%2e', '/drive/files/%2e%2e/content']:
            assert request(route)[0] == 404, route
        for route in ['/protection/lock', '/protection/unlock']:
            assert request(route, 'HEAD')[0] == 404
        assert len(requests) == before
        for method in ['GET', 'HEAD']:
            status, headers, data = request('/fs/content', method, headers={'Range': 'bytes=3-6'}, extra='&source=samba&path=%2Fmovie.mp4')
            assert status == 206 and headers['Content-Range'] == 'bytes 3-6/10'
            assert data == (b'3456' if method == 'GET' else b'')
            assert headers['Cache-Control'] == 'private, no-store'
            assert headers['X-Content-Type-Options'] == 'nosniff'
        status, headers, data = request('/fs/content', extra='&source=samba&path=%2Fmovie.mp4&download=1&name=movie.mp4')
        assert status == 200 and data == b'0123456789' and 'attachment' in headers['Content-Disposition']
        write_headers = {'Origin': 'https://joe.coffeybean.com', 'X-CSRF-Token': 'fixture-csrf', 'Content-Type': 'application/json', 'Idempotency-Key': 'fixture-idempotency-key'}
        before = len(requests)
        assert request('/datasets/activity', 'POST', '[]', write_headers)[0] == 404
        assert len(requests) == before
        before = len(requests)
        for bad_headers in [{}, {**write_headers, 'Origin': 'https://evil.invalid'}, {**write_headers, 'X-CSRF-Token': 'stale'}]:
            assert request('/fs/folders', 'POST', headers=bad_headers)[0] == 403
        assert len(requests) == before
        assert request('/fs/folders', 'POST', headers=write_headers, extra='&source=samba&path=%2FNew')[0] == 200
        assert requests[-1][0] == 'POST' and 'path=%2FNew' in requests[-1][1]
        payload = '{"items":[{"source":"samba","path":"/a"}],"destination":{"source":"samba","path":"/b"}}'
        assert request('/jobs', 'POST', payload, write_headers)[0] == 200
        assert requests[-1][3] == payload.encode()
        chunk_headers = {**write_headers, 'Content-Type': 'application/octet-stream', 'Content-Range': 'bytes 0-3/4'}
        assert request('/fs/uploads/12345678-abcd-abcd-abcd-123456789abc', 'PUT', b'data', chunk_headers)[0] == 200
        assert requests[-1][3] == b'data' and requests[-1][2]['Content-Range'] == 'bytes 0-3/4'
        assert requests[-1][2]['Idempotency-Key'] == 'fixture-idempotency-key'
        assert 'Cookie' not in requests[-1][2] and 'X-CSRF-Token' not in requests[-1][2]
        assert request('/fs/move', 'POST', '{"source":"samba","from":"/a","to":"/b"}', write_headers)[0] == 200
        for action in ['cancel', 'retry']:
            assert request('/jobs/abcdef0123456789/' + action, 'POST', '{}', write_headers)[0] == 200
        for route in ['/trash', '/trash/fixture/restore', '/trash/fixture/purge', '/drive/mutations']:
            assert request(route, 'POST', '{}', write_headers)[0] == 200
        for route in ['/protection/lock', '/protection/unlock']:
            before = len(requests)
            assert request(route, 'POST', '{}', write_headers, authenticated=False)[0] == 302
            for bad_headers in [{}, {**write_headers, 'Origin': 'https://evil.invalid'}, {**write_headers, 'X-CSRF-Token': 'stale'}]:
                assert request(route, 'POST', '{}', bad_headers)[0] == 403
            assert len(requests) == before
            for server in ['vps', 'pi']:
                payload = '{"key":"FBK1:synthetic-test-code"}' if route.endswith('/unlock') else None
                status, headers, _ = request(route, 'POST', payload, write_headers, server=server)
                assert status == 200 and headers['Cache-Control'] == 'private, no-store'
                method, path, forwarded, body = requests[-1]
                assert method == 'POST' and path == '/v1'+route
                assert body == (payload.encode() if payload else b'')
                assert forwarded['Authorization'] == 'Bearer '+server+'-fixture-token'
                assert forwarded['Idempotency-Key'] == 'fixture-idempotency-key'
                assert 'Cookie' not in forwarded and 'X-CSRF-Token' not in forwarded
        before = len(requests)
        for route in ['/protection', '/protection/status', '/protection/unlock/extra', '/vaults/fixture/unlock']:
            assert request(route, 'POST', '{}', write_headers)[0] == 404
        assert len(requests) == before
        print('Web proxy: authenticated/CSRF-protected Lock and Unlock, VPS/Pi routing, blocked inventory routes, streaming and existing file operations passed.')
finally:
    if process is not None:
        process.terminate()
        process.wait(timeout=5)
    backend.shutdown()
    backend.server_close()
    thread.join(timeout=5)
