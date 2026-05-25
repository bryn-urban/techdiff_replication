#!/usr/bin/env Rscript

suppressPackageStartupMessages({
  library(dplyr)
  library(readr)
  library(ggplot2)
  library(patchwork)
  library(sf)
})

args <- commandArgs(trailingOnly = FALSE)
file_arg <- args[grepl("^--file=", args)]
script_path <- if (length(file_arg) > 0) sub("^--file=", "", file_arg[[1]]) else "plot_figure_data.R"
rep_dir <- dirname(normalizePath(script_path))
repo_root <- normalizePath(file.path(rep_dir, "../.."))
code_dir <- file.path(repo_root, "code")
data_dir <- file.path(rep_dir, "data")
output_dir <- file.path(rep_dir, "output")
dir.create(output_dir, showWarnings = FALSE, recursive = TRUE)

trend_colors <- c("V-shaped" = "#1F3A8F", "Increasing" = "#4B9F82", "Decreasing" = "#EA233E")
quad_colors <- c(
  "Low Shift Low Diff" = "#5AC8C8",
  "High Shift Low Diff" = "#5698B9",
  "Low Shift High Diff" = "#8C62AA",
  "High Shift High Diff" = "#BE64AC"
)
predictor_colors <- c("Differentiation" = "#988CB6", "Shift" = "#ACE4E4")
scenario_colors <- c("Observed" = "#787878", "Imitation" = "#EA233E", "Selection" = "#0000FF")

# Figure 2 --------------------------------------------------------------------
city_metrics <- read_csv(file.path(data_dir, "figure2", "city_shift_differentiation.csv"), show_col_types = FALSE)
thresholds <- read_csv(file.path(data_dir, "figure2", "thresholds.csv"), show_col_types = FALSE)
density_curves <- read_csv(file.path(data_dir, "figure2", "density_curves.csv"), show_col_types = FALSE)
trend_summary <- read_csv(file.path(data_dir, "figure2", "differentiation_trend_summary.csv"), show_col_types = FALSE)
trend_shares <- read_csv(file.path(data_dir, "figure2", "differentiation_trend_shares.csv"), show_col_types = FALSE)
map_city_groups <- read_csv(file.path(data_dir, "figure2", "map_city_groups.csv"), show_col_types = FALSE, col_types = cols(city_code = col_character()))

shift_threshold <- thresholds$threshold_value[thresholds$metric == "shift"]
diff_threshold <- thresholds$threshold_value[thresholds$metric == "differentiation"]

p2_scatter <- ggplot(city_metrics, aes(distance_norm, degree_centrality_norm, color = quadrant)) +
  geom_point(size = 1.8, alpha = 0.7) +
  geom_vline(xintercept = shift_threshold, linetype = "dashed", color = "grey50") +
  geom_hline(yintercept = diff_threshold, linetype = "dashed", color = "grey50") +
  scale_color_manual(values = quad_colors) +
  labs(x = "Shift", y = "Differentiation", color = NULL) +
  theme_classic() +
  theme(legend.position = "none")

p2_density <- ggplot(density_curves, aes(x, density, fill = metric, color = metric)) +
  geom_area(alpha = 0.45) +
  facet_wrap(~ metric, scales = "free_y", ncol = 2) +
  scale_fill_manual(values = c("shift" = "#ACE4E4", "differentiation" = "#988CB6")) +
  scale_color_manual(values = c("shift" = "#ACE4E4", "differentiation" = "#988CB6")) +
  labs(x = NULL, y = "Density") +
  theme_classic() +
  theme(legend.position = "none")

p2_trends <- ggplot(trend_summary, aes(year, differentiation, color = diff_trend_label, group = diff_trend_label)) +
  geom_line(linewidth = 1) +
  geom_point(size = 1.8) +
  geom_errorbar(aes(ymin = differentiation - se_differentiation, ymax = differentiation + se_differentiation), width = 0.15, alpha = 0.6) +
  scale_color_manual(values = trend_colors) +
  scale_x_continuous(breaks = c(2003, 2007, 2012, 2017)) +
  labs(x = "Year", y = "Differentiation", color = NULL) +
  theme_classic()

p2_share <- ggplot(trend_shares, aes(diff_trend_label, percentage, fill = diff_trend_label)) +
  geom_col(width = 0.6, alpha = 0.8) +
  scale_fill_manual(values = trend_colors) +
  labs(x = NULL, y = "% cities") +
  theme_classic() +
  theme(legend.position = "none")

citymap <- read_sf(file.path(code_dir, "visualization", "shape_file", "市.shp")) %>%
  mutate(`市代码` = as.character(as.integer(`市代码`)))
cn <- read_sf(file.path(code_dir, "visualization", "map_file", "九段线.geojson"))
hax <- read_sf(file.path(code_dir, "visualization", "map_file", "海岸线", "海岸线.shp"))

p2_map <- citymap %>%
  left_join(map_city_groups, by = c("市代码" = "city_code")) %>%
  ggplot() +
  geom_sf(data = hax, color = "#e7e7e7", linewidth = 0.2) +
  geom_sf(data = cn, color = "#a2a2a2", fill = NA, linewidth = 0.1) +
  geom_sf(aes(fill = diff_trend_label), color = "#e9e9e9", linewidth = 0.02, alpha = 0.65) +
  coord_sf(
    crs = "+proj=lcc +lat_1=30 +lat_2=62 +lat_0=0 +lon_0=105 +x_0=0 +y_0=0 +ellps=krass +units=m +no_defs",
    xlim = c(-3500000, 3090000)
  ) +
  scale_fill_manual(values = trend_colors, na.value = "#F7F7F6") +
  labs(fill = "Differentiation") +
  theme_void() +
  theme(legend.position = "bottom")

fig2 <- (p2_density | p2_scatter) / (p2_trends | p2_share | p2_map)
ggsave(file.path(output_dir, "figure2.pdf"), fig2, width = 10, height = 7, bg = "white")

# Figure 3 --------------------------------------------------------------------
ubiquity_rank <- read_csv(file.path(data_dir, "figure3", "ubiquity_rank.csv"), show_col_types = FALSE)
proximity_growth <- read_csv(file.path(data_dir, "figure3", "proximity_growth.csv"), show_col_types = FALSE)

p3_rank <- ubiquity_rank %>%
  arrange(desc(total_sum)) %>%
  mutate(tech_field = factor(tech_field, levels = tech_field)) %>%
  ggplot(aes(total_sum, tech_field, color = is_selected_tech)) +
  geom_path(aes(group = 1), color = "#1F3A8F", linewidth = 0.7) +
  geom_point(size = 2) +
  scale_color_manual(values = c("FALSE" = "#1F3A8F", "TRUE" = "#DC576A")) +
  labs(x = "Ubiquity", y = NULL) +
  theme_classic() +
  theme(legend.position = "none", axis.text.y = element_text(size = 7))

p3_scatter <- ggplot(proximity_growth, aes(d_ic, d_ic_growth, color = diff_trend_label)) +
  geom_hline(yintercept = 1, linetype = "dashed", color = "grey55") +
  geom_point(alpha = 0.65, size = 1.5) +
  facet_wrap(~ tech, scales = "free_x", nrow = 1) +
  scale_color_manual(values = trend_colors) +
  labs(x = "Proximity to enriched tech", y = "Proximity growth ratio", color = NULL) +
  theme_classic() +
  theme(legend.position = "bottom")

fig3_data <- p3_rank / p3_scatter + plot_layout(heights = c(1.3, 1))
ggsave(file.path(output_dir, "figure3_rank_scatter.pdf"), fig3_data, width = 11, height = 8, bg = "white")

# Figure 4 --------------------------------------------------------------------
prediction_curves <- read_csv(file.path(data_dir, "figure4", "prediction_curves.csv"), show_col_types = FALSE)

fig4 <- ggplot(prediction_curves, aes(percentile, prediction, color = predictor, fill = predictor)) +
  geom_ribbon(aes(ymin = ci_lower, ymax = ci_upper), alpha = 0.18, color = NA) +
  geom_line(linewidth = 1) +
  facet_wrap(~ outcome, nrow = 1) +
  scale_color_manual(values = predictor_colors) +
  scale_fill_manual(values = predictor_colors) +
  scale_x_continuous(breaks = seq(0, 100, 25)) +
  labs(x = "Percentile of predictors", y = "Predicted growth", color = NULL, fill = NULL) +
  theme_classic() +
  theme(legend.position = "top", legend.background = element_rect(fill = "white", color = NA))

ggsave(file.path(output_dir, "figure4.pdf"), fig4, width = 10, height = 3.6, bg = "white")

# Figure 5 --------------------------------------------------------------------
simulation_ts <- read_csv(file.path(data_dir, "figure5", "simulation_group_timeseries.csv"), show_col_types = FALSE)

fig5 <- ggplot(simulation_ts, aes(year, mean, color = scenario, group = scenario)) +
  annotate("rect", xmin = 2007, xmax = Inf, ymin = -Inf, ymax = Inf, fill = "grey90", alpha = 0.25) +
  geom_line(aes(linetype = scenario), linewidth = 0.9) +
  facet_wrap(~ trend_group, scales = "free_y", ncol = 1) +
  scale_color_manual(values = scenario_colors) +
  scale_linetype_manual(values = c("Observed" = "solid", "Imitation" = "22", "Selection" = "22")) +
  scale_x_continuous(breaks = c(2003, 2007, 2012, 2017)) +
  labs(x = "Year", y = "Differentiation", color = NULL, linetype = NULL) +
  theme_bw() +
  theme(panel.grid = element_blank(), legend.position = "bottom")

ggsave(file.path(output_dir, "figure5.pdf"), fig5, width = 7, height = 8, bg = "white")

message("Rendered CSV-driven figures to ", output_dir)
