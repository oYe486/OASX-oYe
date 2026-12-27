import importlib.util
import json
import os
from pathlib import Path
import sys
import threading
import unittest
from unittest.mock import patch
from tempfile import TemporaryDirectory
from types import SimpleNamespace
from io import BytesIO
import subprocess
import urllib.request
from PIL import Image
os.environ.setdefault('OASX_BACKEND_ROOT', str(Path.cwd()))
sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'assets' / 'monitor'))
import monitor_bridge as bridge
import monitor_config
import emulator_monitor

class MonitorTests(unittest.TestCase):
    def setUp(self):
        self.folder = TemporaryDirectory()
        self.addCleanup(self.folder.cleanup)
        self.configs = Path(self.folder.name) / 'config'
        self.configs.mkdir()
        p = patch.object(monitor_config, 'CONFIG_ROOT', self.configs)
        p.start()
        self.addCleanup(p.stop)
        self.original = {'script': {'device': {'serial': 'test-serial'}}}
        (self.configs / 'probe.json').write_text(json.dumps(self.original), encoding='utf-8')
        self.server = bridge.ThreadingHTTPServer(('127.0.0.1', 0), bridge.Handler)
        self.server.daemon_threads = True
        self.server.token = 'test-session'
        threading.Thread(target=self.server.serve_forever, daemon=True).start()
        self.addCleanup(self.server.server_close)
        self.addCleanup(self.server.shutdown)
        self.base = f'http://127.0.0.1:{self.server.server_port}/test-session'

    def test_monitor_resolves_adb_outside_virtualenv_scripts(self):
        package = Path(self.folder.name) / 'Lib' / 'site-packages' / 'adbutils'
        binary = package / 'binaries' / 'adb.exe'
        binary.parent.mkdir(parents=True)
        binary.touch()
        with patch.object(emulator_monitor.importlib.util, 'find_spec',
                          return_value=SimpleNamespace(origin=str(package / '__init__.py'))), \
             patch.object(emulator_monitor.sys, 'executable', str(Path(self.folder.name) / 'Scripts' / 'python.exe')):
            self.assertEqual(emulator_monitor.adb_binary(), binary)

    def test_monitor_rejects_path_traversal_and_config_symlinks(self):
        from fastapi import HTTPException
        for name in ['../probe', 'a/b', 'a\\b', 'con', 'a.json', 'x:y']:
            with self.assertRaises(HTTPException):
                monitor_config.config_path(name)

    def test_bridge_only_exposes_video_and_health(self):
        import urllib.error
        for path in ['/config/export?name=probe', '/stats/probe', '/logs/probe', '/../health']:
            with self.assertRaises(urllib.error.HTTPError) as error:
                urllib.request.urlopen(self.base + path)
            self.assertEqual(error.exception.code, 404)
        with self.assertRaises(urllib.error.HTTPError) as error:
            urllib.request.urlopen(self.base.replace('test-session', 'wrong-token') + '/health')
        self.assertEqual(error.exception.code, 404)

    def test_packet_decoder_resumes_after_idle_without_probing_or_frame_queue(self):
        import socket
        import struct
        from unittest.mock import Mock
        session = emulator_monitor.MonitorSession('probe')
        session.port = 12345
        session.process = Mock()
        session.process.poll.return_value = None
        decoded = Mock()
        decoded.to_image.return_value = Image.new('RGB', (16, 9), 'blue')
        codec = Mock()
        codec.decode.return_value = [decoded]
        session.codec_module = SimpleNamespace(
            CodecContext=SimpleNamespace(create=lambda *_: codec), Packet=lambda data: data)
        connection = Mock()
        connection.recv.side_effect = [b'\x00', struct.pack('>QI', 1 << 63, 3), b'sps',
            struct.pack('>QI', 100, 3), b'one', *[socket.timeout() for _ in range(40)],
            struct.pack('>QI', 200, 3), b'two', b'']
        with patch.object(emulator_monitor.socket, 'create_connection', return_value=connection):
            session.decode()
        self.assertEqual([call.args[0] for call in codec.decode.call_args_list], [b'spsone', b'two'])
        self.assertEqual(session.sequence, 2)
        self.assertEqual(codec.thread_count, 1)
        self.assertIn('连接已关闭', session.error)
        connection.close.assert_called_once()

    def test_monitor_idle_socket_does_not_disconnect_and_keeps_partial_packet(self):
        import socket
        from unittest.mock import Mock
        connection = Mock()
        connection.recv.side_effect = [b'ab', *[socket.timeout() for _ in range(40)], b'cd']
        process = Mock()
        process.poll.return_value = None
        self.assertEqual(emulator_monitor.receive_exact(connection, 4, threading.Event(), process), b'abcd')
        self.assertEqual(connection.recv.call_count, 42)

    def test_monitor_socket_exit_and_cancellation_are_detected(self):
        import socket
        from unittest.mock import Mock
        process = Mock()
        process.poll.return_value = 1
        connection = Mock()
        connection.recv.side_effect = socket.timeout()
        with self.assertRaises(ConnectionError):
            emulator_monitor.receive_exact(connection, 12, threading.Event(), process)
        stopped = threading.Event()
        stopped.set()
        with self.assertRaises(InterruptedError):
            emulator_monitor.receive_exact(connection, 12, stopped, process)
        connection.recv.side_effect = None
        connection.recv.return_value = b''
        with self.assertRaises(ConnectionError):
            emulator_monitor.receive_exact(connection, 12, threading.Event(), process)

    def test_monitor_stream_frames_and_disconnect_cleanup(self):
        import struct
        closed = threading.Event()
        session = SimpleNamespace(stop=threading.Event(), changed=threading.Condition(),
            sequence=1, frame=b'jpeg-frame', error=None, close=closed.set)
        session.start = lambda: session
        with patch.object(bridge, 'MonitorSession', return_value=session) as factory:
            with urllib.request.urlopen(self.base+'/monitor/stream?name=probe', timeout=3) as response:
                self.assertEqual(response.headers['Content-Type'], 'application/octet-stream')
                self.assertEqual(response.headers['Cache-Control'], 'no-store')
                length = struct.unpack('>I', response.read(4))[0]
                self.assertEqual(response.read(length), b'jpeg-frame')
            self.assertTrue(closed.wait(3), 'Viewer disconnect must release stream resources')
            factory.assert_called_once_with('probe')

    def test_monitor_start_failure_cleans_up_and_never_controls_device(self):
        session = emulator_monitor.MonitorSession('probe')
        from fastapi import HTTPException
        with patch.object(session, 'adb', return_value=SimpleNamespace(returncode=1)) as adb, \
             patch.object(session, 'close') as close:
            with self.assertRaises(HTTPException):
                session.start()
            close.assert_called_once()
            self.assertEqual(adb.call_args.args[0], 'push')

    def test_monitor_captures_configured_device_without_writes(self):
        raw = BytesIO()
        Image.new('RGB', (1280, 720), 'blue').save(raw, format='PNG')
        before = (self.configs/'probe.json').read_bytes()
        with patch.object(emulator_monitor.subprocess, 'run', return_value=SimpleNamespace(returncode=0, stdout=raw.getvalue())) as run:
            frame = emulator_monitor.capture('probe')
        self.assertEqual(run.call_args.args[0][1:], ['-s', 'test-serial', 'exec-out', 'screencap', '-p'])
        self.assertEqual((self.configs/'probe.json').read_bytes(), before)
        with Image.open(BytesIO(frame)) as image:
            self.assertEqual(image.format, 'JPEG')
            self.assertEqual(image.size, (640, 360))

    def test_monitor_rejects_missing_config_and_handles_timeout(self):
        from fastapi import HTTPException
        with patch.object(emulator_monitor.subprocess, 'run') as run:
            with self.assertRaises(HTTPException) as error:
                emulator_monitor.capture('missing')
            self.assertEqual(error.exception.status_code, 404)
            run.assert_not_called()
        with patch.object(emulator_monitor.subprocess, 'run', side_effect=subprocess.TimeoutExpired('adb', 5)):
            with self.assertRaises(HTTPException) as error:
                emulator_monitor.capture('probe')
            self.assertEqual(error.exception.status_code, 504)
        with self.assertRaises(HTTPException):
            emulator_monitor.capture('../escape')
