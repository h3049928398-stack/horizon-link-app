"""Capture noninteractive check/build output with bounded failure diagnostics."""
import argparse
from datetime import datetime
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import time

ROOT = Path(__file__).resolve().parents[2]


def log_counts(text):
    events = []
    for line in text.splitlines():
        try:
            event = json.loads(line)
        except ValueError:
            continue
        if isinstance(event, dict) and event.get('type') == 'testDone' and not event.get('hidden'):
            events.append(event)
    if events:
        return len(events), sum(bool(e.get('skipped')) for e in events)
    for pattern in [r'Ran (\d+) tests?', r'^# tests (\d+)', r'(\d+) native bridge scenarios passed']:
        match = re.search(pattern, text, re.M)
        if match:
            skipped = re.search(r'skipped=(\d+)|^# skipped (\d+)', text, re.M)
            return int(match[1]), int(skipped[1] or skipped[2]) if skipped else 0
    return None, None


def run_logged(name, command, cwd, folder):
    safe_name = re.sub(r'[^A-Za-z0-9_-]', '_', name)
    path = folder / (safe_name + '.log')
    start = time.perf_counter()
    secrets = [os.environ[k] for k in ('HL_STORE_PASSWORD', 'HL_KEY_PASSWORD') if os.environ.get(k)]
    try:
        with path.open('w', encoding='utf-8') as log:
            process = subprocess.Popen(command, cwd=cwd, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                                       encoding='utf-8', errors='replace')
            with process.stdout:
                for line in process.stdout:
                    for secret in secrets:
                        line = line.replace(secret, '<redacted>')
                    log.write(line)
            code = process.wait()
    except OSError as error:
        path.write_text(str(error), encoding='utf-8')
        code = 127
    text = path.read_text(encoding='utf-8')
    count, skipped = log_counts(text)
    result = {'name': name, 'exit_code': code, 'seconds': round(time.perf_counter()-start, 2),
              'tests': count, 'skipped': skipped, 'log_bytes': path.stat().st_size,
              'log': str(path.relative_to(ROOT)) if path.is_relative_to(ROOT) else str(path)}
    print(json.dumps(result, ensure_ascii=False), flush=True)
    if code:
        errors = []
        for line in text.splitlines():
            try:
                event = json.loads(line)
            except ValueError:
                continue
            if isinstance(event, dict) and event.get('type') == 'error':
                errors.append(event.get('error', ''))
        print(('\n'.join(errors) if errors else '\n'.join(text.splitlines()[-30:]))[-6000:], flush=True)
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--name', required=True)
    parser.add_argument('--cwd', default='.')
    parser.add_argument('command', nargs=argparse.REMAINDER)
    args = parser.parse_args()
    command = args.command[1:] if args.command[:1] == ['--'] else args.command
    if not command:
        parser.error('Expected command after --')
    folder = ROOT / 'artifacts/verification' / (datetime.now().strftime('%Y%m%d-%H%M%S-%f') + '-' + str(os.getpid()))
    folder.mkdir(parents=True)
    result = run_logged(args.name, command, Path(args.cwd).resolve(), folder)
    (folder / 'summary.json').write_text(json.dumps(result, ensure_ascii=False, indent=2)+'\n', encoding='utf-8')
    return result['exit_code']


if __name__ == '__main__':
    sys.exit(main())
