#!/usr/bin/env python3
"""Migrate clean, canonical place vectors from a source Qdrant collection to a new target Qdrant collection."""

import argparse
from datetime import datetime, timezone
import importlib.util
import json
import os
from pathlib import Path
import re
import shlex
import subprocess
import sys
from urllib.error import HTTPError, URLError
from urllib.parse import quote
from urllib.request import Request, build_opener

SPEC = importlib.util.spec_from_file_location("qdrant_audit", Path(__file__).with_name("audit-qdrant-places.py"))
AUDIT = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(AUDIT)

COLLECTION_RE = re.compile(r"[A-Za-z0-9_.-]{1,128}")
ENV_KEYS = {"QDRANT_URL", "QDRANT_API_KEY", "QDRANT_PLACE_COLLECTION", "PLACE_SERVICE_URL"}


class MigrateError(Exception):
    pass


class QdrantClient(AUDIT.JsonClient):
    """HTTP client for Qdrant REST calls without exposing credentials or redirects."""

    def __init__(self, base_url, api_key="", timeout=30):
        super().__init__(base_url, api_key, timeout)
        self.opener = build_opener(AUDIT.NoRedirect())

    def call(self, method, path, body=None):
        headers = {"Content-Type": "application/json"}
        if self.api_key:
            headers["api-key"] = self.api_key
        data = json.dumps(body).encode("utf-8") if body is not None else None
        request = Request(self.base_url + path, data=data, headers=headers, method=method)
        try:
            with self.opener.open(request, timeout=self.timeout) as response:
                return json.load(response)
        except HTTPError as error:
            raise MigrateError(f"Qdrant {method} failed with HTTP {error.code}") from error
        except (URLError, TimeoutError, OSError, ValueError):
            raise MigrateError(f"Qdrant {method} failed (connection, timeout, or invalid JSON)") from None

    def get(self, path):
        return self.call("GET", path)

    def put(self, path, body):
        return self.call("PUT", path, body)

    def post(self, path, body):
        return self.call("POST", path, body)


def read_env_file(path, allowed_keys=ENV_KEYS):
    """Read whitelisted env vars from a dotenv file without shell execution."""
    values = {}
    if not path.is_file():
        raise MigrateError(f"Env file not found: {path}")
    for line in path.read_text(encoding="utf-8").splitlines():
        stripped = line.strip()
        if not stripped or stripped.startswith("#"):
            continue
        if stripped.startswith("export "):
            stripped = stripped[7:].strip()
        name, separator, raw_value = stripped.partition("=")
        name = name.strip()
        if not separator or name not in allowed_keys:
            continue
        try:
            parts = shlex.split(raw_value.strip(), comments=True)
        except ValueError:
            raise MigrateError(f"Invalid quoting for {name} in {path}") from None
        if len(parts) > 1:
            raise MigrateError(f"Quote the value for {name} in {path}")
        values[name] = parts[0] if parts else ""
    return values


def validate_collection(name):
    if not name or not COLLECTION_RE.fullmatch(name):
        raise MigrateError("Invalid collection name")
    return name


def extract_vector_spec(collection_response):
    """Extract unnamed vector (size, distance) from Qdrant collection metadata."""
    if not isinstance(collection_response, dict) or collection_response.get("status") != "ok":
        raise MigrateError("Qdrant returned an invalid collection metadata response")
    vectors = (
        collection_response.get("result", {})
        .get("config", {})
        .get("params", {})
        .get("vectors")
    )
    if not isinstance(vectors, dict):
        raise MigrateError("Qdrant collection vectors configuration is unavailable")
    spec = vectors.get("") if isinstance(vectors.get(""), dict) else vectors
    size = spec.get("size") if isinstance(spec, dict) else None
    distance = spec.get("distance") if isinstance(spec, dict) else None
    if not isinstance(size, int) or isinstance(size, bool) or size <= 0 or not isinstance(distance, str) or not distance:
        raise MigrateError("Qdrant collection vector size/distance is invalid")
    return {"size": size, "distance": distance}


def ensure_target_collection(target, collection, vector_spec):
    """Create target collection if missing, or verify existing vector spec matches."""
    encoded = quote(collection, safe="")
    try:
        existing = target.get(f"/collections/{encoded}")
    except MigrateError as error:
        cause = error.__cause__
        if not (isinstance(cause, HTTPError) and cause.code == 404):
            raise
        created = target.put(
            f"/collections/{encoded}",
            {"vectors": {"size": vector_spec["size"], "distance": vector_spec["distance"]}},
        )
        if not isinstance(created, dict) or created.get("status") != "ok":
            raise MigrateError("Failed to create target Qdrant collection")
        return "created"
    existing_spec = extract_vector_spec(existing)
    if (
        existing_spec["size"] != vector_spec["size"]
        or existing_spec["distance"].lower() != vector_spec["distance"].lower()
    ):
        raise MigrateError("Target collection vector size or distance does not match source")
    return "verified_existing"


def load_canonical_ids_from_bson(bson_path):
    """Load canonical MongoDB _id strings directly from a mongodump places.bson file."""
    if not bson_path.is_file():
        raise MigrateError(f"places.bson not found: {bson_path}")
    try:
        proc = subprocess.run(
            ["bsondump", "--quiet", str(bson_path)],
            check=True,
            capture_output=True,
            text=True,
        )
    except FileNotFoundError:
        raise MigrateError("bsondump CLI is required when using --places-bson") from None
    except subprocess.CalledProcessError:
        raise MigrateError("bsondump failed to read places.bson") from None

    canonical = set()
    aliases = set()
    for line in proc.stdout.splitlines():
        if not line.strip():
            continue
        doc = json.loads(line)
        raw_id = doc.get("_id")
        if isinstance(raw_id, dict) and "$oid" in raw_id:
            raw_id = raw_id["$oid"]
        if isinstance(raw_id, str) and raw_id.strip():
            cid = raw_id.strip()
            canonical.add(cid)
            ppid = doc.get("providerPlaceId")
            if isinstance(ppid, str) and ppid.strip() and ppid.strip() != cid:
                aliases.add(ppid.strip())
    return canonical, aliases


def load_canonical_ids_from_place_service(place_client, candidate_ids, progress=print):
    """Resolve only canonical Mongo _ids (excluding providerPlaceId aliases) via place-service."""
    canonical = set()
    aliases = set()
    for start in range(0, len(candidate_ids), 100):
        batch = candidate_ids[start:start + 100]
        try:
            response = place_client.post("/api/places/batch-snapshots", batch)
        except AUDIT.AuditError as error:
            raise MigrateError(str(error)) from None
        if not isinstance(response, dict) or response.get("success") is not True or not isinstance(response.get("data"), list):
            raise MigrateError("Place lookup returned an invalid response")
        for snapshot in response["data"]:
            if not isinstance(snapshot, dict) or not isinstance(snapshot.get("id"), str) or not snapshot["id"].strip():
                raise MigrateError("Place returned an invalid snapshot")
            cid = snapshot["id"].strip()
            canonical.add(cid)
            ppid = snapshot.get("providerPlaceId")
            if isinstance(ppid, str) and ppid.strip() and ppid.strip() != cid:
                aliases.add(ppid.strip())
        progress(f"Place: verified {min(start + 100, len(candidate_ids))}/{len(candidate_ids)} candidate IDs")
    return canonical, aliases


def scroll_source_points(source, collection, include_vectors, progress=print):
    """Scroll all points from source Qdrant collection."""
    encoded = quote(collection, safe="")
    points = []
    seen_ids = set()
    seen_offsets = set()
    offset = None
    while True:
        body = {
            "limit": 100,
            "with_payload": True,
            "with_vector": include_vectors,
        }
        if offset is not None:
            body["offset"] = offset
        response = source.post(f"/collections/{encoded}/points/scroll", body)
        if not isinstance(response, dict) or response.get("status") != "ok":
            raise MigrateError("Source Qdrant did not return a successful scroll response")
        result = response.get("result")
        if not isinstance(result, dict) or not isinstance(result.get("points"), list):
            raise MigrateError("Invalid source Qdrant scroll structure")
        for point in result["points"]:
            if not isinstance(point, dict) or "id" not in point:
                raise MigrateError("Invalid point in source Qdrant")
            pid = str(point["id"])
            if pid in seen_ids:
                raise MigrateError("Duplicate point encountered during Qdrant scroll")
            seen_ids.add(pid)
            points.append(point)
        progress(f"Source Qdrant: scanned {len(points)} points")
        offset = result.get("next_page_offset")
        if offset is None:
            break
        if not isinstance(offset, (str, int)) or isinstance(offset, bool) or str(offset) in seen_offsets:
            raise MigrateError("Invalid or repeated Qdrant scroll offset")
        seen_offsets.add(str(offset))
    return points


def normalize_vector(vector):
    if isinstance(vector, list):
        return vector
    if isinstance(vector, dict) and isinstance(vector.get(""), list):
        return vector[""]
    return None


def migrate(
    source,
    source_collection,
    target=None,
    target_collection=None,
    place_client=None,
    places_bson=None,
    execute=False,
    progress=print,
):
    """Filter source Qdrant points to canonical Mongo IDs and optionally upsert into target Qdrant."""
    if execute and (target is None or not target_collection):
        raise MigrateError("Target Qdrant client and collection are required with --execute")
    if target is not None and source.base_url == target.base_url and source_collection == target_collection:
        raise MigrateError("Source and target Qdrant collection must be different")

    meta = source.get(f"/collections/{quote(source_collection, safe='')}")
    vector_spec = extract_vector_spec(meta)
    points = scroll_source_points(source, source_collection, include_vectors=execute, progress=progress)

    candidate_ids = sorted({
        point["payload"]["placeId"].strip()
        for point in points
        if isinstance(point.get("payload"), dict)
        and isinstance(point["payload"].get("placeId"), str)
        and point["payload"]["placeId"].strip()
    })

    mongo_total = None
    if places_bson is not None:
        canonical_ids, alias_ids = load_canonical_ids_from_bson(places_bson)
        mongo_total = len(canonical_ids)
    elif place_client is not None:
        canonical_ids, alias_ids = load_canonical_ids_from_place_service(place_client, candidate_ids, progress)
    else:
        raise MigrateError("Provide either --places-bson or --place-url to verify canonical place IDs")

    eligible = []
    skipped_duplicates = []
    skipped_orphans = []
    skipped_invalid = []
    seen_place_ids = set()

    for point in points:
        payload = point.get("payload")
        place_id = payload.get("placeId") if isinstance(payload, dict) else None
        if not isinstance(place_id, str) or not place_id.strip():
            skipped_invalid.append({"pointId": point.get("id"), "placeId": None})
            continue
        place_id = place_id.strip()
        if place_id not in canonical_ids:
            entry = {"pointId": point.get("id"), "placeId": place_id}
            if place_id in alias_ids:
                skipped_duplicates.append(entry)
            else:
                skipped_orphans.append(entry)
            continue
        if place_id in seen_place_ids:
            skipped_duplicates.append({"pointId": point.get("id"), "placeId": place_id})
            continue
        seen_place_ids.add(place_id)
        eligible.append(point)

    target_status = "dry_run"
    upserted = 0
    verified_target_count = None

    if execute:
        target_status = ensure_target_collection(target, target_collection, vector_spec)
        encoded_target = quote(target_collection, safe="")
        for start in range(0, len(eligible), 100):
            batch = []
            for point in eligible[start:start + 100]:
                vec = normalize_vector(point.get("vector"))
                if vec is None:
                    raise MigrateError("Source point missing vector during execute")
                batch.append({"id": point["id"], "vector": vec, "payload": point["payload"]})
            res = target.put(f"/collections/{encoded_target}/points?wait=true", {"points": batch})
            if not isinstance(res, dict) or res.get("status") != "ok":
                raise MigrateError("Target Qdrant upsert batch failed")
            upserted += len(batch)
            progress(f"Target Qdrant: upserted {upserted}/{len(eligible)} clean points")

        count_resp = target.post(f"/collections/{encoded_target}/points/count", {"exact": True})
        verified_target_count = count_resp.get("result", {}).get("count") if isinstance(count_resp, dict) else None

    missing_from_source = sorted(canonical_ids - seen_place_ids) if places_bson is not None else []
    report = {
        "schemaVersion": 1,
        "createdAt": datetime.now(timezone.utc).isoformat(),
        "execute": execute,
        "vectorSpec": vector_spec,
        "sourceCollection": source_collection,
        "targetCollection": target_collection,
        "targetStatus": target_status,
        "summary": {
            "sourcePoints": len(points),
            "eligibleCanonicalPoints": len(eligible),
            "skippedAliasOrDuplicatePoints": len(skipped_duplicates),
            "skippedOrphanOrUnresolvedPoints": len(skipped_orphans),
            "skippedInvalidPayloadPoints": len(skipped_invalid),
            "localMongoPlaces": mongo_total,
            "missingCanonicalPlaceIdsCount": len(missing_from_source) if places_bson is not None else None,
            "upsertedPoints": upserted,
            "verifiedTargetPoints": verified_target_count,
        },
        "missingCanonicalPlaceIds": missing_from_source,
        "skippedOrphanOrUnresolvedPoints": skipped_orphans,
        "skippedAliasOrDuplicatePoints": skipped_duplicates,
        "skippedInvalidPayloadPoints": skipped_invalid,
    }
    return report


def write_new_report(path, data):
    path.parent.mkdir(parents=True, exist_ok=True)
    with path.open("x", encoding="utf-8") as stream:
        json.dump(data, stream, ensure_ascii=False, indent=2)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source-env", type=Path, default=AUDIT.ROOT / "env/.env",
                        help="Dotenv file containing source QDRANT_URL / QDRANT_API_KEY / QDRANT_PLACE_COLLECTION")
    parser.add_argument("--source-collection", help="Override source QDRANT_PLACE_COLLECTION")
    parser.add_argument("--target-env", type=Path,
                        help="Dotenv file containing target QDRANT_URL / QDRANT_API_KEY / QDRANT_PLACE_COLLECTION")
    parser.add_argument("--target-url", help="Override target Qdrant URL (never put API keys in this argument)")
    parser.add_argument("--target-collection", help="Override target QDRANT_PLACE_COLLECTION")
    parser.add_argument("--places-bson", type=Path,
                        help="Path to mongodump places.bson for offline canonical ID filtering (via bsondump)")
    parser.add_argument("--place-url", help="place-service URL if not using --places-bson (default http://localhost:8083)")
    parser.add_argument("--execute", action="store_true",
                        help="Perform actual target collection creation and point upserts (dry-run if omitted)")
    parser.add_argument("--output", type=Path, help="Output JSON report path (must not already exist)")
    args = parser.parse_args()

    try:
        src_cfg = read_env_file(args.source_env)
        source_url = src_cfg.get("QDRANT_URL") or os.environ.get("SOURCE_QDRANT_URL", "")
        if not source_url:
            raise MigrateError("Source QDRANT_URL is missing")
        source_key = src_cfg.get("QDRANT_API_KEY") or os.environ.get("SOURCE_QDRANT_API_KEY", "")
        source_col = validate_collection(args.source_collection or src_cfg.get("QDRANT_PLACE_COLLECTION") or "tripsense_places")
        source = QdrantClient(source_url, source_key)

        target = None
        target_col = None
        if args.target_env or args.target_url or os.environ.get("TARGET_QDRANT_URL"):
            tgt_cfg = read_env_file(args.target_env) if args.target_env else {}
            target_url = args.target_url or tgt_cfg.get("QDRANT_URL") or os.environ.get("TARGET_QDRANT_URL", "")
            target_key = tgt_cfg.get("QDRANT_API_KEY") or os.environ.get("TARGET_QDRANT_API_KEY", "")
            target_col = validate_collection(
                args.target_collection
                or tgt_cfg.get("QDRANT_PLACE_COLLECTION")
                or os.environ.get("TARGET_QDRANT_PLACE_COLLECTION")
                or source_col
            )
            if target_url:
                target = QdrantClient(target_url, target_key)

        place_client = None
        if args.places_bson is None:
            place_url = args.place_url or src_cfg.get("PLACE_SERVICE_URL") or "http://localhost:8083"
            place_client = AUDIT.JsonClient(place_url)

        report = migrate(
            source=source,
            source_collection=source_col,
            target=target,
            target_collection=target_col,
            place_client=place_client,
            places_bson=args.places_bson,
            execute=args.execute,
        )
        stamp = datetime.now(timezone.utc).strftime("%Y%m%dT%H%M%S%fZ")
        output = args.output or (AUDIT.ROOT / "logs" / f"qdrant-place-migration-{stamp}.json")
        write_new_report(output, report)

        for key, value in report["summary"].items():
            print(f"{key}: {value}")
        print(f"Report: {output}")
        return 0
    except (MigrateError, AUDIT.AuditError, OSError, ValueError) as error:
        print(str(error) if isinstance(error, (MigrateError, AUDIT.AuditError)) else "Migration failed (check paths/permissions)", file=sys.stderr)
        return 1


if __name__ == "__main__":
    sys.exit(main())
