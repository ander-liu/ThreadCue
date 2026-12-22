"""Read only one selected Codex thread. Run via ssh with this script on stdin."""
from collections import deque
import json
import os
from pathlib import Path
import re
import sqlite3
import sys
import uuid


def snippet(text, limit):
    text = re.sub(r"(?s)```.*?(?:```|$)", " ", text or "")
    text = re.sub(r"(?is)-----BEGIN [^-]*PRIVATE KEY-----.*?(?:-----END [^-]*PRIVATE KEY-----|$)", "[hidden]", text)
    text = re.sub(r"(?i)https?://\S+|/(?:Users|home)/\S+|\bBearer\s+\S+|\b(?:gh[pousr]_|github_pat_|sk-)[\w-]+|\b[\w.%+-]+@[\w.-]+\.[a-z]{2,}\b|\b(?:\d{1,3}\.){3}\d{1,3}\b", "[hidden]", text)
    text = re.sub(r"""(?i)\b(?:[a-z0-9_]*(?:token|password|secret|api[_-]?key)|authorization|cookie)\b["']?\s*[:=]\s*[^\n,;]+""", "[hidden]", text)
    if len(text) > limit:
        text = text[:limit * 2 // 3] + " […] " + text[-(limit // 3):]
    return text


def collect(root, tid):
    db = sqlite3.connect((root / 'state_5.sqlite').as_uri() + '?mode=ro', uri=True, timeout=1)
    try:
        columns = {c[1] for c in db.execute('PRAGMA table_info(threads)')}
        name_column = 'name' if 'name' in columns else 'NULL'
        active = ' AND archived=0' if 'archived' in columns else ''
        path, title, name = db.execute(
            'SELECT rollout_path,title,' + name_column + ' FROM threads WHERE id=?' + active, (tid,)
        ).fetchone()
    finally:
        db.close()
    path = Path(path).resolve()
    if root / 'sessions' not in path.parents or path.suffix != '.jsonl' or tid not in path.name:
        raise ValueError('unexpected transcript path')

    previous, current = deque(maxlen=80), deque(maxlen=80)
    with path.open('rb') as f:
        size = f.seek(0, 2)
        f.seek(max(0, size - 12_000_000))
        for line in f:
            if not line.endswith(b'\n') or b'"event_msg"' not in line[:110] or len(line) > 4_000_000:
                continue
            try:
                event = json.loads(line)
            except ValueError:
                continue
            if event.get('type') != 'event_msg':
                continue
            p = event.get('payload', {})
            kind = p.get('type')
            out = dict(type=kind)
            if kind in ('task_started', 'turn_started'):
                previous, current = current, deque(maxlen=80)
            elif kind == 'item_completed':
                i = p.get('item', {})
                what = i.get('type')
                item = dict(type=what)
                if what in ('UserMessage', 'AgentMessage'):
                    text = ' '.join(t.get('text', '') for t in i.get('content', []) if isinstance(t, dict))
                    item['content'] = [dict(text=snippet(text, 600 if what == 'UserMessage' else 1000))]
                    if i.get('phase') in ('final_answer', 'commentary'):
                        item['phase'] = i['phase']
                elif what not in ('CommandExecution', 'FileChange', 'Extension', 'McpToolCall', 'ImageView'):
                    continue
                out['item'] = item
            elif kind in ('user_message', 'agent_message'):
                out['message'] = snippet(p.get('message'), 600 if kind == 'user_message' else 1000)
            elif kind in ('task_complete', 'turn_complete'):
                out['last_agent_message'] = snippet(p.get('last_agent_message'), 1000)
            elif kind not in ('turn_aborted', 'task_aborted'):
                continue
            current.append(dict(timestamp=event['timestamp'], type='event_msg', payload=out))
    return dict(id=tid, goal=snippet(title, 420), name=snippet(name, 90), rows=list(previous) + list(current))


if __name__ == '__main__':
    root = Path(os.environ.get('CODEX_HOME', '~/.codex')).expanduser().resolve()
    print(json.dumps(collect(root, str(uuid.UUID(sys.argv[1]))), ensure_ascii=False))
