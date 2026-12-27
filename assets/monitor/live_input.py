"""Read the selected local script's bounded Windows click feed, if available."""
import hashlib
import json
import mmap
import os
from pathlib import Path
import time

SLOTS, SIZE = 32, 4096


class ClickReader:
    def __init__(self, profile):
        self.buffer = None
        self.after = time.time_ns()
        if os.name == 'nt':
            root = os.path.normcase(str(Path(os.environ['OASX_BACKEND_ROOT']).resolve()))
            key = hashlib.sha256((root + '\0' + profile).encode()).hexdigest()
            try:
                self.buffer = mmap.mmap(-1, SLOTS * SIZE, tagname='Local\\OASX_clicks_' + key)
            except OSError:
                pass

    def packets(self):
        if self.buffer is None:
            return
        pending = []
        now = time.time_ns()
        for i in range(0, SLOTS * SIZE, SIZE):
            tag = self.buffer[i:i + 8]
            stamp = int.from_bytes(tag, 'little')
            if not max(self.after, now - 3000000000) < stamp <= now:
                continue
            slot = self.buffer[i:i + SIZE]
            if slot[:8] != tag or slot[-8:] != tag:
                continue
            raw = slot[8:-8].rstrip(b'\0')
            try:
                if json.loads(raw).get('ms') == stamp // 1000000:
                    pending.append((stamp, raw))
            except (ValueError, AttributeError, RecursionError):
                continue
        for self.after, raw in sorted(pending):
            yield raw

    def close(self):
        if self.buffer is not None:
            self.buffer.close()
