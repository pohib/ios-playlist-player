import unittest
from scripts.release import Commit, bump_version, classify, version_string

class ReleaseVersionTests(unittest.TestCase):
    def test_patch_for_fix(self):
        self.assertEqual(classify(Commit("fix(player): repair queue", ""))[0], "patch")
    def test_minor_for_feature(self):
        self.assertEqual(classify(Commit("feat: add equalizer presets", ""))[0], "minor")
    def test_major_for_breaking_change(self):
        self.assertEqual(classify(Commit("feat!: replace storage format", ""))[0], "major")
        self.assertEqual(classify(Commit("refactor: api", "BREAKING CHANGE: new API"))[0], "major")
    def test_explicit_bump_levels(self):
        self.assertEqual(classify(Commit("bump:minor", ""))[0], "minor")
        self.assertEqual(classify(Commit("bump:major", ""))[0], "major")
        self.assertEqual(classify(Commit("bump", ""))[0], "patch")
    def test_non_release_commit(self):
        self.assertIsNone(classify(Commit("docs: update README", ""))[0])
        self.assertIsNone(classify(Commit("ci(release): automate publishing", ""))[0])
    def test_version_arithmetic(self):
        self.assertEqual(version_string(bump_version((1, 2, 4), "patch")), "1.2.5")
        self.assertEqual(version_string(bump_version((1, 2, 4), "minor")), "1.3.0")
        self.assertEqual(version_string(bump_version((1, 2, 4), "major")), "2.0.0")

if __name__ == "__main__":
    unittest.main()
