import unittest
from scripts.release import Commit, bump_version, classify, localize_subject, version_string

class ReleaseVersionTests(unittest.TestCase):
    def test_patch_for_fix(self):
        self.assertEqual(classify(Commit("fix(player): repair queue", ""))[0], "patch")
    def test_feature_is_patch_by_default(self):
        self.assertEqual(classify(Commit("feat: add equalizer presets", ""))[0], "patch")
    def test_major_for_breaking_change(self):
        self.assertEqual(classify(Commit("feat!: replace storage format", ""))[0], "major")
        self.assertEqual(classify(Commit("refactor: api", "BREAKING CHANGE: new API"))[0], "major")
    def test_explicit_bump_levels(self):
        self.assertEqual(classify(Commit("bump:minor", ""))[0], "minor")
        self.assertEqual(classify(Commit("feat: add major player feature\\n\\nbump:minor", ""))[0], "minor")
        self.assertEqual(classify(Commit("bump:major", ""))[0], "major")
        self.assertEqual(classify(Commit("bump", ""))[0], "patch")
    def test_non_release_commit(self):
        self.assertIsNone(classify(Commit("docs: update README", ""))[0])
        self.assertIsNone(classify(Commit("ci(release): automate publishing", ""))[0])
    def test_english_commit_subject_is_localized(self):
        result = classify(Commit(
            "fix(settings): clear installer error when installation method changes", ""
        ))
        self.assertEqual(result[1], "Fixed")
        self.assertEqual(
            result[2],
            "Сообщение об ошибке установщика скрывается при смене способа установки."
        )

    def test_generic_english_subject_never_leaks_into_changelog(self):
        self.assertEqual(
            localize_subject("fix(player): repair queue handling", "fix", "Fixed"),
            "Исправлена работа раздела плеера."
        )
        self.assertEqual(
            classify(Commit("fix(release): keep changelog and timer UI localized", ""))[2],
            "Возвращена русификация журнала изменений; исправлено отображение таймера."
        )
        self.assertEqual(
            localize_subject("Исправлена работа очереди", "fix", "Fixed"),
            "Исправлена работа очереди"
        )

    def test_version_arithmetic(self):
        self.assertEqual(version_string(bump_version((1, 2, 4), "patch")), "1.2.5")
        self.assertEqual(version_string(bump_version((1, 2, 4), "minor")), "1.3.0")
        self.assertEqual(version_string(bump_version((1, 2, 4), "major")), "2.0.0")

if __name__ == "__main__":
    unittest.main()
