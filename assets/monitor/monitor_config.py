"""Read selected config without importing backend models."""
import json
import os
from pathlib import Path
import re
from fastapi import HTTPException
CONFIG_ROOT = Path(os.environ['OASX_BACKEND_ROOT']) / 'config'
def config_path(name):
    name = str(name or '').strip()
    if (not name or name.endswith((' ', '.')) or re.search(r'[.<>:"/\\|?*\x00-\x1f]', name)
            or re.fullmatch(r'(?i:con|prn|aux|nul|com[1-9]|lpt[1-9])', name)):
        raise HTTPException(400, detail='Invalid config name')
    path = CONFIG_ROOT / (name + '.json')
    if path.resolve().parent != CONFIG_ROOT.resolve():
        raise HTTPException(400, detail='Invalid config path')
    return name, path
def parse_json(raw):
    try:
        data = json.loads(raw.decode('utf-8-sig'))
    except (ValueError, UnicodeError) as exc:
        raise HTTPException(400, detail='Invalid config JSON') from exc
    if not isinstance(data, dict):
        raise HTTPException(400, detail='Invalid config JSON')
    return data
