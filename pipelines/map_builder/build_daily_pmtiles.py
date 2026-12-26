"""Daily privacy-safe PMTiles builder for Ain El-Share3 (Dar El-Salam, 2027).

Pipeline:
1. Pull aggregated rows from v_street_service_summary (k-anonymity >= 3 only).
2. Enrich with H3 hex cells and Dar El-Salam boundary config (backend/geo_config/dar_el_salam.yaml).
3. Run DuckDB Spatial -> GeoJSON -> Tippecanoe -> PMTiles (outside Git!).
4. Upload delta PMTiles + manifest.json to Cloudflare R2 (Zero Egress).
"""

from pathlib import Path

CONFIG_PATH = Path(__file__).resolve().parents[2] / "backend" / "geo_config" / "dar_el_salam.yaml"


def main():
    print(f"Loaded config path: {CONFIG_PATH} (exists={CONFIG_PATH.exists()})")
    print("Stub ready: connect SUPABASE_URL + DuckDB Spatial + Tippecanoe + R2 credentials in CI.")


if __name__ == "__main__":
    main()
