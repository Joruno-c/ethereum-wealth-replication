# Audit copy with relative paths. For replication run Rscript --vanilla h12/run.R
suppressPackageStartupMessages({
  library(dplyr)
  library(readr)
  library(haven)
  library(sandwich)
  library(lmtest)
  library(tidyr)
  library(writexl)
  library(ggplot2)
})

root <- "h12"
outdir <- file.path("outputs", "h12", "original")
figdir <- file.path("outputs", "h12", "original")
dir.create(outdir, showWarnings = FALSE, recursive = TRUE)
dir.create(figdir, showWarnings = FALSE, recursive = TRUE)

market_ctrl <- c("eth_return", "realized_vol", "usd_index", "weekend")
full_ctrl <- c(market_ctrl, "active_addr_cnt", "us_macro_day")
sh_event <- as.Date("2023-04-12")
st_event <- as.Date("2022-09-15")
hac_lag <- 7

stars <- function(p) {
  ifelse(p < 0.01, "***", ifelse(p < 0.05, "**", ifelse(p < 0.10, "*", "")))
}

fmt_num <- function(x, digits = 4) {
  formatC(x, format = "f", digits = digits)
}

fmt_cell <- function(est, se, p, digits = 4) {
  paste0(fmt_num(est, digits), stars(p), " (", fmt_num(se, digits), ")")
}

build_formula <- function(yvar, ctrl_vars = character()) {
  rhs <- c("trend", "post", "post_trend", ctrl_vars)
  as.formula(paste(yvar, "~", paste(rhs, collapse = " + ")))
}

nw_extract <- function(fit, terms = c("trend", "post", "post_trend"), lag = hac_lag) {
  vc <- NeweyWest(fit, lag = lag, prewhite = FALSE, adjust = TRUE)
  ct <- coeftest(fit, vcov. = vc)
  tibble(
    term = rownames(ct),
    estimate = unname(ct[, 1]),
    std_error = unname(ct[, 2]),
    statistic = unname(ct[, 3]),
    p_value = unname(ct[, 4])
  ) %>%
    filter(term %in% terms)
}

fit_spec <- function(df, yvar, ctrl_vars = character(), lag = hac_lag) {
  fit <- lm(build_formula(yvar, ctrl_vars), data = df)
  td <- nw_extract(fit, lag = lag) %>%
    mutate(cell = fmt_cell(estimate, std_error, p_value))
  list(
    fit = fit,
    terms = td,
    adj_r2 = summary(fit)$adj.r.squared,
    n = nobs(fit),
    controls = if (length(ctrl_vars) == 0) "No controls" else paste(ctrl_vars, collapse = ", ")
  )
}

theme_paper <- function() {
  theme_minimal(base_family = "Times New Roman", base_size = 12) +
    theme(
      panel.grid.minor = element_blank(),
      panel.grid.major.x = element_blank(),
      panel.grid.major.y = element_line(color = "grey85", linewidth = 0.3),
      axis.title = element_text(color = "black"),
      axis.text = element_text(color = "black"),
      plot.title = element_text(face = "bold", hjust = 0),
      plot.subtitle = element_text(hjust = 0),
      legend.position = "none",
      strip.text = element_text(face = "bold"),
      strip.background = element_blank()
    )
}

panel_table <- function(panel_specs, title_note) {
  coef_order <- c("trend", "post", "post_trend")
  coef_labels <- c(
    trend = "Trend",
    post = "Post",
    post_trend = "Post x trend"
  )

  pieces <- lapply(panel_specs, function(spec) {
    fit_obj <- fit_spec(spec$data, spec$yvar, spec$ctrl_vars)
    coef_rows <- fit_obj$terms %>%
      mutate(row_label = unname(coef_labels[term])) %>%
      select(row_label, cell)

    extra_rows <- tibble(
      row_label = c("Controls", "Daily regression observations", "Underlying construction count", "HAC lag", "Adj. R2"),
      cell = c(
        spec$controls_label,
        spec$daily_obs_display,
        spec$obs_display,
        as.character(hac_lag),
        fmt_num(fit_obj$adj_r2, 4)
      )
    )

    bind_rows(coef_rows, extra_rows) %>%
      rename(!!spec$panel_label := cell)
  })

  table_df <- Reduce(function(x, y) full_join(x, y, by = "row_label"), pieces)
  notes <- tibble(
    note = c(
      title_note,
      paste0(
        "Coefficient cells report Newey-West HAC estimates with standard errors in parentheses. ",
        "The preferred baseline uses market controls only: ",
        paste(market_ctrl, collapse = ", "),
        "."
      ),
      "Daily regression observations report the number of dated rows used in the fitted Newey-West regression.",
      "Underlying construction count reports the total number of entity-day or tail-entity observations used to construct the daily outcome series.",
      "Interpretation in the manuscript should focus on the coefficient on Post x trend."
    )
  )
  list(table = table_df, notes = notes)
}

control_sensitivity_rows <- function(df, yvar, event_label, outcome_label) {
  specs <- list(
    "No controls" = character(),
    "Market controls only" = market_ctrl,
    "Full controls" = full_ctrl
  )

  out <- tibble(
    event_window = event_label,
    outcome = outcome_label
  )

  for (nm in names(specs)) {
    fit_obj <- fit_spec(df, yvar, specs[[nm]])
    td <- fit_obj$terms %>% filter(term == "post_trend")
    key <- gsub("[^A-Za-z]", "", nm)
    out[[nm]] <- td$cell
    out[[paste0(key, "_coef")]] <- td$estimate
    out[[paste0(key, "_p")]] <- td$p_value
  }

  vals <- c(out$Nocontrols_coef, out$Marketcontrolsonly_coef, out$Fullcontrols_coef)
  same_sign <- length(unique(sign(vals))) == 1
  out$direction_stable <- ifelse(same_sign, "Yes", "No")
  out$manuscript_rule <- ifelse(
    same_sign,
    "Appendix table; summarize briefly in text",
    "Discuss in main text and weaken conclusion if needed"
  )
  out
}

desc_stats <- function(df, vars) {
  bind_rows(lapply(vars, function(v) {
    x <- df[[v]]
    tibble(
      variable = v,
      mean = mean(x, na.rm = TRUE),
      sd = sd(x, na.rm = TRUE),
      min = min(x, na.rm = TRUE),
      p25 = as.numeric(quantile(x, 0.25, na.rm = TRUE)),
      median = median(x, na.rm = TRUE),
      p75 = as.numeric(quantile(x, 0.75, na.rm = TRUE)),
      max = max(x, na.rm = TRUE),
      N = sum(!is.na(x))
    )
  }))
}

sh <- read_dta(file.path(root, "data", "panel_H1_H2alpha_20230112_20230712_v2.dta")) %>%
  mutate(
    date = as.Date(date, origin = "1960-01-01"),
    h2alpha_top5_10000 = h2alpha_top5 * 10000,
    h2alpha_top10_10000 = h2alpha_top10 * 10000
  ) %>%
  arrange(date)

st_h1 <- read_dta(file.path(root, "data", "h1_placebo_modelready_20220615_20221215_v6.dta")) %>%
  mutate(
    date = as.Date(date, origin = "1960-01-01"),
    hhi_entity_clean_10000 = hhi_entity_clean * 10000,
    post = as.integer(date >= st_event),
    trend = row_number(),
    post_trend = post * trend
  ) %>%
  arrange(date)

st_h2 <- read_dta(file.path(root, "data", "panel_H1_H2alpha_20220615_20221215_v2_merged_ok.dta")) %>%
  mutate(
    date = as.Date(date, origin = "1960-01-01"),
    h2alpha_top5_10000 = h2alpha_top5 * 10000,
    h2alpha_top10_10000 = h2alpha_top10 * 10000
  ) %>%
  arrange(date)

sh_h1_raw_obs <- sum(sh$n_entities, na.rm = TRUE)
sh_h2_top5_raw_obs <- sum(sh$k_top5pct, na.rm = TRUE)
sh_h2_top10_raw_obs <- sum(sh$k_top10pct, na.rm = TRUE)
st_h1_raw_obs <- sum(st_h1$n_entities, na.rm = TRUE)
st_h2_top5_raw_obs <- sum(st_h2$k_top5pct, na.rm = TRUE)
st_h2_top10_raw_obs <- sum(st_h2$k_top10pct, na.rm = TRUE)

table1_vars <- c(
  "hhi_entity_10000",
  "h2alpha_top5_10000",
  "h2alpha_top10_10000",
  "post",
  "trend",
  "post_trend",
  "eth_return",
  "realized_vol",
  "usd_index",
  "weekend"
)

table1 <- desc_stats(sh, table1_vars)
table1_notes <- tibble(
  note = c(
    "Table 1 reports descriptive statistics for the Shanghai main sample only.",
    "Variables are restricted to the main dependent variables, event variables, and controls used in the preferred baseline.",
    "Correlation matrices remain in the appendix."
  )
)

write_csv(table1, file.path(outdir, "Table_1_main_descriptive_stats.csv"))
write_xlsx(
  list(table = table1, notes = table1_notes),
  path = file.path(outdir, "Table_1_main_descriptive_stats.xlsx")
)

table2_specs <- list(
  list(
    panel_label = "Panel A. H1 scaled HHI",
    data = sh,
    yvar = "hhi_entity_10000",
    ctrl_vars = market_ctrl,
    controls_label = "Market controls only",
    daily_obs_display = format(nrow(sh), big.mark = ",", scientific = FALSE, trim = TRUE),
    obs_display = format(sh_h1_raw_obs, big.mark = ",", scientific = FALSE, trim = TRUE)
  ),
  list(
    panel_label = "Panel B. H2 Pareto alpha Top 5%",
    data = sh,
    yvar = "h2alpha_top5_10000",
    ctrl_vars = market_ctrl,
    controls_label = "Market controls only",
    daily_obs_display = format(nrow(sh), big.mark = ",", scientific = FALSE, trim = TRUE),
    obs_display = format(sh_h2_top5_raw_obs, big.mark = ",", scientific = FALSE, trim = TRUE)
  ),
  list(
    panel_label = "Panel C. H2 Pareto alpha Top 10%",
    data = sh,
    yvar = "h2alpha_top10_10000",
    ctrl_vars = market_ctrl,
    controls_label = "Market controls only",
    daily_obs_display = format(nrow(sh), big.mark = ",", scientific = FALSE, trim = TRUE),
    obs_display = format(sh_h2_top10_raw_obs, big.mark = ",", scientific = FALSE, trim = TRUE)
  )
)

table2 <- panel_table(
  table2_specs,
  "Table 2 reports the preferred-baseline Shanghai regressions. Shanghai is the main event window."
)
write_csv(table2$table, file.path(outdir, "Table_2_shanghai_baseline_results.csv"))
write_xlsx(
  list(table = table2$table, notes = table2$notes),
  path = file.path(outdir, "Table_2_shanghai_baseline_results.xlsx")
)

table3_specs <- list(
  list(
    panel_label = "Panel A. H1 scaled HHI",
    data = st_h1,
    yvar = "hhi_entity_clean_10000",
    ctrl_vars = market_ctrl,
    controls_label = "Market controls only",
    daily_obs_display = format(nrow(st_h1), big.mark = ",", scientific = FALSE, trim = TRUE),
    obs_display = format(st_h1_raw_obs, big.mark = ",", scientific = FALSE, trim = TRUE)
  ),
  list(
    panel_label = "Panel B. H2 Pareto alpha Top 5%",
    data = st_h2,
    yvar = "h2alpha_top5_10000",
    ctrl_vars = market_ctrl,
    controls_label = "Market controls only",
    daily_obs_display = format(nrow(st_h2), big.mark = ",", scientific = FALSE, trim = TRUE),
    obs_display = format(st_h2_top5_raw_obs, big.mark = ",", scientific = FALSE, trim = TRUE)
  ),
  list(
    panel_label = "Panel C. H2 Pareto alpha Top 10%",
    data = st_h2,
    yvar = "h2alpha_top10_10000",
    ctrl_vars = market_ctrl,
    controls_label = "Market controls only",
    daily_obs_display = format(nrow(st_h2), big.mark = ",", scientific = FALSE, trim = TRUE),
    obs_display = format(st_h2_top10_raw_obs, big.mark = ",", scientific = FALSE, trim = TRUE)
  )
)

table3 <- panel_table(
  table3_specs,
  "Table 3 reports the preferred-baseline Merge regressions. The Merge is treated as secondary event evidence."
)
write_csv(table3$table, file.path(outdir, "Table_3_merge_secondary_event_evidence.csv"))
write_xlsx(
  list(table = table3$table, notes = table3$notes),
  path = file.path(outdir, "Table_3_merge_secondary_event_evidence.xlsx")
)

tableA4 <- bind_rows(
  control_sensitivity_rows(sh, "hhi_entity_10000", "Shanghai Upgrade", "H1 scaled HHI"),
  control_sensitivity_rows(sh, "h2alpha_top5_10000", "Shanghai Upgrade", "H2 Pareto alpha Top 5%"),
  control_sensitivity_rows(sh, "h2alpha_top10_10000", "Shanghai Upgrade", "H2 Pareto alpha Top 10%"),
  control_sensitivity_rows(st_h1, "hhi_entity_clean_10000", "The Merge / PoS transition", "H1 scaled HHI"),
  control_sensitivity_rows(st_h2, "h2alpha_top5_10000", "The Merge / PoS transition", "H2 Pareto alpha Top 5%"),
  control_sensitivity_rows(st_h2, "h2alpha_top10_10000", "The Merge / PoS transition", "H2 Pareto alpha Top 10%")
)

tableA4_notes <- tibble(
  note = c(
    "Table A4 reports control-sensitivity checks for the coefficient on Post x trend only.",
    paste0(
      "Market controls only includes: ",
      paste(market_ctrl, collapse = ", "),
      ". Full controls additionally include active_addr_cnt and us_macro_day."
    ),
    "The table focuses on coefficient stability rather than on a separate observations row; the underlying outcome series follow the same construction-count convention used in the main regression tables.",
    "If direction changes across specifications, the manuscript should weaken the relevant conclusion and discuss the instability explicitly."
  )
)

write_csv(tableA4, file.path(outdir, "Table_A4_control_sensitivity.csv"))
write_xlsx(
  list(table = tableA4, notes = tableA4_notes),
  path = file.path(outdir, "Table_A4_control_sensitivity.xlsx")
)

placebo <- read_csv(file.path("outputs", "h12", "h2_placebo_posttrend_distribution.csv"), show_col_types = FALSE) %>%
  group_by(series) %>%
  summarise(
    B = n(),
    true_coef = first(true_coef),
    placebo_p_two_sided = (1 + sum(abs(fake_coef) >= abs(first(true_coef)))) / (1 + n()),
    .groups = "drop"
  )

placebo_notes <- tibble(
  note = c(
    "The placebo p-value is computed using a two-sided definition based on the empirical placebo distribution.",
    "Formula: p = (1 + sum(abs(beta_placebo) >= abs(beta_true))) / (1 + B).",
    "These values are intended for manuscript text and appendix note use; no new figure is required.",
    "The placebo exercise is based on repeated re-estimation of the same daily outcome series and therefore complements, rather than replaces, the construction-count reporting convention used in the main regression tables."
  )
)

write_csv(placebo, file.path(outdir, "placebo_pvalues_h2.csv"))
write_xlsx(
  list(table = placebo, notes = placebo_notes),
  path = file.path(outdir, "placebo_pvalues_h2.xlsx")
)

coef_plot_specs <- tibble(
  event_window = c(
    "Shanghai Upgrade", "Shanghai Upgrade", "Shanghai Upgrade",
    "The Merge / PoS transition", "The Merge / PoS transition", "The Merge / PoS transition"
  ),
  outcome = c(
    "H1 scaled HHI", "H2 Pareto alpha Top 5%", "H2 Pareto alpha Top 10%",
    "H1 scaled HHI", "H2 Pareto alpha Top 5%", "H2 Pareto alpha Top 10%"
  ),
  dataset_key = c("sh", "sh", "sh", "st_h1", "st_h2", "st_h2"),
  yvar = c(
    "hhi_entity_10000", "h2alpha_top5_10000", "h2alpha_top10_10000",
    "hhi_entity_clean_10000", "h2alpha_top5_10000", "h2alpha_top10_10000"
  )
)

data_lookup <- list(
  sh = sh,
  st_h1 = st_h1,
  st_h2 = st_h2
)

coef_plot_specs <- bind_rows(lapply(seq_len(nrow(coef_plot_specs)), function(i) {
  spec <- coef_plot_specs[i, ]
  fit_obj <- fit_spec(data_lookup[[spec$dataset_key]], spec$yvar, market_ctrl)
  td <- fit_obj$terms %>% filter(term == "post_trend")
  tibble(
    event_window = spec$event_window,
    outcome = spec$outcome,
    estimate = td$estimate,
    std_error = td$std_error,
    conf_low = td$estimate - 1.96 * td$std_error,
    conf_high = td$estimate + 1.96 * td$std_error
  )
})) %>%
  mutate(
    outcome = factor(
      outcome,
      levels = c("H1 scaled HHI", "H2 Pareto alpha Top 5%", "H2 Pareto alpha Top 10%")
    )
  )

p_core <- ggplot(coef_plot_specs, aes(x = estimate, y = outcome)) +
  geom_vline(xintercept = 0, linetype = "22", color = "grey50", linewidth = 0.4) +
  geom_errorbarh(aes(xmin = conf_low, xmax = conf_high), height = 0.15, linewidth = 0.5, color = "black") +
  geom_point(shape = 21, size = 2.6, stroke = 0.5, fill = "white", color = "black") +
  facet_wrap(~ event_window, scales = "free_x") +
  labs(
    title = "Figure 4. Combined core coefficients",
    subtitle = "Preferred baseline with market controls only",
    x = "Coefficient on Post x trend",
    y = NULL,
    caption = "Points denote estimates and bars denote 95% confidence intervals. Newey-West HAC lag 7."
  ) +
  theme_paper()

ggsave(
  filename = file.path(figdir, "Figure_04_combined_core_coefficients_maintext.pdf"),
  plot = p_core,
  device = cairo_pdf,
  width = 8.6,
  height = 4.8,
  bg = "white"
)
ggsave(
  filename = file.path(figdir, "Figure_04_combined_core_coefficients_maintext.png"),
  plot = p_core,
  width = 8.6,
  height = 4.8,
  dpi = 320,
  bg = "white"
)

message("Manuscript support tables written to: ", outdir)
