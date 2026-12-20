#!/usr/bin/env python3
import json
import os
from pathlib import Path
import sys
import tempfile
import unittest
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import build_traceability as trace


class TraceabilityTests(unittest.TestCase):
    def test_override_uses_current_results_and_missing_is_unrecorded(self):
        with tempfile.TemporaryDirectory() as td:
            path = Path(td) / 'results.json'
            path.write_text(json.dumps({'CITYDATA': 'FAIL', 'MDC': 'PASS'}))
            with patch.dict(os.environ, {'TRACE_GATE_LOG': str(path)}):
                states = trace.suite_states()
            self.assertEqual(states['CITYDATA'], 'FAIL')
            self.assertEqual(states['MDC'], 'PASS')
            self.assertEqual(states['MRT'], 'UNRECORDED')
            _, problems = trace.verify_evidence(states)
            self.assertTrue(any('CITYDATA' in p for p in problems))
            self.assertTrue(any('MRT' in p for p in problems))

    def test_bad_override_does_not_inherit_a_passing_snapshot(self):
        with patch.dict(os.environ, {'TRACE_GATE_LOG': '/nonexistent/trace-test.json'}):
            self.assertTrue(all(x == 'UNRECORDED' for x in trace.suite_states().values()))


if __name__ == '__main__':
    unittest.main()
