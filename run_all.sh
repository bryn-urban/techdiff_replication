#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
if [[ -n "${PYTHON_BIN:-}" ]]; then
  PYTHON_CMD=("$PYTHON_BIN")
elif command -v conda >/dev/null 2>&1 && conda env list | awk '{print $1}' | grep -qx "geo"; then
  PYTHON_CMD=(conda run -n geo python)
else
  PYTHON_CMD=(/usr/bin/python3)
fi

cd "$SCRIPT_DIR"

"${PYTHON_CMD[@]}" export_network.py
Rscript export_figure_data.R
Rscript plot_figure_data.R
"${PYTHON_CMD[@]}" plot_network_figures.py

echo "Replication data and figures written under $SCRIPT_DIR/data and $SCRIPT_DIR/output"
