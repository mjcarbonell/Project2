#!/usr/bin/env bash
# Build results_comparison.xlsx from every CustomDataSet_T1|T2/<genre>/results.txt.
# Run from anywhere:  bash tools/make-results.sh [output.xlsx]
# Needs Python 3 with openpyxl (pip install openpyxl).
set -euo pipefail
cd "$(dirname "$0")/.."

for py in python3 python py; do
    if command -v "$py" >/dev/null && "$py" -c "import openpyxl" 2>/dev/null; then
        exec "$py" tools/make_results_xlsx.py "$@"
    fi
done
echo "No Python with openpyxl found. Install it with: pip install openpyxl" >&2
exit 1
