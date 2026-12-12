import json
import unittest

import benchmark


class RecommendationBenchmarkTests(unittest.TestCase):
    catalogue = {
        "seed": {"id": 1},
        "tracks": [{"id": identifier} for identifier in range(2, 14)],
        "scenarios": [{"name": "base"}, {"name": "recent"}],
    }

    def capture(self, base=range(2, 14), recent=range(2, 14)):
        return "\n".join(
            json.dumps({"scenario": name, "result": [{"id": identifier} for identifier in identifiers]})
            for name, identifiers in (("base", base), ("recent", recent))
        )

    def test_rank_mismatch_is_a_confirmed_difference(self):
        archive = self.capture()
        host = self.capture(recent=[3, 2, *range(4, 14)])
        comparison = benchmark.recommendation_order_comparison(archive, host, self.catalogue)
        self.assertEqual(comparison["status"], "different")
        self.assertIn("1 of 2", comparison["evidence"])
        self.assertEqual(comparison["scenarios"][1]["tdj1"][0], 2)
        self.assertEqual(comparison["scenarios"][1]["generik"][0], 3)

    def test_matching_top_tens_leave_the_visible_case_open(self):
        archive = self.capture()
        host = self.capture(base=[*range(2, 12), 13, 12])
        comparison = benchmark.recommendation_order_comparison(archive, host, self.catalogue)
        self.assertEqual(comparison["status"], "unverified")

    def test_incomplete_or_invalid_captures_are_rejected(self):
        archive = self.capture()
        for host in (archive.splitlines()[0], self.capture(base=range(2, 11)),
                     self.capture(base=[2, 2, *range(3, 13)]), self.capture(base=[99, *range(3, 14)])):
            with self.subTest(host=host), self.assertRaises(ValueError):
                benchmark.recommendation_order_comparison(archive, host, self.catalogue)


if __name__ == "__main__":
    unittest.main()
