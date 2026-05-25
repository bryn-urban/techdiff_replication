#!/usr/bin/env python3
"""Export the Mapper network to NetworkX node-link JSON.

The existing KeplerMapper HTML contains the graph structure and city-year
membership. When the original Mapper stack is available, this script also
recomputes the manuscript-style igraph Fruchterman-Reingold layout used in
`code/mapper_vis.py` and stores those coordinates on the NetworkX graph.
"""

from __future__ import annotations

import csv
import json
import math
import re
import random
import warnings
from collections import deque
from pathlib import Path

import networkx as nx


REPLICATION_DIR = Path(__file__).resolve().parent
REPO_ROOT = REPLICATION_DIR.parents[1]
CODE_DIR = REPO_ROOT / "code"
DATA_DIR = REPLICATION_DIR / "data"

MAPPER_HTML = CODE_DIR / "plot" / "rca_mapper_n2v.html"
ENRICHMENT_DIR = CODE_DIR / "data" / "enrichment"
CN_INPUT_DATA = CODE_DIR / "data" / "input_data" / "cn_data.csv"

SELECTED_CITIES = [
    ("Shanghai", "310000"),
    ("Wuxi", "320200"),
    ("Langfang", "131000"),
    ("Dalian", "210200"),
]

SELECTED_TECHS = [
    "Computer technology",
    "Semiconductors",
    "Civil engineering",
    "Food chemistry",
]


def ensure_dirs() -> None:
    for rel in ["shared", "figure1", "figure3"]:
        (DATA_DIR / rel).mkdir(parents=True, exist_ok=True)


def extract_graph_from_html(path: Path) -> dict:
    html = path.read_text(encoding="utf-8")
    marker = "const graph = "
    start = html.index(marker) + len(marker)
    end = html.index(";\n    const colorscale", start)
    return json.loads(html[start:end])


def parse_member(member: str) -> dict:
    parts = member.rsplit("_", 2)
    if len(parts) != 3:
        return {"city": "", "city_code": "", "year": None, "city_period": member}
    city, city_code, year = parts
    return {
        "city": city,
        "city_code": city_code,
        "year": int(year),
        "city_period": member,
    }


def scaled_size(member_count: int, min_count: int, max_count: int) -> float:
    if max_count == min_count:
        return 12.0
    value = math.log(member_count + 1)
    lo = math.log(min_count + 1)
    hi = math.log(max_count + 1)
    return 5.0 + (25.0 - 5.0) * (value - lo) / (hi - lo)


def shortest_path(adjacency: dict[str, set[str]], source: str, target: str) -> list[str]:
    if source == target:
        return [source]
    queue: deque[tuple[str, list[str]]] = deque([(source, [source])])
    seen = {source}
    while queue:
        node, path = queue.popleft()
        for neighbor in sorted(adjacency.get(node, [])):
            if neighbor in seen:
                continue
            new_path = path + [neighbor]
            if neighbor == target:
                return new_path
            seen.add(neighbor)
            queue.append((neighbor, new_path))
    return [source, target]


def write_csv(path: Path, rows: list[dict], fieldnames: list[str]) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    with path.open("w", newline="", encoding="utf-8") as f:
        writer = csv.DictWriter(f, fieldnames=fieldnames)
        writer.writeheader()
        writer.writerows(rows)


def build_manuscript_layout() -> tuple[dict[str, tuple[float, float]], dict[str, int], str]:
    """Recreate the layout path used by code/mapper_vis.py.

    The returned coordinates are keyed by Mapper node id, e.g. `cube1_cluster0`.
    If any of the optional scientific packages are unavailable, the caller can
    fall back to a deterministic NetworkX layout.
    """
    try:
        import igraph as ig
        import kmapper as km
        import mappertools.outputs.text_dump as tdump
        import numpy as np
        import pandas as pd
        from sklearn.cluster import AgglomerativeClustering
        from sklearn.decomposition import PCA
    except Exception as exc:  # pragma: no cover - fallback path
        return {}, {}, f"fallback_networkx_spring_missing_package:{exc}"

    try:
        mat = pd.read_csv(CN_INPUT_DATA, index_col="city_period").dropna()
        mat = mat.loc[~(mat == 0).all(axis=1)]
        input_data = mat.to_numpy()

        mapper = km.KeplerMapper(verbose=0)
        projected_data = mapper.fit_transform(input_data, projection=PCA(n_components=2))
        try:
            clusterer = AgglomerativeClustering(
                n_clusters=2,
                linkage="single",
                metric="cosine",
            )
        except TypeError:  # scikit-learn < 1.2
            clusterer = AgglomerativeClustering(
                n_clusters=2,
                linkage="single",
                affinity="cosine",
            )

        with warnings.catch_warnings():
            warnings.simplefilter("ignore")
            mapper_graph = mapper.map(
                projected_data,
                input_data,
                clusterer=clusterer,
                cover=km.Cover(n_cubes=15, perc_overlap=0.55),
            )

        weighted_graph = tdump.kmapper_to_nxmapper(mapper_graph)
        random.seed(14)
        ig_graph = ig.Graph.from_networkx(weighted_graph)
        layout = ig_graph.layout_fruchterman_reingold()

        coords = {}
        counts = {}
        for idx, vertex in enumerate(ig_graph.vs):
            node_id = vertex["_nx_name"]
            coords[node_id] = (float(layout[idx][0]), float(layout[idx][1]))
            counts[node_id] = int(vertex["count"])

        return coords, counts, "mapper_vis.py:igraph_fruchterman_reingold_seed14"
    except Exception as exc:  # pragma: no cover - fallback path
        return {}, {}, f"fallback_networkx_spring_layout_error:{exc}"


def main() -> None:
    ensure_dirs()
    graph = extract_graph_from_html(MAPPER_HTML)
    manuscript_layout, manuscript_counts, layout_source = build_manuscript_layout()

    index_to_node = {i: node["name"] for i, node in enumerate(graph["nodes"])}
    degree = {name: 0 for name in index_to_node.values()}
    adjacency = {name: set() for name in index_to_node.values()}

    links = []
    for link in graph["links"]:
        source = index_to_node[link["source"]]
        target = index_to_node[link["target"]]
        weight = link.get("width", 1)
        links.append({"source": source, "target": target, "weight": weight})
        degree[source] += 1
        degree[target] += 1
        adjacency[source].add(target)
        adjacency[target].add(source)

    if manuscript_layout:
        layout = manuscript_layout
    else:
        layout_graph = nx.Graph()
        layout_graph.add_nodes_from(index_to_node.values())
        layout_graph.add_weighted_edges_from(
            (link["source"], link["target"], link["weight"]) for link in links
        )
        layout = {
            node: (float(x), float(y))
            for node, (x, y) in nx.spring_layout(layout_graph, seed=100, weight="weight").items()
        }

    enrichment_by_node: dict[str, dict[str, float]] = {
        name: {} for name in index_to_node.values()
    }
    for enrichment_path in sorted(ENRICHMENT_DIR.glob("*.json")):
        tech = enrichment_path.stem
        scores = json.loads(enrichment_path.read_text(encoding="utf-8"))
        for node_name in enrichment_by_node:
            enrichment_by_node[node_name][tech] = float(scores.get(node_name, 0))

    counts = [
        node["tooltip"]["cluster_stats"].get("size", node.get("size", 0))
        for node in graph["nodes"]
    ]
    min_count = min(counts)
    max_count = max(counts)

    node_rows = []
    membership_rows = []
    node_link_nodes = []
    for idx, node in enumerate(graph["nodes"]):
        node_id = node["name"]
        members = node["tooltip"].get("custom_tooltips", [])
        parsed_members = [parse_member(m) for m in members]
        years = [m["year"] for m in parsed_members if m["year"] is not None]
        city_codes = sorted({m["city_code"] for m in parsed_members if m["city_code"]})
        member_count = node["tooltip"]["cluster_stats"].get("size", len(members))
        if node_id in manuscript_counts:
            member_count = manuscript_counts[node_id]
        avg_year = sum(years) / len(years) if years else None

        attrs = {
            "id": node_id,
            "html_index": idx,
            "x": float(layout[node_id][0]),
            "y": float(layout[node_id][1]),
            "member_count": member_count,
            "scaled_size": scaled_size(member_count, min_count, max_count),
            "avg_year": avg_year,
            "degree": degree[node_id],
            "city_codes": city_codes,
            "members": members,
            "enrichment_scores": enrichment_by_node[node_id],
        }
        node_link_nodes.append(attrs)

        node_rows.append({
            "node_id": node_id,
            "html_index": idx,
            "x": attrs["x"],
            "y": attrs["y"],
            "member_count": member_count,
            "scaled_size": attrs["scaled_size"],
            "avg_year": avg_year if avg_year is not None else "",
            "degree": degree[node_id],
            "num_city_codes": len(city_codes),
        })

        for member in parsed_members:
            membership_rows.append({
                "node_id": node_id,
                "city": member["city"],
                "city_code": member["city_code"],
                "year": member["year"],
                "city_period": member["city_period"],
            })

    node_link = {
        "directed": False,
        "multigraph": False,
        "graph": {
            "name": "RCA Mapper",
            "source_html": str(MAPPER_HTML.relative_to(REPO_ROOT)),
            "layout_source": layout_source,
            "format": "networkx node_link_data",
        },
        "nodes": node_link_nodes,
        "links": links,
    }
    (DATA_DIR / "shared" / "mapper_graph.node_link.json").write_text(
        json.dumps(node_link, indent=2),
        encoding="utf-8",
    )

    write_csv(
        DATA_DIR / "shared" / "mapper_graph_metadata.csv",
        node_rows,
        ["node_id", "html_index", "x", "y", "member_count", "scaled_size", "avg_year", "degree", "num_city_codes"],
    )
    write_csv(
        DATA_DIR / "shared" / "city_year_node_membership.csv",
        membership_rows,
        ["node_id", "city", "city_code", "year", "city_period"],
    )

    trajectory_rows = []
    path_rows = []
    for city_label, city_code in SELECTED_CITIES:
        city_nodes = [
            row for row in membership_rows
            if row["city_code"] == city_code and row["year"] != ""
        ]
        city_nodes.sort(key=lambda r: (int(r["year"]), r["node_id"]))

        # Keep one representative node per year, matching the visualization logic
        # that avoids duplicate city-year labels inside overlapping Mapper nodes.
        representative_by_year = {}
        for row in city_nodes:
            representative_by_year.setdefault(int(row["year"]), row)
        representatives = [representative_by_year[y] for y in sorted(representative_by_year)]

        for order, row in enumerate(representatives, start=1):
            node_attr = next(n for n in node_link_nodes if n["id"] == row["node_id"])
            trajectory_rows.append({
                "city_label": city_label,
                "city_code": city_code,
                "year": row["year"],
                "sequence": order,
                "node_id": row["node_id"],
                "city_period": row["city_period"],
                "avg_year": node_attr["avg_year"],
                "degree": node_attr["degree"],
                "member_count": node_attr["member_count"],
            })

        for pair_order, (left, right) in enumerate(zip(representatives, representatives[1:]), start=1):
            path = shortest_path(adjacency, left["node_id"], right["node_id"])
            for edge_order, (source, target) in enumerate(zip(path, path[1:]), start=1):
                path_rows.append({
                    "city_label": city_label,
                    "city_code": city_code,
                    "from_year": left["year"],
                    "to_year": right["year"],
                    "pair_sequence": pair_order,
                    "edge_sequence": edge_order,
                    "source": source,
                    "target": target,
                    "is_direct_mapper_edge": target in adjacency.get(source, set()),
                })

    write_csv(
        DATA_DIR / "figure1" / "selected_city_trajectories.csv",
        trajectory_rows,
        ["city_label", "city_code", "year", "sequence", "node_id", "city_period", "avg_year", "degree", "member_count"],
    )
    write_csv(
        DATA_DIR / "figure1" / "selected_city_path_edges.csv",
        path_rows,
        ["city_label", "city_code", "from_year", "to_year", "pair_sequence", "edge_sequence", "source", "target", "is_direct_mapper_edge"],
    )

    enrichment_rows = []
    for node_id, scores in sorted(enrichment_by_node.items()):
        for tech in SELECTED_TECHS:
            enrichment_rows.append({
                "node_id": node_id,
                "tech_field": tech,
                "enrichment_score": scores.get(tech, 0),
            })
    write_csv(
        DATA_DIR / "figure3" / "selected_tech_node_enrichment.csv",
        enrichment_rows,
        ["node_id", "tech_field", "enrichment_score"],
    )

    print(
        f"Exported NetworkX node-link graph with {len(node_link_nodes)} nodes "
        f"and {len(links)} links ({layout_source})"
    )


if __name__ == "__main__":
    main()
