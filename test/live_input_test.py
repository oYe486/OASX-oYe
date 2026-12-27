"""Optional contract test with the local backend, no real device or configs."""
import json
import os
from pathlib import Path
import subprocess
import sys
import unittest
from uuid import uuid4

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'assets' / 'monitor'))
from live_input import ClickReader

ROOT = os.environ.get("OASX_TEST_BACKEND_ROOT")


@unittest.skipUnless(ROOT and os.name == "nt", "requires local Windows backend")
class LiveInput(unittest.TestCase):
    def test_profile_isolation_and_real_sampler(self):
        os.environ['OASX_BACKEND_ROOT'] = ROOT
        name = 'offline_' + uuid4().hex
        reader, other = ClickReader(name), ClickReader(name + '2')
        self.addCleanup(reader.close)
        self.addCleanup(other.close)
        code = """
import sys
from types import SimpleNamespace
from module.atom.click import RuleClick
from module.device.control import Control

area = (320, 400, 185, 66)
x,y = RuleClick(roi_front=area,roi_back=area,name='offline').coord()
class TestDevice(Control):
    def __init__(self):
        self.config=SimpleNamespace(config_name=sys.argv[1],
            script=SimpleNamespace(device=SimpleNamespace(control_method='test')))
        self.click_methods={'test':lambda x,y: None}
    def click_adb(self,*a):
        raise AssertionError('Unexpected device call')
    def handle_control_check(self, name): pass
TestDevice().click(x,y,control_name='offline')
"""
        subprocess.run([sys.executable, '-B', '-c', code, name], cwd=ROOT, check=True, timeout=20)
        event, = [json.loads(p) for p in reader.packets()]
        self.assertEqual(event['rect'], [320, 400, 185, 66])
        self.assertTrue(320 <= event['x'] < 505 and 400 <= event['y'] < 466)
        self.assertEqual(list(reader.packets()), [])
        self.assertEqual(list(other.packets()), [])


if __name__ == '__main__':
    unittest.main()
