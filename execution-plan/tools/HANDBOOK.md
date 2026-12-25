# Manual MRC handbook release

Use a dedicated environment from the repository root. The Word renderer is
optional, not a dependency of the card generators. Tested with CPython 3.14.8.

```sh
python3 -m venv /tmp/mrc-venv
. /tmp/mrc-venv/bin/activate
python -m pip install -r execution-plan/tools/requirements-handbook.txt
python -m unittest discover -s automation/tests -p test_handbook.py
python execution-plan/tools/render_mrc_handbook.py --check
```

Each local index must list every family card once. Cross-family links in the
master index are not local cards. The renderer checks IDs and numbered sections,
then builds the cover counts, linked contents and body from the same cards.
`--check` regenerates in memory and exits nonzero on input errors or missing
or changed DOCX bytes. It writes nothing. ZIP timestamps are fixed and the cover
does not depend on the clock. Use the same Python, dependencies and compression
library when comparing bytes across machines.

After reviewing the Markdown changes, explicitly run:

```sh
python execution-plan/tools/render_mrc_handbook.py
python execution-plan/tools/render_mrc_handbook.py --check
mkdir -p /tmp/mrc-preview
soffice --headless --convert-to pdf --outdir /tmp/mrc-preview execution-plan/mrc-cards/*/MRC-HANDBOOK-*.docx
```

Review each cover, contents, changed cards and page breaks before committing the
three DOCX files. Keep preview PDFs outside the repository. Byte parity is not a
visual review or a check of the operational accuracy of source cards.
