import unittest
from unittest.mock import patch
from scripts.release import Commit, bump_version, classify, localize_subject, prepend_changelog, version_string

class ReleaseVersionTests(unittest.TestCase):
    def test_patch_for_fix(self):
        with patch("scripts.release.app_code_changed", return_value=True):
            self.assertEqual(classify(Commit("fix(player): repair queue", ""))[0], "patch")
    def test_feature_is_patch_by_default(self):
        with patch("scripts.release.app_code_changed", return_value=True):
            self.assertEqual(classify(Commit("feat: add equalizer presets", ""))[0], "patch")
    def test_major_for_breaking_change(self):
        with patch("scripts.release.app_code_changed", return_value=True):
            self.assertEqual(classify(Commit("feat!: replace storage format", ""))[0], "major")
            self.assertEqual(classify(Commit("refactor: api", "BREAKING CHANGE: new API"))[0], "major")
    def test_tooling_only_change_does_not_create_app_release(self):
        with patch("scripts.release.app_code_changed", return_value=False):
            self.assertIsNone(classify(Commit("fix(release): improve changelog generation", ""))[0])
            self.assertEqual(classify(Commit("bump:minor", ""))[0], "minor")
    def test_explicit_bump_levels(self):
        self.assertEqual(classify(Commit("bump:minor", ""))[0], "minor")
        self.assertEqual(classify(Commit("feat: add major player feature", "bump:minor"))[0], "minor")
        self.assertEqual(classify(Commit("bump:major", ""))[0], "major")
        self.assertEqual(classify(Commit("bump", ""))[0], "patch")
    def test_non_release_commit(self):
        self.assertIsNone(classify(Commit("docs: update README", ""))[0])
        self.assertIsNone(classify(Commit("ci(release): automate publishing", ""))[0])
    def test_english_commit_subject_is_localized(self):
        with patch("scripts.release.app_code_changed", return_value=True):
            result = classify(Commit(
                "fix(settings): clear installer error when installation method changes", ""
            ))
        self.assertEqual(result[1], "Fixed")
        self.assertEqual(
            result[2],
            "Сообщение об ошибке установщика скрывается при смене способа установки."
        )

    def test_unknown_english_subject_is_preserved_instead_of_generic_text(self):
        self.assertEqual(
            localize_subject("fix(player): repair queue handling", "fix", "Fixed"),
            "repair queue handling"
        )
        with patch("scripts.release.app_code_changed", return_value=True):
            self.assertEqual(
                classify(Commit("fix(release): keep changelog and timer UI localized", ""))[2],
                "Возвращена русификация журнала изменений; исправлено отображение таймера."
            )
        self.assertEqual(
            localize_subject("Исправлена работа очереди", "fix", "Fixed"),
            "Исправлена работа очереди"
        )

    def test_russian_changelog_heading_accepts_release_notes(self):
        original = "\n".join(["# Журнал изменений", "", "## 1.5.4", "", "Старые заметки", ""])
        notes = "\n".join(["## 1.5.5", "", "### Добавлено", "- Новая функция.", ""])
        result = prepend_changelog(original, notes)
        self.assertTrue(result.startswith("\n".join(["# Журнал изменений", "", "## 1.5.5"])))
        self.assertNotIn("# Журнал изменений\n\n\n", result)
        self.assertIn("\n".join(["## 1.5.4", "", "Старые заметки"]), result)

    def test_english_changelog_heading_remains_supported(self):
        original = "\n".join(["# Changelog", "", "## 1.5.4", "", "Old notes", ""])
        notes = "\n".join(["## 1.5.5", "", "### Added", "- New feature.", ""])
        result = prepend_changelog(original, notes)
        self.assertTrue(result.startswith("\n".join(["# Changelog", "", "## 1.5.5"])))
        self.assertNotIn("# Changelog\n\n\n", result)
        self.assertIn("\n".join(["## 1.5.4", "", "Old notes"]), result)

    def test_changelog_without_supported_heading_fails_clearly(self):
        with self.assertRaises(SystemExit):
            prepend_changelog("## 1.5.4\n", "## 1.5.5\n")

    def test_version_arithmetic(self):
        self.assertEqual(version_string(bump_version((1, 2, 4), "patch")), "1.2.5")
        self.assertEqual(version_string(bump_version((1, 2, 4), "minor")), "1.3.0")
        self.assertEqual(version_string(bump_version((1, 2, 4), "major")), "2.0.0")

if __name__ == "__main__":
    unittest.main()
