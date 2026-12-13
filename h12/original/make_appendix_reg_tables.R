# Audit copy with relative paths. For replication run Rscript --vanilla h12/run.R
suppressPackageStartupMessages({
  library(dplyr)
  library(readr)
  library(haven)
  library(sandwich)
  library(lmtest)
  library(tidyr)
  library(writexl)
})

root <- "h12"
data_add <- file.path(root, "data")
outdir <- file.path("outputs", "h12", "original")
dir.create(outdir, showWarnings = FALSE, recursive = TRUE)

ctrl <- c("active_addr_cnt", "eth_return", "realized_vol", "usd_index", "us_macro_day", "weekend")
market_ctrl <- c("eth_return", "realized_vol", "usd_index", "weekend")
sh_event <- as.Date("2023-04-12")
st_event <- as.Date("2022-09-15")

stars <- function(p) {
  ifelse(p < 0.01, "***", ifelse(p < 0.05, "**", ifelse(p < 0.10, "*", "")))
}

fmt_num <- function(x, digits = 4) {
  formatC(x, format = "f", digits = digits)
}

fmt_cell <- function(est, se, p, digits = 4) {
  paste0(fmt_num(est, digits), stars(p), " (", fmt_num(se, digits), ")")
}

nw_extract <- function(fit, term_name, lag = 7) {
  vc <- NeweyWest(fit, lag = lag, prewhite = FALSE, adjust = TRUE)
  ct <- coeftest(fit, vcov. = vc)
  tibble(
    term = rownames(ct),
    estimate = unname(ct[, 1]),
    std_error = unname(ct[, 2]),
    statistic = unname(ct[, 3]),
    p_value = unname(ct[, 4])
  ) %>%
    filter(term == term_name)
}

robust_pretrend_test <- function(df, yvar, event_date, event_label, outcome_label, lag = 7) {
  es <- df %>%
    mutate(
      date = as.Date(date),
      rel_day = as.integer(date - event_date),
      week_bin = floor(rel_day / 7)
    ) %>%
    filter(week_bin >= -12, week_bin <= 12) %>%
    arrange(date) %>%
    mutate(
      week_fac = factor(paste0("w", week_bin), levels = paste0("w", -12:12)),
      week_fac = relevel(week_fac, ref = "w-1"),
      trend_es = seq_len(n())
    )

  fit <- lm(
    as.formula(
      paste0(
        yvar,
        " ~ week_fac + trend_es + ",
        paste(ctrl, collapse = " + ")
      )
    ),
    data = es
  )

  vc <- NeweyWest(fit, lag = lag, prewhite = FALSE, adjust = TRUE)
  coef_names <- names(coef(fit))
  pre_terms <- paste0("week_facw", -12:-2)
  keep_terms <- pre_terms[pre_terms %in% coef_names]
  q <- length(keep_terms)

  rmat <- matrix(0, nrow = q, ncol = length(coef_names), dimnames = list(keep_terms, coef_names))
  for (i in seq_along(keep_terms)) {
    rmat[i, keep_terms[i]] <- 1
  }

  beta <- coef(fit)
  rb <- rmat %*% beta
  rvrt <- rmat %*% vc %*% t(rmat)
  quad <- as.numeric(t(rb) %*% qr.solve(rvrt, rb))
  f_stat <- quad / q
  df2 <- df.residual(fit)
  p_val <- 1 - pf(f_stat, q, df2)

  tibble(
    event_window = event_label,
    outcome = outcome_label,
    restrictions = q,
    f_statistic = f_stat,
    df1 = q,
    df2 = df2,
    p_value = p_val,
    decision_5pct = ifelse(p_val < 0.05, "Reject", "Do not reject")
  )
}

hac_row <- function(df, yvar, event_label, outcome_label, obs_value, lags = c(7, 14, 30), controls = market_ctrl) {
  fit <- lm(
    as.formula(
      paste0(
        yvar,
        " ~ trend + post + post_trend + ",
        paste(controls, collapse = " + ")
      )
    ),
    data = df
  )

  out <- tibble(
    event_window = event_label,
    outcome = outcome_label,
    specification = "Market controls; focus on post x trend"
  )

  for (lag_val in lags) {
    td <- nw_extract(fit, "post_trend", lag = lag_val)
    out[[paste0("lag", lag_val)]] <- fmt_cell(td$estimate, td$std_error, td$p_value)
    out[[paste0("lag", lag_val, "_coef")]] <- td$estimate
    out[[paste0("lag", lag_val, "_se")]] <- td$std_error
    out[[paste0("lag", lag_val, "_p")]] <- td$p_value
  }
  out$N <- format(obs_value, big.mark = ",", scientific = FALSE, trim = TRUE)
  out
}

alt_row <- function(df, yvar, event_label, indicator_label, obs_value, lag = 7) {
  fit <- lm(
    as.formula(
      paste0(
        yvar,
        " ~ trend + post + post_trend + ",
        paste(ctrl, collapse = " + ")
      )
    ),
    data = df
  )
  td_post <- nw_extract(fit, "post", lag = lag)
  td_trend <- nw_extract(fit, "post_trend", lag = lag)
  tibble(
    event_window = event_label,
    indicator = indicator_label,
    post = fmt_cell(td_post$estimate, td_post$std_error, td_post$p_value),
    post_trend = fmt_cell(td_trend$estimate, td_trend$std_error, td_trend$p_value),
    post_coef = td_post$estimate,
    post_se = td_post$std_error,
    post_p = td_post$p_value,
    post_trend_coef = td_trend$estimate,
    post_trend_se = td_trend$std_error,
    post_trend_p = td_trend$p_value,
    N = format(obs_value, big.mark = ",", scientific = FALSE, trim = TRUE)
  )
}

read_alt_window <- function(window_name) {
  files <- c("0_1", "0_5", "1", "5")
  bind_rows(lapply(files, function(lbl) {
    read_csv(file.path(data_add, paste0("alt_tail_", window_name, "_", lbl, "pct.csv")), show_col_types = FALSE)
  })) %>%
    mutate(
      date = as.Date(date),
      tail_pct = as.character(tail_pct)
    ) %>%
    mutate(
      tail_key = case_when(
        tail_pct %in% c("0.1", "0.10") ~ "top01",
        tail_pct %in% c("0.5", "0.50") ~ "top05",
        tail_pct %in% c("1", "1.0") ~ "top1",
        tail_pct %in% c("5", "5.0") ~ "top5",
        TRUE ~ NA_character_
      )
    ) %>%
    select(date, tail_key, top_share, tail_hhi) %>%
    pivot_wider(
      names_from = tail_key,
      values_from = c(top_share, tail_hhi),
      names_glue = "{.value}_{tail_key}"
    ) %>%
    arrange(date)
}

h2_sh <- read_dta(file.path(root, "data", "panel_H1_H2alpha_20230112_20230712_v2.dta")) %>%
  mutate(
    date = as.Date(date, origin = "1960-01-01"),
    h2alpha_top5_10000 = h2alpha_top5 * 10000,
    h2alpha_top10_10000 = h2alpha_top10 * 10000
  ) %>%
  arrange(date)

h1_st <- read_dta(file.path(root, "data", "h1_placebo_modelready_20220615_20221215_v6.dta")) %>%
  mutate(
    date = as.Date(date, origin = "1960-01-01")
  ) %>%
  arrange(date) %>%
  mutate(
    hhi_entity_clean_10000 = hhi_entity_clean * 10000,
    event_date = st_event,
    post = as.integer(date >= event_date),
    trend = row_number(),
    post_trend = post * trend
  )

h2_st <- read_dta(file.path(root, "data", "panel_H1_H2alpha_20220615_20221215_v2_merged_ok.dta")) %>%
  mutate(
    date = as.Date(date, origin = "1960-01-01"),
    h2alpha_top5_10000 = h2alpha_top5 * 10000,
    h2alpha_top10_10000 = h2alpha_top10 * 10000
  ) %>%
  arrange(date)

sh_h1_raw_obs <- sum(h2_sh$n_entities, na.rm = TRUE)
sh_h2_top5_raw_obs <- sum(h2_sh$k_top5pct, na.rm = TRUE)
sh_h2_top10_raw_obs <- sum(h2_sh$k_top10pct, na.rm = TRUE)
sh_h2_top1_raw_obs <- sum(h2_sh$k_top1pct, na.rm = TRUE)
sh_h2_top05_raw_obs <- sum(h2_sh$k_top05pct, na.rm = TRUE)
sh_h2_top01_raw_obs <- sum(h2_sh$k_top01pct, na.rm = TRUE)

st_h1_raw_obs <- sum(h1_st$n_entities, na.rm = TRUE)
st_h2_top5_raw_obs <- sum(h2_st$k_top5pct, na.rm = TRUE)
st_h2_top10_raw_obs <- sum(h2_st$k_top10pct, na.rm = TRUE)
st_h2_top1_raw_obs <- sum(h2_st$k_top1pct, na.rm = TRUE)
st_h2_top05_raw_obs <- sum(h2_st$k_top05pct, na.rm = TRUE)
st_h2_top01_raw_obs <- sum(h2_st$k_top01pct, na.rm = TRUE)

alt_sh <- read_alt_window("shanghai")
alt_st <- read_alt_window("staking")

write_csv(alt_sh, file.path(outdir, "alt_tail_shanghai_combined.csv"))
write_csv(alt_st, file.path(outdir, "alt_tail_staking_combined.csv"))

sh_alt_panel <- h2_sh %>%
  left_join(alt_sh, by = "date") %>%
  mutate(
    top_share_top1_10000 = top_share_top1 * 10000,
    top_share_top05_10000 = top_share_top05 * 10000,
    top_share_top01_10000 = top_share_top01 * 10000,
    tail_hhi_top1_10000 = tail_hhi_top1 * 10000,
    tail_hhi_top5_10000 = tail_hhi_top5 * 10000
  )

st_alt_panel <- h2_st %>%
  left_join(alt_st, by = "date") %>%
  mutate(
    top_share_top1_10000 = top_share_top1 * 10000,
    top_share_top05_10000 = top_share_top05 * 10000,
    top_share_top01_10000 = top_share_top01 * 10000,
    tail_hhi_top1_10000 = tail_hhi_top1 * 10000,
    tail_hhi_top5_10000 = tail_hhi_top5 * 10000
  )

write_csv(sh_alt_panel %>% select(date, starts_with("top_share_"), starts_with("tail_hhi_")), file.path(outdir, "alt_tail_shanghai_panel_ready.csv"))
write_csv(st_alt_panel %>% select(date, starts_with("top_share_"), starts_with("tail_hhi_")), file.path(outdir, "alt_tail_staking_panel_ready.csv"))

a1_table <- bind_rows(
  robust_pretrend_test(h2_sh, "hhi_entity_10000", sh_event, "Shanghai Upgrade", "H1 scaled HHI"),
  robust_pretrend_test(h2_sh, "h2alpha_top5_10000", sh_event, "Shanghai Upgrade", "H2 Pareto alpha Top 5%"),
  robust_pretrend_test(h2_sh, "h2alpha_top10_10000", sh_event, "Shanghai Upgrade", "H2 Pareto alpha Top 10%"),
  robust_pretrend_test(h1_st, "hhi_entity_clean_10000", st_event, "The Merge / PoS transition", "H1 scaled HHI"),
  robust_pretrend_test(h2_st, "h2alpha_top5_10000", st_event, "The Merge / PoS transition", "H2 Pareto alpha Top 5%"),
  robust_pretrend_test(h2_st, "h2alpha_top10_10000", st_event, "The Merge / PoS transition", "H2 Pareto alpha Top 10%")
) %>%
  mutate(
    f_statistic = as.numeric(f_statistic),
    p_value = as.numeric(p_value)
  )

a1_notes <- tibble(
  note = c(
    "Table A1 reports HAC-robust joint tests of the null that all pre-event lead coefficients equal zero.",
    "Event-study specifications follow the plotted figures: weekly bins within [-12, +12] weeks, week -1 omitted, controls for active addresses, ETH returns, realized volatility, USD index, US macro day, and weekend indicators.",
    "Reported F statistics use a Newey-West lag of 7 with an approximate robust Wald-to-F conversion."
  )
)

write_csv(a1_table, file.path(outdir, "Table_A1_pretrend_joint_tests.csv"))
write_xlsx(
  list(
    table = a1_table,
    notes = a1_notes
  ),
  path = file.path(outdir, "Table_A1_pretrend_joint_tests.xlsx")
)

a2_table <- bind_rows(
  hac_row(h2_sh, "hhi_entity_10000", "Shanghai Upgrade", "H1 scaled HHI", sh_h1_raw_obs),
  hac_row(h2_sh, "hhi_entity", "Shanghai Upgrade", "H1 raw HHI", sh_h1_raw_obs),
  hac_row(h1_st, "hhi_entity_clean_10000", "The Merge / PoS transition", "H1 scaled HHI", st_h1_raw_obs),
  hac_row(h1_st, "hhi_entity_clean", "The Merge / PoS transition", "H1 raw HHI", st_h1_raw_obs),
  hac_row(h2_sh, "h2alpha_top5_10000", "Shanghai Upgrade", "H2 Pareto alpha Top 5%", sh_h2_top5_raw_obs),
  hac_row(h2_sh, "h2alpha_top10_10000", "Shanghai Upgrade", "H2 Pareto alpha Top 10%", sh_h2_top10_raw_obs),
  hac_row(h2_st, "h2alpha_top5_10000", "The Merge / PoS transition", "H2 Pareto alpha Top 5%", st_h2_top5_raw_obs),
  hac_row(h2_st, "h2alpha_top10_10000", "The Merge / PoS transition", "H2 Pareto alpha Top 10%", st_h2_top10_raw_obs)
) %>%
  select(event_window, outcome, specification, lag7, lag14, lag30, N, everything())

a2_notes <- tibble(
  note = c(
    "Table A2 reports the coefficient on post x trend from the preferred controlled specifications only.",
    "The preferred controlled specification uses market controls only: ETH return, realized volatility, USD index, and weekend.",
    "Newey-West lags 7, 14, and 30 are reported to assess HAC lag robustness.",
    "The table separates fitted daily observations from underlying construction counts in the manuscript version.",
    "H1 controls exclude tx_count by design."
  )
)

write_csv(a2_table, file.path(outdir, "Table_A2_hac_lag_robustness.csv"))
write_xlsx(
  list(
    table = a2_table,
    notes = a2_notes
  ),
  path = file.path(outdir, "Table_A2_hac_lag_robustness.xlsx")
)

a3_table <- bind_rows(
  alt_row(sh_alt_panel, "top_share_top1_10000", "Shanghai Upgrade", "Top 1% ETH share (x10000)", sh_h2_top1_raw_obs),
  alt_row(sh_alt_panel, "top_share_top05_10000", "Shanghai Upgrade", "Top 0.5% ETH share (x10000)", sh_h2_top05_raw_obs),
  alt_row(sh_alt_panel, "top_share_top01_10000", "Shanghai Upgrade", "Top 0.1% ETH share (x10000)", sh_h2_top01_raw_obs),
  alt_row(sh_alt_panel, "tail_hhi_top1_10000", "Shanghai Upgrade", "Tail HHI among top 1% (x10000)", sh_h2_top1_raw_obs),
  alt_row(sh_alt_panel, "tail_hhi_top5_10000", "Shanghai Upgrade", "Tail HHI among top 5% (x10000)", sh_h2_top5_raw_obs),
  alt_row(st_alt_panel, "top_share_top1_10000", "The Merge / PoS transition", "Top 1% ETH share (x10000)", st_h2_top1_raw_obs),
  alt_row(st_alt_panel, "top_share_top05_10000", "The Merge / PoS transition", "Top 0.5% ETH share (x10000)", st_h2_top05_raw_obs),
  alt_row(st_alt_panel, "top_share_top01_10000", "The Merge / PoS transition", "Top 0.1% ETH share (x10000)", st_h2_top01_raw_obs),
  alt_row(st_alt_panel, "tail_hhi_top1_10000", "The Merge / PoS transition", "Tail HHI among top 1% (x10000)", st_h2_top1_raw_obs),
  alt_row(st_alt_panel, "tail_hhi_top5_10000", "The Merge / PoS transition", "Tail HHI among top 5% (x10000)", st_h2_top5_raw_obs)
)

a3_notes <- tibble(
  note = c(
    "Table A3 reports alternative tail concentration indicators estimated with the controlled interrupted-time-trend specification.",
    "Alternative indicators are derived from BigQuery daily entity balance intervals using approximate daily quantile thresholds.",
    "All dependent variables are multiplied by 10000 for readability and consistency with the paper's reporting scale.",
    "The N column reports the underlying tail-construction counts associated with each alternative indicator rather than the number of fitted daily rows."
  )
)

write_csv(a3_table, file.path(outdir, "Table_A3_alternative_tail_indicators.csv"))
write_xlsx(
  list(
    table = a3_table,
    notes = a3_notes
  ),
  path = file.path(outdir, "Table_A3_alternative_tail_indicators.xlsx")
)

message("Appendix tables A1-A3 written to: ", outdir)
