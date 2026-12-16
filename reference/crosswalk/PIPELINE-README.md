# RMF–NIST–JSIG–CCI–STIG–GPO Crosswalk: processing package

Snapshot date: 2026-12-15 (America/Los_Angeles). Source versions are listed in `config.json`, and the provenance of every downloaded artifact is in `out/csv/source_manifest.csv`.

## Layout
- `scripts/`: the numbered pipeline (01 acquire → 09 validate → 10 master workbook) and `schema.sql`.
- `run_all.sh`: runs the full pipeline. Every step is resumable: downloads are skipped when the file exists with a matching SHA-256, and parse steps rebuild their own tables.
- `config.json`: snapshot date, content cutoff, source versions and URLs, and the GPO status vocabulary.
- `requirements.txt`: needs Python 3.11+ and openpyxl; everything else is standard library.
- `logs/`: acquisition, extraction inventory (with SHA-256 per extracted file), failed downloads, catalog snapshot, revision history, export counts and validation results.
- `out/crosswalk.sqlite`: the authoritative normalized database.
- `out/csv/`: authoritative CSVs (UTF-8 with BOM, all values quoted, formula-guarded).
- `out/RMF_NIST_JSIG_CCI_STIG_GPO_Crosswalk.xlsx`: the workbook mirror. It holds all rows; long text columns are kept in CSV/SQLite only.

## Run
```bash
pip install -r requirements.txt
./run_all.sh            # full run (~3 GB disk; downloads ~1 GB)
# or individual phases, e.g.
python3 scripts/05_gpo.py && python3 scripts/07_join.py && python3 scripts/08_export.py && python3 scripts/09_validate.py
```
- `01_acquire.py --supplemental` also fetches the optional Intune package. That package is not processed into the GPO tables.
- The JSIG step reads `raw/jsig/official/JSIG_layout.txt`, produced by `pdftotext -layout` from the official PDF. The PDF can't be downloaded from dcsa.mil automatically (HTTP 403), so it is copied from `Celeannora/jsig-maintenance-playbook/reference/JSIG-source/raw/`. Appendix C is parsed by `scripts/vendor/parse_appendix_c.py`.
- `10_master_workbook.py` builds `out/RMF_Master_Per_Control_Workbook.xlsx`, with one sheet per base control.

## Key tables (SQLite)
`control`, `control_family`, `cci`, `cci_reference`, `benchmark_file`, `rule`, `rule_cci`, `gpo`, `gpo_setting`, `ckl_entry`, `gpo_mapping`, `jsig_requirement`, `jsig_baseline`, `core_matrix`, `control_inventory`, `exception`, `coverage_summary`, `source_manifest`.

The detail tables are deliberately kept separate. Joining JSIG × CCI × STIG × GPO into one table would create a misleading Cartesian product.
