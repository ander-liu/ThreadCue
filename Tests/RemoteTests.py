"""Exercise the remote reader on a local disposable fixture. No ssh required."""
import json
import os
from pathlib import Path
import sqlite3
import subprocess
import sys
from tempfile import TemporaryDirectory
from uuid import uuid4

with TemporaryDirectory() as tmp:
    root = Path(tmp).resolve()
    (root / 'sessions').mkdir()
    tid = str(uuid4())
    record = root / 'sessions' / f'rollout-{tid}.jsonl'
    with sqlite3.connect(root / 'state_5.sqlite') as db:
        db.execute('CREATE TABLE threads(id TEXT, rollout_path TEXT, title TEXT, name TEXT)')
        db.execute('INSERT INTO threads VALUES (?,?,?,?)', (tid, str(record), '目标', '标题'))
    items = [
        {'type': 'task_started'},
        {'type': 'user_message', 'message': 'TOO_OLD'},
        {'type': 'task_complete', 'last_agent_message': 'TOO_OLD'},
        {'type': 'task_started'},
        {'type': 'task_complete', 'last_agent_message': 'before user@example.invalid /home/demo/PRIVATE 192.0.2.1'},
        {'type': 'task_started'},
        {'type': 'item_completed', 'item': {'type': 'UserMessage', 'content': [{'text': '比较结果'}]}},
        {'type': 'item_completed', 'item': {'type': 'CommandExecution', 'command': 'PRIVATE', 'aggregated_output': 'PRIVATE'}},
        {'type': 'item_completed', 'item': {'type': 'Reasoning', 'raw_content': 'PRIVATE'}},
        {'type': 'task_complete', 'last_agent_message': '已经通过测试。'},
    ]
    with record.open('w') as f:
        for payload in items:
            print(json.dumps(dict(timestamp='2026-12-22T14:00:00.100Z', type='event_msg', payload=payload)),file=f)
        f.write('{"type":"event_msg","pay')
    def run():
        return subprocess.run([sys.executable, '-B', str(Path(__file__).resolve().parents[1] / 'remote.py'), tid],
                              env=dict(os.environ, CODEX_HOME=str(root)), capture_output=True, text=True)
    result = run()
    assert result.returncode == 0 and 'PRIVATE' not in result.stdout
    data = json.loads(result.stdout)
    assert data['id'] == tid and len(data['rows']) == 6
    for hidden in ('TOO_OLD', 'user@example.invalid', '192.0.2.1'):
        assert hidden not in result.stdout
    assert 'before' in result.stdout
    assert data['rows'][-1]['payload']['last_agent_message'] == '已经通过测试。'
    with sqlite3.connect(root / 'state_5.sqlite') as db:
        db.execute("UPDATE threads SET rollout_path=?", (str(root / f'{tid}.jsonl'),))
    assert run().returncode != 0
    print('PASS remote fixture, path validation, output filtering, incomplete record')
