#!/usr/bin/env python3
"""Negative controls for the district capture wrapper, without a GPU."""
import os
from pathlib import Path
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[3]

# Mimic a renderer, including a large log to exercise the former pipefail/SIGPIPE bug.
FAKE = r'''#!/usr/bin/env python3
import os, struct, sys, zlib
mode = os.environ.get('MUTATION', '')
d = os.environ['DISTRICT']
if not (mode == 'missing' and d == 'foundry'):
    if mode == 'invalid' and d == 'foundry':
        data = b'not a png'
    else:
        def chunk(k, v): return struct.pack('>I', len(v)) + k + v + struct.pack('>I', zlib.crc32(k+v))
        data = (b'\x89PNG\r\n\x1a\n' + chunk(b'IHDR', struct.pack('>IIBBBBB', 2, 2, 8, 2, 0, 0, 0))
                + chunk(b'IDAT', zlib.compress(b'\x00' + b'\x80'*6 + b'\x00' + b'\x80'*6)) + chunk(b'IEND', b''))
    open(os.environ['SHOT_OUT'], 'wb').write(data)
print('SDCAP saved ' + os.environ['SHOT_OUT'])
if mode != 'render_fail' or d != 'foundry': print('SDCAP RESULT PASS district=' + d)
else: print('SDCAP RESULT FAIL district=' + d)
print('x' * 200000)
sys.exit(1 if mode == 'exit' and d == 'foundry' else 0)
'''


class CaptureWrapperTests(unittest.TestCase):
    def run_case(self, mutation):
        with tempfile.TemporaryDirectory() as td:
            fake = Path(td) / 'godot'
            fake.write_text(FAKE)
            fake.chmod(0o755)
            env = dict(os.environ, GODOT_BIN=str(fake), MUTATION=mutation)
            return subprocess.run(['bash', 'tools/pipeline/capture_districts.sh', str(Path(td) / 'out')],
                                  cwd=ROOT, env=env, capture_output=True, text=True)

    def test_success_with_large_output(self):
        result = self.run_case('')
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertIn('CAPTURE RESULT PASS 6/6', result.stdout)

    def test_mutations_fail(self):
        for mutation in ('exit', 'missing', 'invalid', 'render_fail'):
            with self.subTest(mutation=mutation):
                result = self.run_case(mutation)
                self.assertNotEqual(result.returncode, 0, result.stdout)
                self.assertIn('CAPTURE FAIL foundry', result.stdout)
                self.assertNotIn('CAPTURE RESULT PASS', result.stdout)


if __name__ == '__main__':
    unittest.main()
