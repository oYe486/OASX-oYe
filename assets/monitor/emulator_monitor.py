"""Read-only emulator capture; never constructs backend device/config objects."""
from io import BytesIO
from pathlib import Path
import os
import secrets
import socket
import struct
import tempfile
import zipfile
import hashlib
import importlib
import importlib.util
import subprocess
import sys
import threading
import time

from fastapi import HTTPException
from PIL import Image
import monitor_config as configs


_CODEC_LOCK = threading.Lock()
_CODEC_DIRECTORY = None


def load_video_codec():
    """Keep the decoder frontend-owned; do not install into backend Python."""
    global _CODEC_DIRECTORY
    with _CODEC_LOCK:
        try:
            return importlib.import_module('av')
        except ImportError:
            if sys.version_info[:2] != (3, 10):
                raise RuntimeError('此视频解码包需要 Python 3.10，其他版本请提供 PyAV')
            wheel = Path(__file__).with_name('av-16.1.0-cp310-cp310-win_amd64.whl')
            digest = hashlib.sha256(wheel.read_bytes()).hexdigest()
            if digest != '358ab910fef3c5a806c55176f2b27e5663b33c4d0a692dafeb049c6ed71f8aff':
                raise RuntimeError('视频解码包校验失败')
            _CODEC_DIRECTORY = tempfile.TemporaryDirectory(prefix='oasx-monitor-codec-', ignore_cleanup_errors=True)
            with zipfile.ZipFile(wheel) as archive:
                archive.extractall(_CODEC_DIRECTORY.name)
            sys.path.insert(0, _CODEC_DIRECTORY.name)
            return importlib.import_module('av')


def receive_exact(connection, size, stop, process):
    """An idle screen is healthy; timeouts only allow cancellation checks."""
    data = bytearray()
    while len(data) < size:
        if stop.is_set():
            raise InterruptedError('Monitor closed')
        try:
            chunk = connection.recv(size - len(data))
        except socket.timeout:
            if process is not None and process.poll() is not None:
                raise ConnectionError('模拟器视频服务已退出')
            continue
        if not chunk:
            raise ConnectionError('ADB 视频连接已关闭')
        data.extend(chunk)
    return bytes(data)


def adb_binary():
    """Resolve the installed package even when Python runs from a venv."""
    spec = importlib.util.find_spec('adbutils')
    if spec is not None and spec.origin:
        binary = Path(spec.origin).parent / 'binaries' / 'adb.exe'
        if binary.is_file():
            return binary
    binary = Path(sys.executable).parent / 'Lib/site-packages/adbutils/binaries/adb.exe'
    if binary.is_file():
        return binary
    raise HTTPException(503, detail='未找到后端 ADB 程序')


def device_target(name):
    _, path = configs.config_path(name)
    if not path.is_file():
        raise HTTPException(404, detail='配置不存在')
    data = configs.parse_json(path.read_bytes())
    serial = str(data.get('script', {}).get('device', {}).get('serial', '')).strip().replace('：', ':')
    if serial.isdecimal() and 0 < int(serial) < 65536:
        serial = '127.0.0.1:' + serial
    if not serial or serial == 'auto' or serial.startswith('-'):
        raise HTTPException(400, detail='请在配置中指定模拟器端口或序列号')
    return str(adb_binary()), serial


def capture(name):
    binary, serial = device_target(name)
    try:
        result = subprocess.run(
            [str(binary), '-s', serial, 'exec-out', 'screencap', '-p'],
            capture_output=True, timeout=5,
            creationflags=getattr(subprocess, 'CREATE_NO_WINDOW', 0))
        if result.returncode or not result.stdout.startswith(b'\x89PNG\r\n\x1a\n'):
            raise HTTPException(503, detail='模拟器画面暂不可用，请检查连接')
        with Image.open(BytesIO(result.stdout)) as frame:
            frame.thumbnail((640, 640))
            output = BytesIO()
            frame.convert('RGB').save(output, format='JPEG', quality=75)
        return output.getvalue()
    except subprocess.TimeoutExpired as exc:
        raise HTTPException(504, detail='模拟器截图超时，正在重试') from exc


class MonitorSession:
    """One isolated, view-only scrcpy session; buffer only the newest frame."""
    def __init__(self, name):
        self.binary, self.serial = device_target(name)
        self.stop = threading.Event()
        self.changed = threading.Condition()
        self.frame = None
        self.sequence = 0
        self.error = None
        self.process = None
        self.port = None
        self.thread = None
        self.video_socket = None
        self.codec_module = None
        self.server_log = []
        self.scid = secrets.token_hex(4)
        # scrcpy requires a non-negative signed 31-bit session id.
        self.scid = f'{int(self.scid, 16) & 0x7fffffff:08x}'

    def adb(self, *args):
        return subprocess.run([self.binary, '-s', self.serial, *args],
            capture_output=True, timeout=5,
            creationflags=getattr(subprocess, 'CREATE_NO_WINDOW', 0))

    def start(self):
        try:
            self.codec_module = load_video_codec()
            jar = Path(__file__).with_name('scrcpy-server-v3.3.4')
            remote = '/data/local/tmp/oasx-monitor-server-v3.3.4.jar'
            if self.adb('push', str(jar), remote).returncode:
                raise RuntimeError('无法连接配置的 ADB 端口')
            forwarded = self.adb('forward', 'tcp:0', 'localabstract:scrcpy_' + self.scid)
            if forwarded.returncode:
                raise RuntimeError('无法建立 ADB 视频通道')
            self.port = int(forwarded.stdout.strip())
            self.process = subprocess.Popen([
                self.binary, '-s', self.serial, 'shell',
                'CLASSPATH=' + remote, 'app_process', '/',
                'com.genymobile.scrcpy.Server', '3.3.4',
                'scid=' + self.scid, 'log_level=info', 'max_size=640',
                'max_fps=12', 'video_bit_rate=1000000', 'tunnel_forward=true',
                'audio=false', 'control=false', 'send_device_meta=false',
                'send_dummy_byte=true', 'send_codec_meta=false', 'send_frame_meta=true',
                'cleanup=false', 'power_on=false'],
                stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                creationflags=getattr(subprocess, 'CREATE_NO_WINDOW', 0))
            ready = threading.Event()
            def read_log():
                for line in self.process.stdout:
                    self.server_log.append(line.decode('utf-8', errors='replace').strip())
                    self.server_log[:] = self.server_log[-20:]
                    if b'Device:' in line:
                        ready.set()
                ready.set()
            threading.Thread(target=read_log, daemon=True).start()
            if not ready.wait(5) or self.process.poll() is not None:
                raise RuntimeError('模拟器视频编码服务启动失败')
            self.thread = threading.Thread(target=self.decode, daemon=True)
            self.thread.start()
            deadline = time.monotonic() + 8
            with self.changed:
                while self.frame is None and self.error is None:
                    remaining = deadline - time.monotonic()
                    if remaining <= 0:
                        raise RuntimeError('等待模拟器视频超时')
                    self.changed.wait(remaining)
            if self.error:
                raise RuntimeError(self.error)
            return self
        except Exception as exc:
            self.close()
            raise HTTPException(503, detail=str(exc)) from exc

    def decode(self):
        # Decode complete scrcpy packets immediately, with no demuxer probing,
        # frame-thread queue, or parser waiting for the next video frame.
        connection = None
        try:
            av = self.codec_module
            codec = av.CodecContext.create('h264', 'r')
            codec.thread_count = 1
            codec.options = {'flags': 'low_delay'}
            deadline = time.monotonic() + 3
            while not self.stop.is_set():
                connection = socket.create_connection(('127.0.0.1', self.port), timeout=1)
                self.video_socket = connection
                connection.settimeout(.25)
                try:
                    dummy = connection.recv(1)
                except socket.timeout:
                    dummy = b''
                if dummy == b'\x00':
                    break
                connection.close()
                if time.monotonic() >= deadline:
                    raise ConnectionError('ADB 视频通道未就绪')
                self.stop.wait(.05)
            configuration = b''
            while not self.stop.is_set():
                header = receive_exact(connection, 12, self.stop, self.process)
                flags, size = struct.unpack('>QI', header)
                if not 0 < size <= 8 * 1024 * 1024:
                    raise RuntimeError('无效的视频包大小')
                payload = receive_exact(connection, size, self.stop, self.process)
                if flags & (1 << 63):
                    configuration = payload
                    continue
                packet = av.Packet(configuration + payload)
                configuration = b''
                for image in codec.decode(packet):
                    output = BytesIO()
                    image.to_image().save(output, format='JPEG', quality=75)
                    with self.changed:
                        self.frame = output.getvalue()
                        self.sequence += 1
                        self.changed.notify_all()
        except Exception as exc:
            if not self.stop.is_set():
                self.error = str(exc)
        finally:
            if connection is not None:
                connection.close()
            self.video_socket = None
            with self.changed:
                self.changed.notify_all()

    def close(self):
        self.stop.set()
        connection = self.video_socket
        if connection is not None:
            try:
                connection.shutdown(socket.SHUT_RDWR)
            except OSError:
                pass
        if self.process is not None:
            if self.process.poll() is None:
                self.process.terminate()
            try:
                self.process.wait(timeout=2)
            except subprocess.TimeoutExpired:
                self.process.kill()
                self.process.wait(timeout=2)
            self.process.stdout.close()
        if self.port is not None:
            try:
                self.adb('forward', '--remove', f'tcp:{self.port}')
            except (OSError, subprocess.TimeoutExpired):
                pass
        if self.thread is not None:
            self.thread.join(timeout=4)
