#!/usr/bin/env python3
"""Exercise verify.sh's actual result wrapper with fake engine outcomes."""
import os
from pathlib import Path
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[3]


class RuntimeGateTests(unittest.TestCase):
    def test_terminal_result_and_process_exit(self):
        text = (ROOT / 'tools/verify.sh').read_text()
        function = text[text.index('run_gd() {'):text.index('\n# The character, face', text.index('run_gd() {'))]
        with tempfile.TemporaryDirectory() as td:
            fake = Path(td) / 'godot'
            fake.write_text('#!/bin/bash\nprintf "%s\\n" "$MOCK_OUTPUT"\nexit "$MOCK_STATUS"\n')
            fake.chmod(0o755)
            for output, status, expected in [
                ('ARMS RESULT PASS checks=6', '0', '0'),
                ('ARMS RESULT PASS checks=6', '1', '1'),
                ('ARMS RESULT PASS checks=6\nARMS RESULT FAIL checks=6 fails=1', '0', '1'),
                ('ARMS PASS only_a_subcheck', '0', '1'),
                ('ARMS RESULT PASS checks=6\n' + 'x'*60000, '0', '0'),
            ]:
                with self.subTest(status=status, prefix=output[:40]):
                    env = dict(os.environ, GODOT=str(fake), MOCK_OUTPUT=output, MOCK_STATUS=status)
                    shell = 'set -uo pipefail\nFAIL=0\ndeclare -A GATE_RESULTS=()\n' + function + '\nrun_gd fake.gd ARMS 10\necho VERDICT=$FAIL STATUS=${GATE_RESULTS[ARMS]}\n'
                    result = subprocess.run(['bash', '-c', shell], cwd=ROOT, env=env,
                                            capture_output=True, text=True)
                    self.assertEqual(result.returncode, 0, result.stderr)
                    self.assertIn('VERDICT=' + expected, result.stdout)
                    self.assertIn('STATUS=' + ('PASS' if expected == '0' else 'FAIL'), result.stdout)


if __name__ == '__main__':
    unittest.main()
