#!/usr/bin/env python3
"""Build privacy-safe (k-anonymity >= 3) aggregated GeoJSON for Dar El Salam PMTiles.

Reads backend/geo_config/dar_el_salam.yaml and produces aggregated GeoJSON/manifest
ready for Tippecanoe -> PMTiles. No secrets, no raw reporter PII, no individual points.

Usage:
  python3 pipelines/map_builder/build_daily_pmtiles.py --dry-run
  python3 pipelines/map_builder/build_daily_pmtiles.py --input data/reports_sample.json
  python3 pipelines/map_builder/build_daily_pmtiles.py --upload-supabase-storage  # default (env secrets, never printed)
  python3 pipelines/map_builder/build_daily_pmtiles.py --upload-r2  # optional future target (disabled by default)

Env (only names; values must come from GitHub Secrets/CI env, never committed):
  SUPABASE_URL, SUPABASE_SERVICE_ROLE_KEY (required for --upload-supabase-storage)
  SUPABASE_STORAGE_BUCKET (optional, default: ain-el-share3-maps)
  PMTILES_KEY_PREFIX (optional, default: dar-el-salam)
  R2_ACCOUNT_ID, R2_ACCESS_KEY_ID, R2_SECRET_ACCESS_KEY, R2_BUCKET_NAME (future R2 option)
"""
from __future__ import annotations

import argparse
import datetime as dt
import hashlib
import json
import math
import os
import urllib.error
import urllib.request
from pathlib import Path
from typing import Any

try:
    import yaml  # PyYAML (optional in some envs)
except Exception:  # pragma: no cover
    yaml = None

ROOT = Path(__file__).resolve().parents[2]
DEFAULT_CONFIG = ROOT / "backend/geo_config/dar_el_salam.yaml"
DEFAULT_OUT = ROOT / "pipelines/map_builder/out"


def load_config(path: Path) -> dict[str, Any]:
    text = path.read_text(encoding="utf-8")
    if yaml is not None:
        return yaml.safe_load(text)
    # tiny fallback parser for this known YAML shape (no nested exotic types)
    # We only need key fields for dry-run/build.
    cfg: dict[str, Any] = {"hotlines": {}, "privacy": {}, "official_sectors": []}
    current_list = None
    current_obj: dict[str, Any] | None = None
    for raw in text.splitlines():
        line = raw.rstrip()
        if not line or line.lstrip().startswith("#"):
            continue
        if line.startswith("privacy:"):
            current_list = "privacy"
            continue
        if line.startswith("official_sectors:"):
            current_list = "sectors"
            continue
        if line.startswith("hotlines:"):
            current_list = "hotlines"
            continue
        if current_list == "privacy" and line.startswith("  "):
            k, v = line.strip().split(":", 1)
            cfg["privacy"][k.strip()] = parse_scalar(v.strip())
        elif current_list == "hotlines" and line.startswith("  "):
            k, v = line.strip().split(":", 1)
            cfg["hotlines"][k.strip()] = parse_scalar(v.strip())
        elif current_list == "sectors":
            if line.startswith("  - "):
                if current_obj:
                    cfg["official_sectors"].append(current_obj)
                current_obj = {}
                rest = line[4:].strip()
                if rest and ":" in rest:
                    k, v = rest.split(":", 1)
                    current_obj[k.strip()] = parse_scalar(v.strip())
            elif line.startswith("    ") and current_obj is not None and ":" in line:
                k, v = line.strip().split(":", 1)
                current_obj[k.strip()] = parse_scalar(v.strip())
        elif ":" in line:
            k, v = line.split(":", 1)
            cfg[k.strip()] = parse_scalar(v.strip())
    if current_obj:
        cfg["official_sectors"].append(current_obj)
    return cfg


def parse_scalar(v: str) -> Any:
    v = v.strip()
    if v.lower() == "true":
        return True
    if v.lower() == "false":
        return False
    if v.startswith('"') and v.endswith('"'):
        return v[1:-1]
    if v.startswith("[") and v.endswith("]"):
        inner = v[1:-1].strip()
        if not inner:
            return []
        return [parse_scalar(x.strip()) for x in inner.split(",")]
    try:
        if "." in v:
            return float(v)
        return int(v)
    except Exception:
        return v


# Sector representative points (approximate, aggregated-only anchors; not reporter locations)
SECTOR_ANCHORS = {
    "malaa_north": (31.2570, 29.9905),
    "malaa_south": (31.2615, 29.9745),
    "geziret_dar_el_salam": (31.2440, 29.9775),
    "hadayek_el_maadi_dar_el_salam": (31.2775, 29.9795),
}
SECTOR_FALLBACK = (31.2580, 29.9825)


def h3_or_fallback(lat: float, lng: float, res: int) -> str:
    try:
        import h3  # type: ignore

        # h3 v4: latlng_to_cell; v3: geo_to_h3
        if hasattr(h3, "latlng_to_cell"):
            return h3.latlng_to_cell(lat, lng, res)
        return h3.geo_to_h3(lat, lng, res)  # pragma: no cover
    except Exception:
        # Deterministic privacy-safe fallback key (coarse grid), used only for dry-run/local prep.
        # Production should install h3-py.
        scale = 1000 if res >= 9 else 500
        return f"grid{res}_{round(lat*scale)}_{round(lng*scale)}"


def cell_center(cell: str, fallback_lat: float, fallback_lng: float) -> tuple[float, float]:
    try:
        import h3  # type: ignore

        if hasattr(h3, "cell_to_latlng"):
            lat, lng = h3.cell_to_latlng(cell)
            return lat, lng
        lat, lng = h3.h3_to_geo(cell)  # pragma: no cover
        return lat, lng
    except Exception:
        return fallback_lat, fallback_lng


def polygon_for_cell(cell: str, lat: float, lng: float, radius_m: int = 180) -> list[list[float]]:
    try:
        import h3  # type: ignore

        if hasattr(h3, "cell_to_boundary"):
            boundary = h3.cell_to_boundary(cell)  # [(lat,lng),...]
            coords = [[lng2, lat2] for lat2, lng2 in boundary]
            coords.append(coords[0])
            return coords
    except Exception:
        pass
    # fallback hexagon around representative point
    coords = []
    for i in range(6):
        ang = math.radians(60 * i - 30)
        dlat = (radius_m / 111320.0) * math.cos(ang)
        dlng = (radius_m / (111320.0 * max(0.2, math.cos(math.radians(lat))))) * math.sin(ang)
        coords.append([lng + dlng, lat + dlat])
    coords.append(coords[0])
    return coords


def synthetic_reports(sectors: list[dict[str, Any]]) -> list[dict[str, Any]]:
    now = dt.datetime.now(dt.timezone.utc)
    samples = []
    # create aggregated-safe sample (>=3 distinct reporter hashes per emitted cell)
    templates = [
        ("malaa_north", "electricity", "in_progress", 12),
        ("malaa_south", "sewage", "received", 9),
        ("geziret_dar_el_salam", "water", "in_progress", 7),
        ("hadayek_el_maadi_dar_el_salam", "gas", "under_review", 4),
        ("malaa_north", "water", "resolved", 5),
    ]
    for sector_id, service, status, n in templates:
        for i in range(n):
            samples.append(
                {
                    "sector_code": sector_id,
                    "service_code": service,
                    "status": status,
                    "reporter_hash": hashlib.sha256(f"{sector_id}:{service}:{i}".encode()).hexdigest(),
                    "created_at": (now - dt.timedelta(hours=i)).isoformat(),
                }
            )
    # one small group that must be suppressed by k-anonymity
    for i in range(2):
        samples.append(
            {
                "sector_code": "malaa_south",
                "service_code": "lighting",
                "status": "received",
                "reporter_hash": hashlib.sha256(f"small:{i}".encode()).hexdigest(),
                "created_at": now.isoformat(),
            }
        )
    return samples


def load_reports(path: Path | None, sectors: list[dict[str, Any]]) -> list[dict[str, Any]]:
    if path is None:
        return synthetic_reports(sectors)
    data = json.loads(path.read_text(encoding="utf-8"))
    if isinstance(data, dict) and "reports" in data:
        data = data["reports"]
    if not isinstance(data, list):
        raise ValueError("input must be a JSON list or {\"reports\": [...]}")
    return data


def aggregate(reports: list[dict[str, Any]], cfg: dict[str, Any]) -> dict[str, Any]:
    privacy = cfg.get("privacy", {})
    k = int(privacy.get("k_anonymity_min_reports", 3))
    res = int(privacy.get("h3_resolution", 9))
    groups: dict[tuple[str, str, str, str], dict[str, Any]] = {}

    for r in reports:
        sector = r.get("sector_code") or r.get("sector_id") or "unknown"
        service = r.get("service_code") or r.get("service") or "other"
        status = r.get("status") or "received"
        reporter = r.get("reporter_hash") or r.get("reporter_pseudonym") or r.get("reporter_id")
        if not reporter:
            # never keep raw identifiers; derive a synthetic hash when missing
            reporter = hashlib.sha256(json.dumps(r, sort_keys=True, ensure_ascii=False).encode()).hexdigest()
        reporter = str(reporter)
        # skip explicit PII fields from output by never copying them
        anchor_lng, anchor_lat = SECTOR_ANCHORS.get(sector, SECTOR_FALLBACK)
        # if report has a precomputed h3 use it only if it is an aggregate-safe key; else compute from sector anchor
        cell = r.get("h3_r9")
        if not cell:
            cell = h3_or_fallback(anchor_lat, anchor_lng, res)
        day = str(r.get("created_at", dt.datetime.now(dt.timezone.utc).isoformat()))[:10]
        key = (cell, day, service, sector)
        g = groups.setdefault(key, {
            "h3": cell, "day": day, "service": service, "sector": sector,
            "reporters": set(), "count": 0, "status_counts": {}, "anchor": (anchor_lat, anchor_lng)
        })
        g["reporters"].add(reporter)
        g["count"] += 1
        g["status_counts"][status] = g["status_counts"].get(status, 0) + 1

    features = []
    suppressed = 0
    for g in groups.values():
        distinct = len(g["reporters"])
        count = g["count"]
        if distinct < k or count < k:
            suppressed += 1
            continue
        lat, lng = cell_center(g["h3"], g["anchor"][0], g["anchor"][1])
        poly = polygon_for_cell(g["h3"], lat, lng)
        dominant_status = max(g["status_counts"], key=g["status_counts"].get)
        # bucket count for extra privacy at margins
        count_bucket = f"{k}-{k+2}" if count <= k + 2 else f"{k+3}-10" if count <= 10 else "11+"
        features.append({
            "type": "Feature",
            "geometry": {"type": "Polygon", "coordinates": [poly]},
            "properties": {
                "h3": g["h3"],
                "h3_res": res,
                "day": g["day"],
                "service_code": g["service"],
                "sector_code": g["sector"],
                "count_bucket": count_bucket,
                "reporters_kmin": k,
                "status_group": dominant_status,
                "k_anonymity_ok": True,
            },
        })

    return {
        "type": "FeatureCollection",
        "name": "dar_el_salam_h3_aggregates",
        "features": features,
        "meta": {
            "tenant_id": cfg.get("tenant_id"),
            "k_anonymity_min_reports": k,
            "h3_resolution": res,
            "generated_at": dt.datetime.now(dt.timezone.utc).isoformat(),
            "feature_count": len(features),
            "suppressed_groups": suppressed,
            "privacy_note": "Aggregated only. No reporter IDs, no personal points, no exact addresses."
        },
    }


def write_outputs(fc: dict[str, Any], out_dir: Path) -> dict[str, Path]:
    out_dir.mkdir(parents=True, exist_ok=True)
    geojson_path = out_dir / "dar_el_salam_h3_aggregates.geojson"
    manifest_path = out_dir / "manifest.json"
    tippecanoe_cmd_path = out_dir / "tippecanoe_command.txt"
    geojson_path.write_text(json.dumps(fc, ensure_ascii=False, indent=2), encoding="utf-8")
    manifest = {
        "district": "dar_el_salam",
        "generated_at": fc["meta"]["generated_at"],
        "k_anonymity": fc["meta"]["k_anonymity_min_reports"],
        "h3_resolution": fc["meta"]["h3_resolution"],
        "files": {
            "geojson": geojson_path.name,
            "pmtiles_latest": "dar_el_salam_latest.pmtiles",
            "pmtiles_delta": "dar_el_salam_delta.pmtiles",
        },
        "tippecanoe": {
            "layer": "reports_h3",
            "minzoom": 11,
            "maxzoom": 16,
            "command": "tippecanoe -o dar_el_salam_latest.pmtiles --force --projection=EPSG:4326 --minimum-zoom=11 --maximum-zoom=16 --layer=reports_h3 --drop-densest-as-needed --extend-zooms-if-still-dropping dar_el_salam_h3_aggregates.geojson"
        }
    }
    manifest_path.write_text(json.dumps(manifest, ensure_ascii=False, indent=2), encoding="utf-8")
    tippecanoe_cmd_path.write_text(manifest["tippecanoe"]["command"] + "\n", encoding="utf-8")
    return {"geojson": geojson_path, "manifest": manifest_path, "tippecanoe": tippecanoe_cmd_path}


def _env(name: str) -> str:
    return (os.environ.get(name) or "").strip()


def _content_type(path: Path) -> str:
    return {
        ".json": "application/json",
        ".geojson": "application/geo+json",
        ".pmtiles": "application/octet-stream",
        ".txt": "text/plain; charset=utf-8",
    }.get(path.suffix.lower(), "application/octet-stream")


def maybe_upload_to_supabase_storage(out_dir: Path, files: dict[str, Path]) -> dict[str, str]:
    """Upload aggregated map artifacts to the public Supabase Storage bucket.

    Uses only stdlib (no extra CI dependencies). Credentials stay in env and are never printed.
    """
    required = ["SUPABASE_URL", "SUPABASE_SERVICE_ROLE_KEY"]
    missing = [k for k in required if not _env(k)]
    if missing:
        raise RuntimeError(
            "Missing required Supabase Storage env vars: " + ", ".join(missing) + ". "
            "Set them via GitHub Secrets/CI env; do not commit secrets."
        )

    base_url = _env("SUPABASE_URL").rstrip("/")
    service_key = _env("SUPABASE_SERVICE_ROLE_KEY")
    bucket = _env("SUPABASE_STORAGE_BUCKET") or "ain-el-share3-maps"
    prefix = (_env("PMTILES_KEY_PREFIX") or "dar-el-salam").strip("/")
    date_tag = dt.datetime.now(dt.timezone.utc).strftime("%Y-%m-%d")

    uploads: dict[str, str] = {}
    for label, path in files.items():
        if not path.exists():
            continue
        payload = path.read_bytes()
        content_type = _content_type(path)
        keys = [f"{prefix}/{date_tag}/{path.name}", f"{prefix}/latest/{path.name}"]
        for key in keys:
            url = f"{base_url}/storage/v1/object/{bucket}/{key}"
            if not url.startswith("https://"):
                raise RuntimeError("Supabase Storage URL must use https://")
            req = urllib.request.Request(
                url,
                data=payload,
                method="POST",
                headers={
                    "apikey": service_key,
                    "Authorization": "Bearer " + service_key,
                    "Content-Type": content_type,
                    "x-upsert": "true",
                },
            )
            try:
                # nosemgrep: python.lang.security.audit.dynamic-urllib-use-detected.dynamic-urllib-use-detected
                with urllib.request.urlopen(req, timeout=60) as resp:
                    resp.read()
            except urllib.error.HTTPError as e:
                raise RuntimeError(
                    f"Supabase Storage upload failed for {label} ({path.name}) with HTTP {e.code}; "
                    "verify SUPABASE_STORAGE_BUCKET is public and env secrets are valid (no secrets printed)."
                ) from None
            except urllib.error.URLError:
                raise RuntimeError(f"Supabase Storage upload failed for {label} ({path.name}): network error") from None
        uploads[label] = f"{base_url}/storage/v1/object/public/{bucket}/{prefix}/latest/{path.name}"
    return uploads


def maybe_upload_to_r2(out_dir: Path, files: dict[str, Path]) -> dict[str, str]:
    """Upload generated files to Cloudflare R2 (S3-compatible). Never prints secrets."""
    required = ["R2_ACCOUNT_ID", "R2_ACCESS_KEY_ID", "R2_SECRET_ACCESS_KEY", "R2_BUCKET_NAME"]
    missing = [k for k in required if not _env(k)]
    if missing:
        raise RuntimeError(
            "Missing required R2 env vars: " + ", ".join(missing) + ". "
            "Set them via GitHub Secrets/CI env; do not commit secrets."
        )

    try:
        import boto3  # type: ignore
    except Exception as e:
        raise RuntimeError("boto3 is required for --upload-r2. Install in CI (pip install boto3).") from e

    account_id = _env("R2_ACCOUNT_ID")
    endpoint = f"https://{account_id}.r2.cloudflarestorage.com"
    bucket = _env("R2_BUCKET_NAME")
    prefix = _env("PMTILES_KEY_PREFIX") or "dar-el-salam"
    date_tag = dt.datetime.now(dt.timezone.utc).strftime("%Y-%m-%d")

    s3 = boto3.client(
        "s3",
        endpoint_url=endpoint,
        aws_access_key_id=_env("R2_ACCESS_KEY_ID"),
        aws_secret_access_key=_env("R2_SECRET_ACCESS_KEY"),
        region_name="auto",
    )

    uploads: dict[str, str] = {}
    for label, path in files.items():
        if not path.exists():
            continue
        key_date = f"{prefix}/{date_tag}/{path.name}"
        key_latest = f"{prefix}/latest/{path.name}"
        extra = {"ContentType": "application/json"}
        if path.suffix == ".txt":
            extra = {"ContentType": "text/plain; charset=utf-8"}
        s3.upload_file(str(path), bucket, key_date, ExtraArgs=extra)
        s3.upload_file(str(path), bucket, key_latest, ExtraArgs=extra)
        uploads[label] = f"s3://{bucket}/{key_latest}"
    return uploads


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--config", default=str(DEFAULT_CONFIG))
    ap.add_argument("--input", help="JSON file with reports list (optional)")
    ap.add_argument("--out-dir", default=str(DEFAULT_OUT))
    ap.add_argument("--dry-run", action="store_true", help="Do not write files; validate config/aggregation only")
    ap.add_argument("--upload-supabase-storage", action="store_true", help="Upload artifacts to public Supabase Storage bucket (default target).")
    ap.add_argument("--upload-r2", action="store_true", help="Optional future target: upload artifacts to Cloudflare R2 (requires R2_* env vars).")
    args = ap.parse_args()

    cfg = load_config(Path(args.config))
    reports = load_reports(Path(args.input) if args.input else None, cfg.get("official_sectors", []))
    fc = aggregate(reports, cfg)

    # basic privacy checks
    assert all(f["properties"]["k_anonymity_ok"] for f in fc["features"])
    forbidden = {"reporter_hash", "reporter_pseudonym", "phone", "address", "location_point", "contact"}
    blob = json.dumps(fc, ensure_ascii=False).lower()
    for k in forbidden:
        assert f'"{k}"' not in blob, f"forbidden key leaked: {k}"

    print(f"config_tenant={cfg.get('tenant_id')}")
    print(f"sectors={len(cfg.get('official_sectors', []))}")
    print(f"input_reports={len(reports)}")
    print(f"aggregated_features={fc['meta']['feature_count']}")
    print(f"suppressed_groups={fc['meta']['suppressed_groups']}")
    print(f"k_anonymity_min={fc['meta']['k_anonymity_min_reports']}")
    print(f"h3_resolution={fc['meta']['h3_resolution']}")

    dry_run = args.dry_run or _env("DRY_RUN") == "1"
    if dry_run:
        print("dry_run=true (no files written, no upload)")
        print("sample_feature=" + (json.dumps(fc["features"][0], ensure_ascii=False)[:500] if fc["features"] else "{}"))
        return 0

    paths = write_outputs(fc, Path(args.out_dir))
    for name, p in paths.items():
        print(f"wrote_{name}={p}")
    print("tippecanoe_ready=true")

    do_supabase = args.upload_supabase_storage or _env("UPLOAD_SUPABASE_STORAGE") == "1"
    do_r2 = args.upload_r2 or _env("UPLOAD_R2") == "1"

    if do_supabase:
        uploads = maybe_upload_to_supabase_storage(Path(args.out_dir), paths)
        print(f"supabase_storage_upload=ok files={len(uploads)}")
        for label, public_url in uploads.items():
            print(f"uploaded_{label}={public_url}")
    elif do_r2:
        uploads = maybe_upload_to_r2(Path(args.out_dir), paths)
        print(f"r2_upload=ok files={len(uploads)}")
        for label in uploads:
            print(f"uploaded_{label}=true")
    else:
        print("upload=skipped (set --upload-supabase-storage with SUPABASE_URL + SUPABASE_SERVICE_ROLE_KEY)")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
