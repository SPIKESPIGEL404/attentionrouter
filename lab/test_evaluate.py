import unittest

from evaluate import score


class ScoringTests(unittest.TestCase):
    def test_only_first_timely_call_counts(self):
        times = [0, 3, 5, 7, 9, 12]
        trace = [{"t_ms": t, "action": "DELEGATE"} for t in times]
        result = score([[1, 5], [6, 6], [9, 9]], times, trace)
        self.assertEqual(result, {
            "calls": 6, "timely": 2, "missed": 1,
            "repeats": 1, "outside": 3, "delays_ms": [2, 0],
        })

    def test_incomplete_trace_cannot_appear_cheaper(self):
        with self.assertRaises(ValueError):
            score([], [0, 1], [{"t_ms": 0, "action": "WAIT"}])
