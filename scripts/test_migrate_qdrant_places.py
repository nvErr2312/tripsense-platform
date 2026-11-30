import importlib.util
from pathlib import Path
import subprocess
import tempfile
import unittest
from unittest.mock import Mock, patch
from urllib.error import HTTPError


SPEC = importlib.util.spec_from_file_location("migrate_qdrant_places", Path(__file__).with_name("migrate-qdrant-places.py"))
MODULE = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(MODULE)


def collection_meta(size=1536, distance="Cosine", nested=True):
    vectors = {"": {"size": size, "distance": distance}} if nested else {"size": size, "distance": distance}
    return {"status": "ok", "result": {"config": {"params": {"vectors": vectors}}}}


def scroll_page(points, offset=None):
    return {"status": "ok", "result": {"points": points, "next_page_offset": offset}}


class MigrateQdrantPlacesTest(unittest.TestCase):
    def test_dry_run_via_place_service_excludes_aliases_and_orphans(self):
        source = Mock()
        source.base_url = "https://source.example"
        source.get.return_value = collection_meta()
        source.post.return_value = scroll_page([
            {"id": "u1", "payload": {"placeId": "mongo-1"}},
            {"id": "u2", "payload": {"placeId": "provider-1"}},
            {"id": "u3", "payload": {"placeId": "orphan-1"}},
            {"id": "u4", "payload": {}},
        ])
        place = Mock()
        place.post.return_value = {
            "success": True,
            "data": [{"id": "mongo-1", "providerPlaceId": "provider-1"}],
        }

        report = MODULE.migrate(source, "tripsense_places", place_client=place, execute=False, progress=lambda _: None)

        self.assertFalse(report["execute"])
        self.assertEqual(report["summary"]["sourcePoints"], 4)
        self.assertEqual(report["summary"]["eligibleCanonicalPoints"], 1)
        self.assertEqual(report["summary"]["skippedAliasOrDuplicatePoints"], 1)
        self.assertEqual(report["summary"]["skippedOrphanOrUnresolvedPoints"], 1)
        self.assertEqual(report["summary"]["skippedInvalidPayloadPoints"], 1)
        self.assertEqual(report["summary"]["upsertedPoints"], 0)
        source.post.assert_called_once()
        self.assertIs(source.post.call_args.args[1]["with_vector"], False)

    def test_execute_creates_missing_collection_and_upserts_only_canonical_points(self):
        source = Mock()
        source.base_url = "https://source.example"
        source.get.return_value = collection_meta(size=4, distance="Cosine", nested=False)
        source.post.return_value = scroll_page([
            {"id": "u1", "payload": {"placeId": "id-1"}, "vector": [0.1, 0.2, 0.3, 0.4]},
            {"id": "u2", "payload": {"placeId": "id-1"}, "vector": [0.1, 0.2, 0.3, 0.4]},
            {"id": "u3", "payload": {"placeId": "orphan"}, "vector": [0.9, 0.8, 0.7, 0.6]},
        ])

        target = Mock()
        target.base_url = "https://target.example"
        not_found = HTTPError("https://target.example/collections/new_col", 404, "Not Found", {}, None)
        err_404 = MODULE.MigrateError("Qdrant GET failed with HTTP 404")
        err_404.__cause__ = not_found
        target.get.side_effect = err_404
        target.put.return_value = {"status": "ok"}
        target.post.return_value = {"status": "ok", "result": {"count": 1}}

        with tempfile.TemporaryDirectory() as directory:
            bson_file = Path(directory) / "places.bson"
            bson_file.write_bytes(b"placeholder")
            bsondump_out = '{"_id":{"$oid":"id-1"}}\n{"_id":{"$oid":"id-missing"}}\n'
            with patch("subprocess.run", return_value=subprocess.CompletedProcess(["bsondump"], 0, stdout=bsondump_out, stderr="")):
                report = MODULE.migrate(
                    source,
                    "tripsense_places",
                    target=target,
                    target_collection="new_col",
                    places_bson=bson_file,
                    execute=True,
                    progress=lambda _: None,
                )

        self.assertTrue(report["execute"])
        self.assertEqual(report["targetStatus"], "created")
        self.assertEqual(report["summary"]["eligibleCanonicalPoints"], 1)
        self.assertEqual(report["summary"]["skippedAliasOrDuplicatePoints"], 1)
        self.assertEqual(report["summary"]["skippedOrphanOrUnresolvedPoints"], 1)
        self.assertEqual(report["summary"]["missingCanonicalPlaceIdsCount"], 1)
        self.assertEqual(report["missingCanonicalPlaceIds"], ["id-missing"])
        self.assertEqual(report["summary"]["upsertedPoints"], 1)
        self.assertEqual(report["summary"]["verifiedTargetPoints"], 1)

        create_call = target.put.call_args_list[0]
        self.assertEqual(create_call.args[0], "/collections/new_col")
        self.assertEqual(create_call.args[1], {"vectors": {"size": 4, "distance": "Cosine"}})
        upsert_call = target.put.call_args_list[1]
        self.assertEqual(upsert_call.args[0], "/collections/new_col/points?wait=true")
        self.assertEqual(len(upsert_call.args[1]["points"]), 1)
        self.assertEqual(upsert_call.args[1]["points"][0]["id"], "u1")

    def test_refuses_migrating_to_same_source_and_target(self):
        source = Mock()
        source.base_url = "https://same.example"
        target = Mock()
        target.base_url = "https://same.example"
        with self.assertRaises(MODULE.MigrateError):
            MODULE.migrate(source, "tripsense_places", target=target, target_collection="tripsense_places", places_bson=Path("x"))

    def test_rejects_mismatched_target_vector_dimensions(self):
        target = Mock()
        target.get.return_value = collection_meta(size=768, distance="Cosine")
        with self.assertRaises(MODULE.MigrateError):
            MODULE.ensure_target_collection(target, "tripsense_places", {"size": 1536, "distance": "Cosine"})


if __name__ == "__main__":
    unittest.main()
