"""Local read-only video and click service without backend config writes or task APIs."""
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import json
import os
import secrets
import select
import socket
import struct
import threading
import time
from urllib.parse import parse_qs, unquote, urlparse
from fastapi import HTTPException
from emulator_monitor import MonitorSession
from live_input import ClickReader

class Handler(BaseHTTPRequestHandler):
    protocol_version = 'HTTP/1.1'
    def log_message(self, fmt, *args):
        pass
    def reply(self, data, status=200):
        raw = json.dumps(data, ensure_ascii=False).encode('utf-8')
        self.send_response(status)
        self.send_header('Content-Type', 'application/json')
        self.send_header('Content-Length', str(len(raw)))
        self.send_header('Cache-Control', 'no-store')
        self.end_headers()
        self.wfile.write(raw)
    def do_GET(self):
        try:
            parsed = urlparse(self.path)
            parts = [unquote(part) for part in parsed.path.strip('/').split('/')]
            if not parts or not secrets.compare_digest(parts.pop(0), self.server.token):
                return self.reply({'detail': 'Not found'}, 404)
            if parts == ['health']:
                return self.reply({'ready': True, 'pid': os.getpid()})
            if parts == ['monitor', 'stream']:
                return self.monitor_stream(parse_qs(parsed.query)['name'][0])
            return self.reply({'detail': 'Not found'}, 404)
        except HTTPException as exc:
            self.reply({'detail': exc.detail}, exc.status_code)
        except (ValueError, KeyError, IndexError, TypeError) as exc:
            self.reply({'detail': str(exc)}, 400)
        except (BrokenPipeError, ConnectionResetError, ConnectionAbortedError):
            pass
        except Exception as exc:
            self.reply({'detail': str(exc)}, 500)

    def monitor_stream(self, name):
        session = MonitorSession(name).start()
        reader = ClickReader(name)
        try:
            self.send_response(200)
            self.send_header('Content-Type', 'application/octet-stream')
            self.send_header('Cache-Control', 'no-store')
            self.send_header('Connection', 'close')
            self.end_headers()
            self.close_connection = True
            self.connection.settimeout(2)
            self.connection.setsockopt(socket.IPPROTO_TCP, socket.TCP_NODELAY, 1)
            sequence = -1
            while not session.stop.is_set():
                with session.changed:
                    if session.sequence == sequence and not session.error:
                        session.changed.wait(.25)
                    if session.error:
                        break
                    frame = session.frame if session.sequence != sequence else b''
                    sequence = session.sequence
                # A disconnected viewer must stop encoding even on a static screen.
                if select.select([self.connection], [], [], 0)[0]:
                    if not self.connection.recv(1, socket.MSG_PEEK):
                        break
                for packet in reader.packets():
                    self.wfile.write(struct.pack('>I', len(packet) | 0x80000000) + packet)
                self.wfile.write(struct.pack('>I', len(frame)) + frame)
                self.wfile.flush()
        except (OSError, TimeoutError):
            pass
        finally:
            reader.close()
            session.close()


if __name__ == '__main__':
    server = ThreadingHTTPServer(('127.0.0.1',0),Handler)
    server.daemon_threads = True
    server.token = secrets.token_urlsafe(32)
    print('OASX_MONITOR_URL=http://127.0.0.1:'+str(server.server_port)+'/'+server.token,flush=True)
    def watch_parent():
        import psutil
        parent = psutil.Process(int(os.environ.get('OASX_FRONTEND_PID',os.getppid())))
        while parent.is_running():
            time.sleep(2)
        server.shutdown()
    threading.Thread(target=watch_parent,daemon=True).start()
    server.serve_forever(poll_interval=.5)
