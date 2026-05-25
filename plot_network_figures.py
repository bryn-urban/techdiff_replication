#!/usr/bin/env python3
"""Render network panels from the exported NetworkX node-link JSON."""

from __future__ import annotations

import csv
import json
from pathlib import Path

import matplotlib.pyplot as plt
import networkx as nx
from matplotlib.gridspec import GridSpec
from matplotlib.colors import Normalize
from networkx.readwrite import json_graph


REPLICATION_DIR = Path(__file__).resolve().parent
DATA_DIR = REPLICATION_DIR / "data"
OUTPUT_DIR = REPLICATION_DIR / "output"

SELECTED_TECHS = [
    "Computer technology",
    "Semiconductors",
    "Civil engineering",
    "Food chemistry",
]

CITY_COLORS = {
    "Shanghai": "#EA233E",
    "Wuxi": "#EBA51B",
    "Langfang": "#1F3A8F",
    "Dalian": "#4B9F82",
}

TREND_COLORS = {
    "Decreasing": "#EA233E",
    "Increasing": "#4B9F82",
    "V-shaped": "#1F3A8F",
}


def read_csv_rows(path: Path) -> list[dict]:
    with path.open(newline="", encoding="utf-8") as f:
        return list(csv.DictReader(f))


def node_sizes(graph, scale=8.0):
    return [graph.nodes[node].get("scaled_size", 8) * scale for node in graph.nodes]


def draw_base_network(
    ax,
    graph,
    pos,
    node_values,
    cmap,
    title=None,
    colorbar_label=None,
    norm=None,
    node_alpha=0.85,
    edge_alpha=0.5,
    edge_width=0.55,
    size_scale=8.0,
):
    values = [node_values.get(node, 0) for node in graph.nodes]
    sizes = node_sizes(graph, scale=size_scale)
    nx.draw_networkx_edges(
        graph,
        pos,
        ax=ax,
        width=edge_width,
        alpha=edge_alpha,
        edge_color="#d3d3d3",
    )
    nodes = nx.draw_networkx_nodes(
        graph,
        pos,
        ax=ax,
        node_size=sizes,
        node_color=values,
        cmap=cmap,
        vmin=norm.vmin if norm else None,
        vmax=norm.vmax if norm else None,
        linewidths=0.15,
        edgecolors="#d3d3d3",
        alpha=node_alpha,
    )
    if title:
        ax.set_title(title, fontsize=9)
    ax.set_axis_off()
    ax.set_aspect("equal")
    if colorbar_label:
        cax = ax.inset_axes([0.05, 0.08, 0.025, 0.28])
        cbar = plt.colorbar(nodes, cax=cax, orientation="vertical")
        cbar.set_label(colorbar_label, fontsize=8)
        cbar.ax.tick_params(labelsize=7)


def draw_grey_network(ax, graph, pos, size_scale=5.5):
    nx.draw_networkx_edges(
        graph,
        pos,
        ax=ax,
        width=0.35,
        alpha=0.4,
        edge_color="#d3d3d3",
    )
    nx.draw_networkx_nodes(
        graph,
        pos,
        ax=ax,
        node_size=node_sizes(graph, scale=size_scale),
        node_color="#d3d3d3",
        edgecolors="#d3d3d3",
        linewidths=0.1,
        alpha=0.65,
    )
    ax.set_axis_off()
    ax.set_aspect("equal")


def main() -> None:
    OUTPUT_DIR.mkdir(parents=True, exist_ok=True)
    graph_data = json.loads((DATA_DIR / "shared" / "mapper_graph.node_link.json").read_text(encoding="utf-8"))
    graph = json_graph.node_link_graph(graph_data)
    if all("x" in graph.nodes[node] and "y" in graph.nodes[node] for node in graph.nodes):
        pos = {node: (graph.nodes[node]["x"], graph.nodes[node]["y"]) for node in graph.nodes}
    else:
        pos = nx.spring_layout(graph, seed=100, weight="weight")

    avg_year = {node: graph.nodes[node].get("avg_year") or 0 for node in graph.nodes}
    year_norm = Normalize(vmin=2003, vmax=2017)

    # Figure 1: manuscript-style large network + selected city network panels.
    path_rows = read_csv_rows(DATA_DIR / "figure1" / "selected_city_path_edges.csv")
    trajectory_rows = read_csv_rows(DATA_DIR / "figure1" / "selected_city_trajectories.csv")

    fig = plt.figure(figsize=(12, 6))
    gs = GridSpec(2, 3, figure=fig, width_ratios=[2.05, 1, 1], height_ratios=[1, 1], wspace=0.05, hspace=0.12)
    ax_main = fig.add_subplot(gs[:, 0])
    draw_base_network(
        ax_main,
        graph,
        pos,
        avg_year,
        "magma",
        colorbar_label="Average year",
        norm=year_norm,
        node_alpha=0.8,
        edge_alpha=0.5,
        edge_width=0.45,
        size_scale=8.5,
    )

    cities = ["Shanghai", "Wuxi", "Langfang", "Dalian"]
    for idx, city in enumerate(cities):
        ax = fig.add_subplot(gs[idx // 2, idx % 2 + 1])
        draw_grey_network(ax, graph, pos, size_scale=4.8)

        city_path_rows = [row for row in path_rows if row["city_label"] == city]
        for row in city_path_rows:
            source = row["source"]
            target = row["target"]
            if source in pos and target in pos:
                ax.plot(
                    [pos[source][0], pos[target][0]],
                    [pos[source][1], pos[target][1]],
                    color="black",
                    linewidth=0.85,
                    alpha=0.75,
                    zorder=4,
                )

        city_trajectory_rows = sorted(
            [row for row in trajectory_rows if row["city_label"] == city],
            key=lambda row: int(row["sequence"]),
        )
        city_nodes = [row["node_id"] for row in city_trajectory_rows if row["node_id"] in pos]
        city_years = [int(row["year"]) for row in city_trajectory_rows if row["node_id"] in pos]
        if city_nodes:
            nx.draw_networkx_nodes(
                graph,
                pos,
                nodelist=city_nodes,
                ax=ax,
                node_size=[graph.nodes[node].get("scaled_size", 8) * 7 for node in city_nodes],
                node_color=city_years,
                cmap="magma",
                vmin=2003,
                vmax=2017,
                edgecolors="black",
                linewidths=0.25,
                alpha=0.9,
            )
        ax.set_title(city, fontsize=9)

    fig.subplots_adjust(left=0.02, right=0.99, bottom=0.03, top=0.97)
    fig.savefig(OUTPUT_DIR / "figure1.pdf", bbox_inches="tight")
    plt.close(fig)

    # Extra compact all-trajectory network, useful for data checking.
    fig, ax = plt.subplots(figsize=(8, 7))
    draw_base_network(
        ax,
        graph,
        pos,
        avg_year,
        "magma",
        "Mapper technological positioning network",
        "Average year",
        norm=year_norm,
        size_scale=8.0,
    )
    for row in path_rows:
        source = row["source"]
        target = row["target"]
        city = row["city_label"]
        if source in pos and target in pos:
            ax.plot(
                [pos[source][0], pos[target][0]],
                [pos[source][1], pos[target][1]],
                color=CITY_COLORS.get(city, "black"),
                linewidth=1.2,
                alpha=0.8,
                zorder=4,
            )

    handles = [
        plt.Line2D([0], [0], color=color, lw=2, label=city)
        for city, color in CITY_COLORS.items()
    ]
    ax.legend(handles=handles, loc="lower left", frameon=False, fontsize=8)
    fig.tight_layout()
    fig.savefig(OUTPUT_DIR / "figure1_trajectory_check.pdf", bbox_inches="tight")
    plt.close(fig)

    # Figure 3 selected enrichment network helper.
    fig, axes = plt.subplots(2, 2, figsize=(8, 7))
    axes = axes.ravel()
    for ax, tech in zip(axes, SELECTED_TECHS):
        values = {
            node: graph.nodes[node].get("enrichment_scores", {}).get(tech, 0)
            for node in graph.nodes
        }
        draw_base_network(
            ax,
            graph,
            pos,
            values,
            "BuPu",
            tech,
            "Enrichment",
            norm=Normalize(vmin=0, vmax=1),
            node_alpha=0.9,
            edge_alpha=0.5,
            edge_width=0.45,
            size_scale=6.5,
        )

    fig.tight_layout()
    fig.savefig(OUTPUT_DIR / "figure3_network.pdf", bbox_inches="tight")
    plt.close(fig)

    # Figure 3 combined: network enrichment + ubiquity rank + proximity scatter.
    ubiquity_rows = read_csv_rows(DATA_DIR / "figure3" / "ubiquity_rank.csv")
    ubiquity_rows.sort(key=lambda r: float(r["total_sum"]), reverse=True)
    proximity_rows = read_csv_rows(DATA_DIR / "figure3" / "proximity_growth.csv")

    fig = plt.figure(figsize=(12, 10))
    gs = GridSpec(3, 4, figure=fig, height_ratios=[1.05, 1.05, 1.0], hspace=0.45, wspace=0.35)

    network_axes = [
        fig.add_subplot(gs[0, 0]),
        fig.add_subplot(gs[0, 1]),
        fig.add_subplot(gs[1, 0]),
        fig.add_subplot(gs[1, 1]),
    ]
    for ax, tech in zip(network_axes, SELECTED_TECHS):
        values = {
            node: graph.nodes[node].get("enrichment_scores", {}).get(tech, 0)
            for node in graph.nodes
        }
        draw_base_network(
            ax,
            graph,
            pos,
            values,
            "BuPu",
            tech,
            norm=Normalize(vmin=0, vmax=1),
            node_alpha=0.9,
            edge_alpha=0.5,
            edge_width=0.4,
            size_scale=5.6,
        )

    rank_ax = fig.add_subplot(gs[0:2, 2:4])
    y_positions = list(range(len(ubiquity_rows)))
    totals = [float(r["total_sum"]) for r in ubiquity_rows]
    labels = [r["tech_field"] for r in ubiquity_rows]
    colors = ["#DC576A" if r["is_selected_tech"].lower() == "true" else "#1F3A8F" for r in ubiquity_rows]
    rank_ax.plot(totals, y_positions, color="#1F3A8F", linewidth=0.9)
    rank_ax.scatter(totals, y_positions, s=18, facecolors="white", edgecolors=colors, linewidths=1)
    rank_ax.set_yticks(y_positions)
    rank_ax.set_yticklabels(labels, fontsize=6)
    rank_ax.invert_yaxis()
    rank_ax.set_xlabel("Ubiquity", fontsize=8)
    rank_ax.set_title("Ubiquity rank", fontsize=10)
    rank_ax.tick_params(axis="x", labelsize=7)
    rank_ax.spines[["top", "right"]].set_visible(False)

    for idx, tech in enumerate(SELECTED_TECHS):
        ax = fig.add_subplot(gs[2, idx])
        rows = [r for r in proximity_rows if r["tech"] == tech]
        for trend, color in TREND_COLORS.items():
            trend_rows = [r for r in rows if r["diff_trend_label"] == trend]
            ax.scatter(
                [float(r["d_ic"]) for r in trend_rows],
                [float(r["d_ic_growth"]) for r in trend_rows],
                s=8,
                alpha=0.65,
                color=color,
                label=trend if idx == 0 else None,
            )
        ax.axhline(1, color="grey", linestyle="--", linewidth=0.7, alpha=0.7)
        ax.set_title(tech, fontsize=8)
        ax.set_xlabel("Proximity", fontsize=7)
        if idx == 0:
            ax.set_ylabel("Growth ratio", fontsize=7)
        ax.tick_params(labelsize=6)
        ax.spines[["top", "right"]].set_visible(False)

    handles = [
        plt.Line2D([0], [0], marker="o", linestyle="", color=color, label=trend, markersize=4)
        for trend, color in TREND_COLORS.items()
    ]
    fig.legend(handles=handles, loc="lower center", ncol=3, frameon=False, fontsize=8)
    fig.subplots_adjust(left=0.12, right=0.98, top=0.96, bottom=0.08, hspace=0.45, wspace=0.35)
    fig.savefig(OUTPUT_DIR / "figure3.pdf", bbox_inches="tight")
    plt.close(fig)

    print(f"Rendered network figures to {OUTPUT_DIR}")


if __name__ == "__main__":
    main()
