import base64
import hashlib
import json
import pathlib
import struct
import tempfile
import unittest
from flex_grid_checkpoint_audit import read_windows, summarize


class FlexGridCheckpointAuditTests(unittest.TestCase):
    def test_consistent_and_irregular_bar_evidence(self):
        beats = [-1.0] * 500
        bars = [-1.0] * 500
        for i in range(10, 490, 25):
            beats[i] = 1
        for i in range(10, 490, 100):
            bars[i] = 1
        good = summarize(beats, bars)
        self.assertEqual(good["barBeatSpacings"], {4: 4})
        self.assertFalse(good["requiresReview"])
        bars[85] = 1
        bad = summarize(beats, bars)
        self.assertTrue(bad["requiresReview"])
        self.assertEqual(bad["barBeatSpacings"], {1: 1, 3: 1, 4: 3})

    def test_window_digest_mismatch(self):
        with tempfile.TemporaryDirectory() as root:
            folder = pathlib.Path(root)
            w = dict(index=0, start=-6, logits=base64.b64encode(struct.pack("<3000f", *([1.0]*3000))).decode())
            canonical = json.dumps(w, sort_keys=True, separators=(",", ":")).replace("/", "\\/")
            envelope = dict(audio={"frameCount": 44100, "sampleRate": 44100, "channels": 2, "sha256": "a"*64},
                            inferenceID="b"*64, window=w, digest=hashlib.sha256(canonical.encode()).hexdigest())
            path = folder / "window-0.json"
            path.write_text(json.dumps(envelope))
            _, _, beats, bars = read_windows(folder)
            self.assertEqual((len(beats), len(bars)), (51, 51))
            envelope["digest"] = "0"*64
            path.write_text(json.dumps(envelope))
            with self.assertRaisesRegex(ValueError, "digest mismatch"):
                read_windows(folder)


if __name__ == "__main__":
    unittest.main()
