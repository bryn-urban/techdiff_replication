#!/usr/bin/env Rscript

suppressPackageStartupMessages({
  library(dplyr)
  library(readr)
  library(tidyr)
  library(fixest)
})

args <- commandArgs(trailingOnly = FALSE)
file_arg <- args[grepl("^--file=", args)]
script_path <- if (length(file_arg) > 0) sub("^--file=", "", file_arg[[1]]) else "export_figure_data.R"
rep_dir <- dirname(normalizePath(script_path))
repo_root <- normalizePath(file.path(rep_dir, "../.."))
code_dir <- file.path(repo_root, "code")
data_dir <- file.path(rep_dir, "data")

dir.create(data_dir, showWarnings = FALSE, recursive = TRUE)
for (subdir in c("figure2", "figure3", "figure4", "figure5")) {
  dir.create(file.path(data_dir, subdir), showWarnings = FALSE, recursive = TRUE)
}

setwd(code_dir)

write_csv_safe <- function(df, path) {
  dir.create(dirname(path), showWarnings = FALSE, recursive = TRUE)
  readr::write_csv(df, path)
  message("wrote ", path, " (", nrow(df), " rows)")
}

label_diff_trend <- function(x) {
  case_when(
    x == "increasing" ~ "Increasing",
    x == "decreasing" ~ "Decreasing",
    x == "no trend" ~ "V-shaped",
    TRUE ~ x
  )
}

# Figure 2 --------------------------------------------------------------------
tech_jump_diff <- read_csv(
  "data/regression_data/cross_data/jump_diff_cross_cn_2_15_0.55_single_cosine_n2v.csv",
  show_col_types = FALSE,
  col_types = cols(city_code = col_character())
)

city_trend <- read_csv(
  "data/results/city_trend.csv",
  show_col_types = FALSE,
  col_types = cols(city_code = col_character())
)

figure2_city_metrics <- tech_jump_diff %>%
  mutate(
    distance_norm = (distance - min(distance, na.rm = TRUE)) /
      (max(distance, na.rm = TRUE) - min(distance, na.rm = TRUE)),
    degree_centrality_norm = (degree_centrality - min(degree_centrality, na.rm = TRUE)) /
      (max(degree_centrality, na.rm = TRUE) - min(degree_centrality, na.rm = TRUE))
  )

jump_threshold <- quantile(figure2_city_metrics$distance_norm, probs = 0.85, na.rm = TRUE)
diff_threshold <- quantile(figure2_city_metrics$degree_centrality_norm, probs = 0.85, na.rm = TRUE)

figure2_city_metrics <- figure2_city_metrics %>%
  mutate(
    quadrant = case_when(
      distance_norm <= jump_threshold & degree_centrality_norm <= diff_threshold ~ "Low Shift Low Diff",
      distance_norm > jump_threshold & degree_centrality_norm <= diff_threshold ~ "High Shift Low Diff",
      distance_norm <= jump_threshold & degree_centrality_norm > diff_threshold ~ "Low Shift High Diff",
      distance_norm > jump_threshold & degree_centrality_norm > diff_threshold ~ "High Shift High Diff"
    )
  ) %>%
  left_join(
    city_trend %>%
      transmute(
        city_code,
        jump_trend,
        jump_signif,
        jump_coef,
        diff_trend,
        diff_signif,
        diff_coef,
        diff_trend_label = label_diff_trend(diff_trend)
      ),
    by = "city_code"
  )

write_csv_safe(
  figure2_city_metrics,
  file.path(data_dir, "figure2", "city_shift_differentiation.csv")
)

write_csv_safe(
  tibble(
    metric = c("shift", "differentiation"),
    threshold_quantile = 0.85,
    threshold_value = c(as.numeric(jump_threshold), as.numeric(diff_threshold))
  ),
  file.path(data_dir, "figure2", "thresholds.csv")
)

density_rows <- bind_rows(
  {
    d <- density(figure2_city_metrics$distance_norm, from = 0, to = 1, na.rm = TRUE)
    tibble(metric = "shift", x = d$x, density = d$y)
  },
  {
    d <- density(figure2_city_metrics$degree_centrality_norm, from = 0, to = 1, na.rm = TRUE)
    tibble(metric = "differentiation", x = d$x, density = d$y)
  }
)
write_csv_safe(density_rows, file.path(data_dir, "figure2", "density_curves.csv"))

tech_diff_year <- read_csv(
  "data/regression_data/panel_data/tech_diff_year.csv",
  show_col_types = FALSE,
  col_types = cols(city_code = col_character())
)

trend_year <- tech_diff_year %>%
  mutate(
    degree_centrality_norm = (degree_centrality - min(degree_centrality, na.rm = TRUE)) /
      (max(degree_centrality, na.rm = TRUE) - min(degree_centrality, na.rm = TRUE))
  ) %>%
  left_join(city_trend %>% select(city_code, diff_trend), by = "city_code") %>%
  group_by(year, diff_trend) %>%
  summarise(
    differentiation = mean(degree_centrality_norm, na.rm = TRUE),
    se_differentiation = sd(degree_centrality_norm, na.rm = TRUE) / sqrt(n()),
    count = n(),
    .groups = "drop"
  ) %>%
  mutate(diff_trend_label = label_diff_trend(diff_trend))

write_csv_safe(trend_year, file.path(data_dir, "figure2", "differentiation_trend_summary.csv"))

trend_shares <- city_trend %>%
  count(diff_trend, name = "count") %>%
  mutate(
    percentage = count / sum(count) * 100,
    diff_trend_label = label_diff_trend(diff_trend)
  )

write_csv_safe(trend_shares, file.path(data_dir, "figure2", "differentiation_trend_shares.csv"))

write_csv_safe(
  figure2_city_metrics %>%
    select(city, city_code, quadrant, diff_trend, diff_trend_label),
  file.path(data_dir, "figure2", "map_city_groups.csv")
)

# Figure 3 --------------------------------------------------------------------
selected_tech_fields <- c("Computer technology", "Semiconductors", "Civil engineering", "Food chemistry")

ubiquity_rank <- read_csv("data/results/ubiquity/ubiquity_rank.csv", show_col_types = FALSE) %>%
  mutate(is_selected_tech = tech_field %in% selected_tech_fields)

write_csv_safe(ubiquity_rank, file.path(data_dir, "figure3", "ubiquity_rank.csv"))

distance_to_tech <- read_csv(
  "data/results/ubiquity/distance_to_enriched_tech.csv",
  show_col_types = FALSE,
  col_types = cols(city_code = col_character())
)

proximity_growth <- distance_to_tech %>%
  filter(tech %in% selected_tech_fields) %>%
  group_by(city, city_code, tech) %>%
  summarise(d_ic = mean(d_ic), .groups = "drop") %>%
  left_join(
    distance_to_tech %>%
      filter(tech %in% selected_tech_fields, year > 2014) %>%
      group_by(city_code, tech) %>%
      summarise(d_ic_final = mean(d_ic), .groups = "drop"),
    by = c("city_code", "tech")
  ) %>%
  left_join(
    distance_to_tech %>%
      filter(tech %in% selected_tech_fields, year < 2008) %>%
      group_by(city_code, tech) %>%
      summarise(d_ic_baseline = mean(d_ic), .groups = "drop"),
    by = c("city_code", "tech")
  ) %>%
  left_join(city_trend %>% select(city_code, diff_trend), by = "city_code") %>%
  mutate(
    d_ic_growth = d_ic_final / d_ic_baseline,
    diff_trend_label = label_diff_trend(diff_trend)
  ) %>%
  filter(!is.na(d_ic_growth))

write_csv_safe(proximity_growth, file.path(data_dir, "figure3", "proximity_growth.csv"))

# Figure 4 --------------------------------------------------------------------
process_city_stats <- function(data, year_value) {
  data %>%
    select(
      `年份`, `市代码`,
      `年末户籍人口_万人_全市`,
      `地区生产总值_当年价格_亿元_全市`,
      `在岗职工平均工资_元_全市`,
      `地方一般公共预算收入_万元_全市`,
      `规模以上工业企业主要财务指标_利润总额_万元_全市`
    ) %>%
    rename(
      year = `年份`,
      city_code = `市代码`,
      pop = `年末户籍人口_万人_全市`,
      gdp = `地区生产总值_当年价格_亿元_全市`,
      wage = `在岗职工平均工资_元_全市`,
      fiscal_rev = `地方一般公共预算收入_万元_全市`,
      profit = `规模以上工业企业主要财务指标_利润总额_万元_全市`
    ) %>%
    mutate(city_code = as.character(city_code)) %>%
    filter(year == year_value) %>%
    mutate(gdp_per = gdp / pop)
}

calculate_growth_stats <- function(current_data, past_data) {
  current_data %>%
    left_join(past_data, by = "city_code") %>%
    mutate(
      gdp_growth = log(gdp.x / gdp.y),
      gdp_per_growth = log(gdp_per.x / gdp_per.y),
      wage_growth = log(wage.x / wage.y),
      fiscal_rev_growth = log(fiscal_rev.x / fiscal_rev.y),
      profit_growth = log(profit.x / profit.y)
    )
}

complexity_df <- read_csv(
  "data/results/rci/complexity_rci.csv",
  show_col_types = FALSE,
  col_types = cols(city_code = col_character())
)
city_yb <- read_csv(
  "data/city_economic/city_statistical_yb_cleaned.csv",
  show_col_types = FALSE,
  col_types = cols(`市代码` = col_character())
)

city_stats_growth <- calculate_growth_stats(
  process_city_stats(city_yb, 2018),
  process_city_stats(city_yb, 2003)
)

growthmodel <- tech_jump_diff %>%
  left_join(city_stats_growth, by = "city_code") %>%
  left_join(complexity_df, by = "city_code") %>%
  mutate(
    shift = as.numeric(scale(distance)),
    differentiation = as.numeric(scale(degree_centrality)),
    complexity = as.numeric(scale(RCI)),
    gdp.y = as.numeric(scale(gdp.y)),
    gdp_per.y = as.numeric(scale(gdp_per.y)),
    fiscal_rev.y = as.numeric(scale(fiscal_rev.y)),
    wage.y = as.numeric(scale(wage.y)),
    profit.y = as.numeric(scale(profit.y))
  )

write_csv_safe(growthmodel, file.path(data_dir, "figure4", "model_input.csv"))

make_prediction_data <- function(model_data, response_var, y_label) {
  diff_seq <- seq(min(model_data$degree_centrality, na.rm = TRUE),
                  max(model_data$degree_centrality, na.rm = TRUE),
                  length.out = 100)
  shift_seq <- seq(min(model_data$distance, na.rm = TRUE),
                   max(model_data$distance, na.rm = TRUE),
                   length.out = 100)

  if (response_var == "gdp_growth") {
    diff_model <- feols(gdp_growth ~ gdp.y + degree_centrality, data = model_data)
    shift_model <- feols(gdp_growth ~ gdp.y + distance, data = model_data)
    mean_init <- mean(model_data$gdp.y, na.rm = TRUE)
    diff_newdata <- data.frame(gdp.y = rep(mean_init, 100), degree_centrality = diff_seq)
    shift_newdata <- data.frame(gdp.y = rep(mean_init, 100), distance = shift_seq)
    diff_x <- model.matrix(~ gdp.y + degree_centrality, data = diff_newdata)
    shift_x <- model.matrix(~ gdp.y + distance, data = shift_newdata)
  } else if (response_var == "gdp_per_growth") {
    diff_model <- feols(gdp_per_growth ~ gdp_per.y + degree_centrality, data = model_data)
    shift_model <- feols(gdp_per_growth ~ gdp_per.y + distance, data = model_data)
    mean_init <- mean(model_data$gdp_per.y, na.rm = TRUE)
    diff_newdata <- data.frame(gdp_per.y = rep(mean_init, 100), degree_centrality = diff_seq)
    shift_newdata <- data.frame(gdp_per.y = rep(mean_init, 100), distance = shift_seq)
    diff_x <- model.matrix(~ gdp_per.y + degree_centrality, data = diff_newdata)
    shift_x <- model.matrix(~ gdp_per.y + distance, data = shift_newdata)
  } else {
    diff_model <- feols(wage_growth ~ wage.y + degree_centrality, data = model_data)
    shift_model <- feols(wage_growth ~ wage.y + distance, data = model_data)
    mean_init <- mean(model_data$wage.y, na.rm = TRUE)
    diff_newdata <- data.frame(wage.y = rep(mean_init, 100), degree_centrality = diff_seq)
    shift_newdata <- data.frame(wage.y = rep(mean_init, 100), distance = shift_seq)
    diff_x <- model.matrix(~ wage.y + degree_centrality, data = diff_newdata)
    shift_x <- model.matrix(~ wage.y + distance, data = shift_newdata)
  }

  diff_pred <- predict(diff_model, newdata = diff_newdata)
  shift_pred <- predict(shift_model, newdata = shift_newdata)
  diff_se <- sqrt(diag(diff_x %*% vcov(diff_model) %*% t(diff_x)))
  shift_se <- sqrt(diag(shift_x %*% vcov(shift_model) %*% t(shift_x)))
  percentiles <- seq(0, 100, length.out = 100)

  bind_rows(
    tibble(
      outcome = y_label,
      response_var = response_var,
      predictor = "Differentiation",
      percentile = percentiles,
      raw_predictor_value = diff_seq,
      prediction = as.numeric(diff_pred),
      ci_lower = as.numeric(diff_pred - 1.96 * diff_se),
      ci_upper = as.numeric(diff_pred + 1.96 * diff_se)
    ),
    tibble(
      outcome = y_label,
      response_var = response_var,
      predictor = "Shift",
      percentile = percentiles,
      raw_predictor_value = shift_seq,
      prediction = as.numeric(shift_pred),
      ci_lower = as.numeric(shift_pred - 1.96 * shift_se),
      ci_upper = as.numeric(shift_pred + 1.96 * shift_se)
    )
  )
}

prediction_curves <- bind_rows(
  make_prediction_data(growthmodel, "gdp_growth", "GDP growth"),
  make_prediction_data(growthmodel, "gdp_per_growth", "GDP per capita growth"),
  make_prediction_data(growthmodel, "wage_growth", "Wage growth")
)

write_csv_safe(prediction_curves, file.path(data_dir, "figure4", "prediction_curves.csv"))

# Figure 5 --------------------------------------------------------------------
baseline_data <- tech_diff_year %>% select(city, city_code, year, degree_centrality)

simulation_files <- tibble(
  scenario = c("Selection", "Imitation"),
  file = c(
    "data/simulation/simulation_output/generative_model/all_tech_diff_year_1_1.2_0.6_1.csv",
    "data/simulation/simulation_output/generative_model/all_tech_diff_year_0_1_1_1.csv"
  )
)

sim_data <- purrr::pmap_dfr(
  simulation_files,
  function(scenario, file) {
    suppressMessages(read_csv(file, show_col_types = FALSE, col_types = cols(city_code = col_character()))) %>%
      select(any_of(c("city", "city_code", "year", "degree_centrality", "replica"))) %>%
      mutate(scenario = scenario)
  }
)

global_min <- min(c(baseline_data$degree_centrality, sim_data$degree_centrality), na.rm = TRUE)
global_max <- max(c(baseline_data$degree_centrality, sim_data$degree_centrality), na.rm = TRUE)

trend_groups <- city_trend %>%
  select(city_code, diff_trend) %>%
  mutate(trend_group = label_diff_trend(diff_trend))

observed_summary <- baseline_data %>%
  mutate(degree_centrality_norm = (degree_centrality - global_min) / (global_max - global_min)) %>%
  left_join(trend_groups, by = "city_code") %>%
  group_by(trend_group, year) %>%
  summarise(
    mean = mean(degree_centrality_norm, na.rm = TRUE),
    se = sd(degree_centrality_norm, na.rm = TRUE) / sqrt(n()),
    count = n(),
    .groups = "drop"
  ) %>%
  mutate(
    scenario = "Observed",
    ci_lower = mean - 1.96 * se,
    ci_upper = mean + 1.96 * se
  )

simulation_summary <- sim_data %>%
  mutate(degree_centrality_norm = (degree_centrality - global_min) / (global_max - global_min)) %>%
  left_join(trend_groups, by = "city_code") %>%
  group_by(scenario, trend_group, year, replica) %>%
  summarise(replica_mean = mean(degree_centrality_norm, na.rm = TRUE), .groups = "drop") %>%
  group_by(scenario, trend_group, year) %>%
  summarise(
    mean = mean(replica_mean, na.rm = TRUE),
    se = sd(replica_mean, na.rm = TRUE) / sqrt(n()),
    count = n(),
    .groups = "drop"
  ) %>%
  mutate(
    ci_lower = mean - 1.96 * se,
    ci_upper = mean + 1.96 * se
  )

simulation_timeseries <- bind_rows(observed_summary, simulation_summary) %>%
  select(scenario, trend_group, year, mean, se, ci_lower, ci_upper, count) %>%
  arrange(trend_group, scenario, year)

write_csv_safe(simulation_timeseries, file.path(data_dir, "figure5", "simulation_group_timeseries.csv"))

message("All non-network figure CSVs exported.")
