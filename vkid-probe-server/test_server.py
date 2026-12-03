import importlib.util
import pathlib
import unittest

SERVER_PATH = pathlib.Path(__file__).with_name("server.py")
SPEC = importlib.util.spec_from_file_location("vkid_probe_server", SERVER_PATH)
SERVER = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(SERVER)


class PayloadDiagnosticsTests(unittest.TestCase):
    def test_decodes_windows_1251_json(self):
        raw = '{"payload":[0,[1,{"title":"Проверка","playlist":{"list":[]}}]]}'.encode("cp1251")
        self.assertEqual(
            SERVER.decode_response_body(raw, "application/json; charset=windows-1251"),
            '{"payload":[0,[1,{"title":"Проверка","playlist":{"list":[]}}]]}',
        )

    def test_parses_vk_comment_wrapper(self):
        self.assertEqual(SERVER.parse_json_response('<!--{"payload":[0,[]]}-->'),
                         {"payload": [0, []]})

    def test_reports_nested_playlist_structure_without_track_values(self):
        parsed = {
            "payload": [
                0,
                [1, {
                    "playlist": {"list": [["private-track-data"]]},
                    "playlists": [{"list": [["private-track-data"], ["another-track"]]}],
                    "sectionId": "private-section-id",
                }],
            ]
        }
        summary = SERVER.summarize_legacy_payload(parsed)
        self.assertTrue(summary["payload_second_truthy"])
        self.assertEqual(summary["payload_section_keys"],
                         ["playlist", "playlists", "sectionId"])
        self.assertEqual(summary["playlist_list_items"], 1)
        self.assertEqual(summary["playlists_items"], 1)
        self.assertEqual(summary["playlists_total_list_items"], 2)
        self.assertNotIn("private-track-data", repr(summary))
        self.assertNotIn("private-section-id", repr(summary))

    def test_detects_empty_payload_permission_gate(self):
        summary = SERVER.summarize_legacy_payload({"payload": [0, []]})
        self.assertFalse(summary["payload_second_truthy"])
        self.assertEqual(summary["payload_second_items"], 0)
        self.assertNotIn("playlist_present", summary)


    def test_detects_public_audio_owner_marker_without_exposing_hash(self):
        body = """
        AudioUtils.followOwner(241688629, 'sensitive-hash-value')
        <div class="audio_item" data-audio="private-track-data"></div>
        """
        summary = SERVER.summarize_audio_owner_page(body)
        self.assertEqual(summary["audio_owner_markers"], 1)
        self.assertEqual(summary["html_audio_markers"], 1)
        self.assertNotIn("sensitive-hash-value", repr(summary))
        self.assertNotIn("private-track-data", repr(summary))

    def test_audio_owner_marker_absent(self):
        summary = SERVER.summarize_audio_owner_page("<html>login required</html>")
        self.assertEqual(summary["audio_owner_markers"], 0)
        self.assertEqual(summary["html_audio_markers"], 0)

    def test_handles_unexpected_payload_shape(self):
        summary = SERVER.summarize_legacy_payload({"payload": None})
        self.assertEqual(summary["payload_shape"], "NoneType")

    def test_qid_only_response_does_not_confirm_audio_access(self):
        summary = SERVER.summarize_legacy_payload({
            "payload": [0, [1, {"qid": "opaque-search-context"}]]
        })
        self.assertFalse(summary["audio_items_confirmed"])
        self.assertFalse(summary["playlist_present"])
        self.assertFalse(summary["playlists_present"])
        self.assertNotIn("opaque-search-context", repr(summary))

    def test_nonempty_playlist_confirms_audio_items(self):
        summary = SERVER.summarize_legacy_payload({
            "payload": [0, [1, {"playlist": {"list": [["track"] ]}}]]
        })
        self.assertTrue(summary["audio_items_confirmed"])
        self.assertEqual(summary["playlist_list_items"], 1)


if __name__ == "__main__":
    unittest.main()
