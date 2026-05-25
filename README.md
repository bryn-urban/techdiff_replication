# Figure Replication

This folder stores figure-ready replication inputs for the figures in
`shared/submission/Main_LaTex/Main_template_free.pdf`.

The goal is not to digitize the PDF. Instead, scripts export the plotted data
from the existing analysis outputs and save the Mapper network in a portable
NetworkX node-link JSON format.

## Contents

- `export_network.py`: parses `code/plot/rca_mapper_n2v.html`, recomputes the
  manuscript-style `mapper_vis.py` igraph layout when the `geo` environment is
  available, saves the Mapper graph as `data/shared/mapper_graph.node_link.json`,
  and exports selected city trajectory metadata.
- `export_figure_data.R`: exports the non-network CSV inputs for Figures 2-5.
- `plot_network_figures.py`: loads the NetworkX graph JSON and renders network
  panels for Figures 1 and 3.
- `plot_figure_data.R`: renders CSV-driven panels for Figures 2-5.
- `requirements.txt`: Python plotting dependencies for the network scripts.
- `run_all.sh`: convenience runner for all export and plotting steps.

## Run

From the repository root:

```bash
cd code/replication
./run_all.sh
```

`run_all.sh` uses the local `geo` conda environment when it exists. To force a
different interpreter, set `PYTHON_BIN=/path/to/python` before running it. The
default Anaconda `base` Python in this workspace has a pandas/NumPy binary
mismatch, so avoid using `base` for these scripts.

## Outputs

Data are written to `code/replication/data/`:

- `shared/mapper_graph.node_link.json`: NetworkX node-link JSON for the Mapper
  graph, including city-year membership, enrichment scores, and saved `x`/`y`
  layout coordinates.
- `figure1/selected_city_trajectories.csv`: selected city-year nodes.
- `figure1/selected_city_path_edges.csv`: shortest-path edges used to draw
  selected trajectories on the graph.
- `figure2/*.csv`: shift/differentiation city metrics, thresholds, densities,
  trend summaries, trend shares, and map groups.
- `figure3/*.csv`: ubiquity ranks, proximity/growth scatter values, and
  enrichment values by technology-node.
- `figure4/*.csv`: regression model input and prediction curves.
- `figure5/*.csv`: observed and simulated differentiation time series.

Rendered figures are written to `code/replication/output/`.
