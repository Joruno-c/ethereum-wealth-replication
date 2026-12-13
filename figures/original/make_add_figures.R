suppressPackageStartupMessages({
  library(ggplot2)
  library(dplyr)
  library(readr)
  library(haven)
  library(cowplot)
  library(sandwich)
  library(lmtest)
  library(broom)
  library(tidyr)
})

root <- Sys.getenv("ORIGINAL_FYP_ROOT", unset = NA_character_)
if (is.na(root)) stop("Archival source only. Use python reproduce.py for the reviewer run.")
data_add <- file.path(root, "data", "add")
paper_add <- file.path(root, "Paper", "add")
dir.create(data_add, showWarnings = FALSE, recursive = TRUE)
dir.create(paper_add, showWarnings = FALSE, recursive = TRUE)

col_pre <- "#1F4E79"
col_post <- "#B35A2A"
col_event <- "#8C2D1C"
col_data <- "#8A8F93"
col_ci <- "#D7E3F4"
col_alt <- "#4F7F52"
col_grey <- "#6B6B6B"
col_light_pre <- "#DCEAF7"
col_light_post <- "#F3E1D3"

theme_paper <- function() {
  theme_minimal(base_family = "Times New Roman", base_size = 11) +
    theme(
      panel.grid.minor = element_blank(),
      panel.grid.major.x = element_blank(),
      panel.grid.major.y = element_line(color = "grey85", linewidth = 0.3),
      axis.title = element_text(color = "black"),
      axis.text = element_text(color = "black"),
      plot.title = element_text(face = "plain", hjust = 0, size = 11),
      plot.subtitle = element_text(face = "plain", hjust = 0, size = 11),
      plot.caption = element_text(face = "plain", hjust = 0, size = 11),
      legend.title = element_blank(),
      legend.position = "bottom",
      legend.box = "horizontal",
      strip.text = element_text(face = "plain", size = 11),
      strip.background = element_blank()
    )
}

save_plot_dual <- function(plot_obj, name, width, height) {
  pdf_path <- file.path(paper_add, paste0(name, ".pdf"))
  png_path <- file.path(paper_add, paste0(name, ".png"))
  ggsave(pdf_path, plot = plot_obj, device = cairo_pdf, width = width, height = height, bg = "white")
  ggsave(png_path, plot = plot_obj, width = width, height = height, dpi = 320, bg = "white")
}

parse_ddmonyyyy <- function(x) {
  month_map <- c(
    jan = "01", feb = "02", mar = "03", apr = "04",
    may = "05", jun = "06", jul = "07", aug = "08",
    sep = "09", oct = "10", nov = "11", dec = "12"
  )
  x_chr <- trimws(as.character(x))
  day <- substr(x_chr, 1, 2)
  mon <- unname(month_map[tolower(substr(x_chr, 3, 5))])
  year <- substr(x_chr, 6, 9)
  out <- ifelse(nchar(x_chr) == 9 & !is.na(mon), paste(year, mon, day, sep = "-"), NA_character_)
  as.Date(out)
}

format_date_en <- function(x) {
  x_date <- as.Date(x)
  month_txt <- month.name[as.integer(format(x_date, "%m"))]
  day_txt <- format(x_date, "%d")
  year_txt <- format(x_date, "%Y")
  paste0(month_txt, " ", day_txt, ", ", year_txt)
}

label_month_day_en <- function(x) {
  x_date <- as.Date(x, origin = "1970-01-01")
  paste0(month.abb[as.integer(format(x_date, "%m"))], " ", format(x_date, "%d"))
}

wrap_text_vec <- function(x, width = 42) {
  vapply(
    as.character(x),
    function(s) paste(strwrap(s, width = width), collapse = "\n"),
    character(1)
  )
}

wrap_figure <- function(plot_obj, title_text, note_text = NULL, top_pad = 0.075, bottom_pad = 0.06) {
  plot_obj
}

nw_tidy <- function(model, lag = 7) {
  vc <- NeweyWest(model, lag = lag, prewhite = FALSE, adjust = TRUE)
  ct <- coeftest(model, vcov. = vc)
  crit <- qt(0.975, df = stats::df.residual(model))
  tibble(
    term = rownames(ct),
    estimate = unname(ct[, 1]),
    std.error = unname(ct[, 2]),
    statistic = unname(ct[, 3]),
    p.value = unname(ct[, 4]),
    conf.low = estimate - crit * std.error,
    conf.high = estimate + crit * std.error
  )
}

event_study_df <- function(df, yvar, event_date) {
  out <- df %>%
    mutate(
      date = as.Date(date),
      rel_day = as.integer(date - .env$event_date),
      week_bin = floor(rel_day / 7)
    ) %>%
    filter(week_bin >= -12, week_bin <= 12) %>%
    arrange(date) %>%
    mutate(
      week_fac = factor(paste0("w", week_bin), levels = paste0("w", -12:12)),
      week_fac = relevel(week_fac, ref = "w-1"),
      trend_es = seq_len(n())
    )

  formula <- as.formula(
    paste0(
      yvar,
      " ~ week_fac + trend_es + active_addr_cnt + eth_return + realized_vol + usd_index + us_macro_day + weekend"
    )
  )
  fit <- lm(formula, data = out)
  td <- nw_tidy(fit) %>%
    filter(grepl("^week_facw", term)) %>%
    mutate(
      event_week = as.numeric(sub("^week_facw", "", term))
    ) %>%
    arrange(event_week)
  td
}

segmented_fit_plot <- function(df, yvar, ylab, event_date, title_text) {
  dat <- df %>%
    mutate(date = as.Date(date)) %>%
    arrange(date)
  ggplot(dat, aes(x = date, y = .data[[yvar]])) +
    geom_line(color = col_data, linewidth = 0.3) +
    geom_smooth(
      data = dat %>% filter(date < .env$event_date),
      method = "lm",
      se = FALSE,
      color = col_pre,
      linewidth = 0.7
    ) +
    geom_smooth(
      data = dat %>% filter(date >= .env$event_date),
      method = "lm",
      se = FALSE,
      color = col_post,
      linetype = "22",
      linewidth = 0.7
    ) +
    geom_vline(xintercept = event_date, linetype = "22", color = col_event, linewidth = 0.5) +
    scale_x_date(date_breaks = "1 month", labels = label_month_day_en) +
    labs(title = title_text, x = "Date", y = ylab) +
    theme_paper()
}

coef_extract <- function(df, yvar, event_date, label, controls = TRUE) {
  dat <- df %>%
    mutate(
      date = as.Date(date),
      trend = as.integer(date - .env$event_date),
      post = as.integer(date >= .env$event_date),
      post_trend = ifelse(post == 1, trend, 0)
    ) %>%
    arrange(date)

  rhs <- if (controls) {
    "trend + post + post_trend + active_addr_cnt + eth_return + realized_vol + usd_index + us_macro_day + weekend"
  } else {
    "trend + post + post_trend"
  }
  fit <- lm(as.formula(paste(yvar, "~", rhs)), data = dat)
  nw_tidy(fit) %>%
    filter(term %in% c("post", "post_trend")) %>%
    mutate(spec = label)
}

placebo_distribution <- function(df, yvar, event_date, n_draws = 500L, trim_days = 30L) {
  dat <- df %>%
    mutate(date = as.Date(date)) %>%
    arrange(date)

  true_fit <- lm(
    as.formula(
      paste0(
        yvar,
        " ~ trend + post + post_trend + active_addr_cnt + eth_return + realized_vol + usd_index + us_macro_day + weekend"
      )
    ),
    data = dat %>%
      mutate(
        trend = as.integer(date - .env$event_date),
        post = as.integer(date >= .env$event_date),
        post_trend = ifelse(post == 1, trend, 0)
      )
  )
  true_coef <- nw_tidy(true_fit) %>% filter(term == "post_trend") %>% pull(estimate)

  eligible <- dat$date[(trim_days + 1):(nrow(dat) - trim_days)]
  set.seed(20260418)
  fake_dates <- sample(eligible, size = n_draws, replace = TRUE)

  fake_coefs <- lapply(fake_dates, function(fd) {
    d <- dat %>%
      mutate(
        trend = as.integer(date - fd),
        post = as.integer(date >= fd),
        post_trend = ifelse(post == 1, trend, 0)
      )
    fit <- lm(
      as.formula(
        paste0(
          yvar,
          " ~ trend + post + post_trend + active_addr_cnt + eth_return + realized_vol + usd_index + us_macro_day + weekend"
        )
      ),
      data = d
    )
    nw_tidy(fit) %>% filter(term == "post_trend") %>% pull(estimate)
  })

  tibble(fake_coef = unlist(fake_coefs), true_coef = true_coef)
}

ks_from_hist <- function(hist_df, cutoffs) {
  h <- hist_df %>%
    transmute(
      bin_id = as.integer(bin_id),
      log_balance_mid = as.numeric(log_balance_mid),
      bin_count = as.numeric(bin_count)
    ) %>%
    arrange(desc(bin_id))

  total_n <- sum(h$bin_count)
  width <- median(diff(sort(unique(h$log_balance_mid))))

  bind_rows(lapply(cutoffs, function(p) {
    k_target <- ceiling(total_n * p / 100)
    h_desc <- h %>% mutate(cum_desc = cumsum(bin_count))
    cutoff_idx <- which(h_desc$cum_desc >= k_target)[1]
    tail_desc <- h_desc[seq_len(cutoff_idx), ]
    tail_asc <- tail_desc %>% arrange(log_balance_mid)
    xmin_log <- min(tail_asc$log_balance_mid) - width / 2
    xmin <- exp(xmin_log)
    k <- sum(tail_asc$bin_count)
    alpha_hat <- k / sum(tail_asc$bin_count * (tail_asc$log_balance_mid - log(xmin)))
    emp_cdf <- cumsum(tail_asc$bin_count) / k
    fit_cdf <- 1 - (exp(tail_asc$log_balance_mid) / xmin)^(-alpha_hat)
    tibble(
      tail_pct = p,
      k = k,
      xmin = xmin,
      pareto_alpha = alpha_hat,
      ks_stat = max(abs(emp_cdf - fit_cdf), na.rm = TRUE)
    )
  }))
}

cutoff_files <- list.files(data_add, pattern = "^h2_daily_cutoff_[0-9]+pct\\.csv$", full.names = TRUE)
h2_cutoff <- bind_rows(lapply(cutoff_files, read_csv, show_col_types = FALSE)) %>%
  mutate(
    date = as.Date(date),
    tail_pct = as.numeric(tail_pct),
    pareto_alpha = as.numeric(pareto_alpha),
    hill_xi = as.numeric(hill_xi),
    top_share = as.numeric(top_share),
    total_eth = as.numeric(total_eth),
    n_entities_positive = as.numeric(n_entities_positive),
    xmin = as.numeric(xmin),
    k = as.numeric(k)
  ) %>%
  arrange(date, tail_pct)
write_csv(h2_cutoff, file.path(data_add, "h2_daily_cutoff_grid_20230112_20230712_combined.csv"))

h2_main <- read_dta(file.path(root, "data", "H2_Shanghai", "panel_H1_H2alpha_20230112_20230712_v2.dta")) %>%
  mutate(
    date = as.Date(date, origin = "1960-01-01"),
    h2alpha_top5_10000 = h2alpha_top5 * 10000,
    h2alpha_top10_10000 = h2alpha_top10 * 10000
  )

h1_st <- read_dta(file.path(root, "data", "H1_Staking", "h1_placebo_modelready_20220615_20221215_v6.dta")) %>%
  mutate(
    date = as.Date(date, origin = "1960-01-01"),
    hhi_entity_clean_10000 = hhi_entity_clean * 10000
  )

h2_st <- read_csv(file.path(root, "data", "H2_Staking", "panel_H1_H2alpha_20220615_20221215_v2_merged_ok.csv"), show_col_types = FALSE) %>%
  mutate(
    date = parse_ddmonyyyy(date),
    h2alpha_top5_10000 = h2alpha_top5 * 10000,
    h2alpha_top10_10000 = h2alpha_top10 * 10000
  )

sh_event <- as.Date("2023-04-12")
st_event <- as.Date("2022-09-15")

fig1_data <- tibble(
  panel = factor(
    c("A. Robustness / placebo window", "B. Main estimation window"),
    levels = c("A. Robustness / placebo window", "B. Main estimation window")
  ),
  start = as.Date(c("2022-06-15", "2023-01-12")),
  event = as.Date(c("2022-09-15", "2023-04-12")),
  end = as.Date(c("2022-12-15", "2023-07-12")),
  event_label = c("The Merge / PoS transition", "Shanghai Upgrade"),
  window_label = c(
    "Estimation window for H1 staking robustness and H2 staking robustness",
    "Estimation window for H1 Shanghai and H2 Shanghai"
  )
 ) %>%
  mutate(
    start_label = format_date_en(start),
    event_date_label = format_date_en(event),
    end_label = format_date_en(end),
    window_label_wrapped = wrap_text_vec(window_label, width = 38)
  )

p1 <- ggplot(fig1_data) +
  geom_segment(aes(x = start, xend = end, y = 0, yend = 0), linewidth = 1.2, color = "black") +
  geom_rect(aes(xmin = start, xmax = event, ymin = -0.12, ymax = 0.12), fill = col_light_pre, color = col_pre) +
  geom_rect(aes(xmin = event, xmax = end, ymin = -0.12, ymax = 0.12), fill = col_light_post, color = col_post) +
  geom_vline(aes(xintercept = event), linetype = "22", linewidth = 0.5, color = col_event) +
  geom_point(aes(x = event, y = 0), size = 3.5, shape = 16, color = col_event) +
  geom_text(aes(x = start, y = -0.18, label = start_label), hjust = 0, size = 3.4, family = "Times New Roman") +
  geom_text(aes(x = end, y = -0.18, label = end_label), hjust = 1, size = 3.4, family = "Times New Roman") +
  geom_text(aes(x = event, y = 0.18, label = event_label), size = 4.1, family = "Times New Roman") +
  geom_text(aes(x = event, y = 0.12, label = event_date_label), vjust = -1.4, size = 3.4, family = "Times New Roman") +
  geom_text(aes(x = start + (event - start) / 2, y = 0.02, label = window_label_wrapped), size = 3.2, family = "Times New Roman", lineheight = 0.95) +
  facet_grid(panel ~ ., switch = "y") +
  labs(
    title = "Figure 1. Ethereum institutional timeline and estimation windows",
    subtitle = "Main event: Shanghai Upgrade on April 12, 2023. Robustness event: The Merge / PoS transition on September 15, 2022.",
    x = NULL, y = NULL,
    caption = "Notes: The upper band shows the robustness window centered on September 15, 2022. The lower band shows the main Shanghai window centered on April 12, 2023."
  ) +
  theme_paper() +
  theme(
    axis.text = element_blank(),
    axis.ticks = element_blank(),
    panel.grid = element_blank(),
    strip.placement = "outside"
  )
save_plot_dual(p1, "Figure_01_institutional_timeline", 11, 6.8)

p2a <- segmented_fit_plot(h2_main, "hhi_entity_10000", "Scaled HHI (x10000)", sh_event, "Panel A. H1 scaled HHI")
p2b <- segmented_fit_plot(h2_main, "h2alpha_top5_10000", "Pareto alpha Top 5% (x10000)", sh_event, "Panel B. H2 Pareto alpha, Top 5%")
p2c <- segmented_fit_plot(h2_main, "h2alpha_top10_10000", "Pareto alpha Top 10% (x10000)", sh_event, "Panel C. H2 Pareto alpha, Top 10%")
p2 <- wrap_figure(
  plot_grid(p2a, p2b, p2c, ncol = 1, align = "v"),
  "Figure 2. Raw outcome dynamics around the Shanghai Upgrade",
  "Daily series with separate pre- and post-event linear fits. The dashed vertical line marks April 12, 2023."
)
save_plot_dual(p2, "Figure_02_shanghai_raw_dynamics", 8.2, 11.2)

es_h1 <- event_study_df(h2_main, "hhi_entity_10000", sh_event)
es_h2_5 <- event_study_df(h2_main, "h2alpha_top5_10000", sh_event)
es_h2_10 <- event_study_df(h2_main, "h2alpha_top10_10000", sh_event)

plot_es <- function(td, title_text) {
  td <- td %>% mutate(period = ifelse(event_week >= 0, "Post-event", "Pre-event"))
  ggplot(td, aes(x = event_week, y = estimate, color = period)) +
    geom_hline(yintercept = 0, color = "grey35", linewidth = 0.4) +
    geom_errorbar(aes(ymin = conf.low, ymax = conf.high), width = 0.18, linewidth = 0.35) +
    geom_point(size = 1.8) +
    scale_x_continuous(breaks = c(-12, -8, -4, -1, 0, 4, 8, 12)) +
    scale_color_manual(values = c("Pre-event" = col_pre, "Post-event" = col_post)) +
    labs(title = title_text, x = "Event week (omitted = -1)", y = "Coefficient") +
    theme_paper()
}

p3 <- wrap_figure(
  plot_grid(
    plot_es(es_h1, "Panel A. H1 scaled HHI"),
    plot_es(es_h2_5, "Panel B. H2 Pareto alpha, Top 5%"),
    plot_es(es_h2_10, "Panel C. H2 Pareto alpha, Top 10%"),
    ncol = 1, align = "v"
  ),
  "Figure 3. Event-study estimates around the Shanghai Upgrade",
  "Weekly bins are estimated within [-12, +12] event weeks. Controls include active addresses, ETH returns, realized volatility, USD index, US macro day, and weekend indicators. Newey-West lag 7.",
  bottom_pad = 0.075
)
save_plot_dual(p3, "Figure_03_shanghai_event_study", 8.2, 11.2)

p4a <- segmented_fit_plot(h1_st, "hhi_entity_clean_10000", "Scaled HHI (x10000)", st_event, "Panel A. H1 scaled HHI")
p4b <- segmented_fit_plot(h2_st, "h2alpha_top5_10000", "Pareto alpha Top 5% (x10000)", st_event, "Panel B. H2 Pareto alpha, Top 5%")
p4c <- segmented_fit_plot(h2_st, "h2alpha_top10_10000", "Pareto alpha Top 10% (x10000)", st_event, "Panel C. H2 Pareto alpha, Top 10%")
p4 <- wrap_figure(
  plot_grid(p4a, p4b, p4c, ncol = 1, align = "v"),
  "Figure 4. Raw outcome dynamics around The Merge / PoS transition",
  "Daily series with separate pre- and post-event linear fits. The dashed vertical line marks September 15, 2022."
)
save_plot_dual(p4, "Figure_04_staking_raw_dynamics", 8.2, 11.2)

es_st_h1 <- event_study_df(h1_st, "hhi_entity_clean_10000", st_event)
es_st_h2_5 <- event_study_df(h2_st, "h2alpha_top5_10000", st_event)
es_st_h2_10 <- event_study_df(h2_st, "h2alpha_top10_10000", st_event)

p5 <- wrap_figure(
  plot_grid(
    plot_es(es_st_h1, "Panel A. H1 scaled HHI"),
    plot_es(es_st_h2_5, "Panel B. H2 Pareto alpha, Top 5%"),
    plot_es(es_st_h2_10, "Panel C. H2 Pareto alpha, Top 10%"),
    ncol = 1, align = "v"
  ),
  "Figure 5. Event-study estimates around The Merge / PoS transition",
  "Weekly bins are estimated within [-12, +12] event weeks. Controls include active addresses, ETH returns, realized volatility, USD index, US macro day, and weekend indicators. Newey-West lag 7.",
  bottom_pad = 0.075
)
save_plot_dual(p5, "Figure_05_staking_event_study", 8.2, 11.2)

h1_coef <- bind_rows(
  coef_extract(h2_main, "hhi_entity_10000", sh_event, "Shanghai, no ctrls", FALSE),
  coef_extract(h2_main, "hhi_entity_10000", sh_event, "Shanghai, ctrls", TRUE),
  coef_extract(h1_st %>% rename(hhi_entity_10000 = hhi_entity_clean_10000), "hhi_entity_10000", st_event, "Staking, no ctrls", FALSE),
  coef_extract(h1_st %>% rename(hhi_entity_10000 = hhi_entity_clean_10000), "hhi_entity_10000", st_event, "Staking, ctrls", TRUE)
)
write_csv(h1_coef, file.path(data_add, "h1_core_coefficients_for_plot.csv"))

plot_coef_panel <- function(df, term_name, title_text) {
  df %>%
    filter(term == term_name) %>%
    mutate(spec = factor(spec, levels = rev(unique(spec)))) %>%
    ggplot(aes(x = estimate, y = spec)) +
    geom_vline(xintercept = 0, color = "grey35", linewidth = 0.4) +
    geom_errorbarh(aes(xmin = conf.low, xmax = conf.high), height = 0.12, color = col_pre) +
    geom_point(size = 2.1, shape = 21, fill = col_light_pre, color = col_pre, stroke = 0.65) +
    labs(title = title_text, x = "Coefficient", y = NULL) +
    theme_paper()
}

p6 <- wrap_figure(
  plot_grid(
    plot_coef_panel(h1_coef, "post", "Panel A. Level shift (post)"),
    plot_coef_panel(h1_coef, "post_trend", "Panel B. Trend shift (post x trend)"),
    ncol = 1, align = "v"
  ),
  "Figure 6. Core H1 coefficients across main and robustness specifications",
  "Newey-West lag 7. H1 controls exclude tx_count by design."
)
save_plot_dual(p6, "Figure_06_h1_core_coefficients", 8.0, 7.8)

h2_coef <- bind_rows(
  coef_extract(h2_main %>% rename(y = h2alpha_top5_10000), "y", sh_event, "Shanghai T5, no ctrls", FALSE),
  coef_extract(h2_main %>% rename(y = h2alpha_top5_10000), "y", sh_event, "Shanghai T5, ctrls", TRUE),
  coef_extract(h2_main %>% rename(y = h2alpha_top10_10000), "y", sh_event, "Shanghai T10, no ctrls", FALSE),
  coef_extract(h2_main %>% rename(y = h2alpha_top10_10000), "y", sh_event, "Shanghai T10, ctrls", TRUE),
  coef_extract(h2_st %>% rename(y = h2alpha_top5_10000), "y", st_event, "Staking T5, no ctrls", FALSE),
  coef_extract(h2_st %>% rename(y = h2alpha_top5_10000), "y", st_event, "Staking T5, ctrls", TRUE),
  coef_extract(h2_st %>% rename(y = h2alpha_top10_10000), "y", st_event, "Staking T10, no ctrls", FALSE),
  coef_extract(h2_st %>% rename(y = h2alpha_top10_10000), "y", st_event, "Staking T10, ctrls", TRUE)
)
write_csv(h2_coef, file.path(data_add, "h2_core_coefficients_for_plot.csv"))

plot_coef_subset <- function(df, specs, term_name, title_text) {
  df %>%
    filter(spec %in% specs, term == term_name) %>%
    mutate(spec = factor(spec, levels = rev(specs))) %>%
    ggplot(aes(x = estimate, y = spec)) +
    geom_vline(xintercept = 0, color = "grey35", linewidth = 0.4) +
    geom_errorbarh(aes(xmin = conf.low, xmax = conf.high), height = 0.12, color = col_post) +
    geom_point(size = 2.1, shape = 21, fill = col_light_post, color = col_post, stroke = 0.65) +
    labs(title = title_text, x = "Coefficient", y = NULL) +
    theme_paper()
}

p7 <- wrap_figure(
  plot_grid(
    plot_coef_subset(h2_coef, c("Shanghai T5, no ctrls", "Shanghai T5, ctrls", "Shanghai T10, no ctrls", "Shanghai T10, ctrls"), "post", "Panel A. Shanghai: level shift (post)"),
    plot_coef_subset(h2_coef, c("Shanghai T5, no ctrls", "Shanghai T5, ctrls", "Shanghai T10, no ctrls", "Shanghai T10, ctrls"), "post_trend", "Panel B. Shanghai: trend shift (post x trend)"),
    plot_coef_subset(h2_coef, c("Staking T5, no ctrls", "Staking T5, ctrls", "Staking T10, no ctrls", "Staking T10, ctrls"), "post", "Panel C. Staking: level shift (post)"),
    plot_coef_subset(h2_coef, c("Staking T5, no ctrls", "Staking T5, ctrls", "Staking T10, no ctrls", "Staking T10, ctrls"), "post_trend", "Panel D. Staking: trend shift (post x trend)"),
    ncol = 2, align = "hv"
  ),
  "Figure 7. Core H2 coefficients across main and robustness specifications",
  "Newey-West lag 7. H2 Pareto alpha variables are scaled by 10000 for consistency with H1 reporting."
)
save_plot_dual(p7, "Figure_07_h2_core_coefficients", 11.2, 9.3)

h2_sensitivity <- h2_cutoff %>%
  left_join(
    h2_main %>%
      transmute(
        date,
        active_addr_cnt,
        eth_return,
        realized_vol,
        usd_index,
        us_macro_day,
        weekend,
        post = as.integer(date >= sh_event),
        trend = as.integer(date - sh_event),
        post_trend = ifelse(date >= sh_event, as.integer(date - sh_event), 0)
      ),
    by = "date"
  ) %>%
  group_split(tail_pct) %>%
  lapply(function(d) {
    d <- d %>% mutate(y = pareto_alpha * 10000)
    fit <- lm(y ~ trend + post + post_trend + active_addr_cnt + eth_return + realized_vol + usd_index + us_macro_day + weekend, data = d)
    nw_tidy(fit) %>%
      filter(term == "post_trend") %>%
      mutate(tail_pct = unique(d$tail_pct))
  }) %>%
  bind_rows() %>%
  arrange(tail_pct)
write_csv(h2_sensitivity, file.path(data_add, "h2_sensitivity_posttrend_by_cutoff.csv"))

p8 <- ggplot(h2_sensitivity, aes(x = tail_pct, y = estimate)) +
  geom_hline(yintercept = 0, color = "grey35", linewidth = 0.4) +
  geom_ribbon(aes(ymin = conf.low, ymax = conf.high), fill = col_ci, alpha = 0.55) +
  geom_line(color = col_pre, linewidth = 0.7) +
  geom_point(color = col_pre, size = 1.8) +
  geom_vline(xintercept = c(5, 10), linetype = "22", color = col_event, linewidth = 0.5) +
  scale_x_continuous(breaks = c(1:10, 12, 15)) +
  labs(
    title = "Figure 8. Sensitivity of H2 trend-shift estimates to alternative tail cutoffs",
    subtitle = "The plotted coefficient is the HAC estimate on post x trend from the Shanghai Upgrade specification.",
    x = "Tail cutoff (%)",
    y = "Coefficient on post x trend (x10000)"
  ) +
  theme_paper()
save_plot_dual(p8, "Figure_08_h2_cutoff_sensitivity", 8.2, 5.6)

h2_pre_stability <- h2_cutoff %>%
  filter(date < sh_event) %>%
  group_by(tail_pct) %>%
  summarise(
    mean_alpha = mean(pareto_alpha * 10000, na.rm = TRUE),
    sd_alpha = sd(pareto_alpha * 10000, na.rm = TRUE),
    mean_xi = mean(hill_xi, na.rm = TRUE),
    sd_xi = sd(hill_xi, na.rm = TRUE),
    n = dplyr::n(),
    .groups = "drop"
  ) %>%
  mutate(
    alpha_low = mean_alpha - 1.96 * sd_alpha / sqrt(n),
    alpha_high = mean_alpha + 1.96 * sd_alpha / sqrt(n),
    xi_low = mean_xi - 1.96 * sd_xi / sqrt(n),
    xi_high = mean_xi + 1.96 * sd_xi / sqrt(n)
  )
write_csv(h2_pre_stability, file.path(data_add, "h2_pre_event_stability_by_cutoff.csv"))

pA5a <- ggplot(h2_pre_stability, aes(x = tail_pct, y = mean_alpha)) +
  geom_ribbon(aes(ymin = alpha_low, ymax = alpha_high), fill = col_ci, alpha = 0.55) +
  geom_line(color = col_pre, linewidth = 0.7) +
  geom_point(color = col_pre, size = 1.8) +
  geom_vline(xintercept = c(5, 10), linetype = "22", color = col_event, linewidth = 0.5) +
  labs(title = "Panel A. Pre-event average Pareto alpha", x = "Tail cutoff (%)", y = "Mean Pareto alpha (x10000)") +
  theme_paper()

pA5b <- ggplot(h2_pre_stability, aes(x = tail_pct, y = mean_xi)) +
  geom_ribbon(aes(ymin = xi_low, ymax = xi_high), fill = "#DDEBDD", alpha = 0.55) +
  geom_line(color = col_alt, linewidth = 0.7) +
  geom_point(color = col_alt, size = 1.8) +
  geom_vline(xintercept = c(5, 10), linetype = "22", color = col_event, linewidth = 0.5) +
  labs(title = "Panel B. Pre-event average Hill xi", x = "Tail cutoff (%)", y = "Mean Hill xi") +
  theme_paper()

pA5 <- wrap_figure(
  plot_grid(pA5a, pA5b, ncol = 1, align = "v"),
  "Figure A5. Pre-event stability across tail cutoffs",
  "Means and 95% confidence intervals are computed across pre-event days from January 12, 2023 to April 11, 2023."
)
save_plot_dual(pA5, "Figure_A5_pre_event_stability", 8.2, 8.8)

sh_pre_hist <- read_csv(file.path(data_add, "shanghai_pre_event_hist_20230112_20230411.csv"), show_col_types = FALSE)
h2_ks <- ks_from_hist(sh_pre_hist, c(1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 12, 15))
write_csv(h2_ks, file.path(data_add, "h2_pre_event_ks_by_cutoff.csv"))

pA6 <- ggplot(h2_ks, aes(x = tail_pct, y = ks_stat)) +
  geom_line(color = col_pre, linewidth = 0.7) +
  geom_point(color = col_pre, size = 1.8) +
  geom_vline(xintercept = c(5, 10), linetype = "22", color = col_event, linewidth = 0.5) +
  labs(
    title = "Figure A6. Tail-cutoff selection based on the pre-event KS statistic",
    subtitle = "The KS statistic is computed from the pooled pre-event balance histogram as an approximate goodness-of-fit diagnostic.",
    x = "Tail cutoff (%)",
    y = "KS statistic"
  ) +
  theme_paper()
save_plot_dual(pA6, "Figure_A6_ks_cutoff_selection", 8.2, 5.2)

prepare_logccdf <- function(path, event_name) {
  read_csv(path, show_col_types = FALSE) %>%
    mutate(
      period = factor(period, levels = c("pre_7d", "post_7d"), labels = c("Pre-event 7d", "Post-event 7d")),
      log_ccdf = log(as.numeric(ccdf)),
      log_balance_mid = as.numeric(log_balance_mid),
      ccdf = as.numeric(ccdf),
      event = event_name
    ) %>%
    filter(ccdf <= 0.15, ccdf > 0)
}

logccdf_all <- bind_rows(
  prepare_logccdf(file.path(data_add, "shanghai_logccdf_hist_7d.csv"), "Shanghai Upgrade"),
  prepare_logccdf(file.path(data_add, "staking_logccdf_hist_7d.csv"), "The Merge / PoS transition")
)
write_csv(logccdf_all, file.path(data_add, "h2_logccdf_tail_distribution_combined.csv"))

pA7 <- ggplot(logccdf_all, aes(x = log_balance_mid, y = log_ccdf, color = period, linetype = period)) +
  geom_line(linewidth = 0.7) +
  facet_wrap(~event, ncol = 1, scales = "free_y") +
  scale_color_manual(values = c("Pre-event 7d" = col_pre, "Post-event 7d" = col_post)) +
  scale_linetype_manual(values = c("solid", "22")) +
  labs(
    title = "Figure A7. Pre- and post-event log-CCDF of ETH balance tails",
    subtitle = "Each panel uses pooled 7-day windows immediately before and after the event and focuses on the upper tail (CCDF <= 15%).",
    x = "log ETH balance",
    y = "log Pr(balance > x)"
  ) +
  theme_paper()
save_plot_dual(pA7, "Figure_A7_logccdf_tail_distribution", 8.2, 8.0)

placebo_top5 <- placebo_distribution(h2_main %>% mutate(y = h2alpha_top5_10000), "y", sh_event, n_draws = 500L)
placebo_top10 <- placebo_distribution(h2_main %>% mutate(y = h2alpha_top10_10000), "y", sh_event, n_draws = 500L)
placebo_df <- bind_rows(
  placebo_top5 %>% mutate(series = "Top 5%"),
  placebo_top10 %>% mutate(series = "Top 10%")
)
write_csv(placebo_df, file.path(data_add, "h2_placebo_posttrend_distribution.csv"))

plot_placebo <- function(df, title_text) {
  ggplot(df, aes(x = fake_coef)) +
    geom_histogram(bins = 35, fill = col_ci, color = col_pre) +
    geom_vline(aes(xintercept = true_coef), color = col_event, linewidth = 0.8) +
    labs(title = title_text, x = "Placebo coefficient on post x trend", y = "Count") +
    theme_paper()
}

pA8 <- wrap_figure(
  plot_grid(
    plot_placebo(placebo_df %>% filter(series == "Top 5%"), "Panel A. Top 5%"),
    plot_placebo(placebo_df %>% filter(series == "Top 10%"), "Panel B. Top 10%"),
    ncol = 1, align = "v"
  ),
  "Figure A8. Placebo distribution of H2 post x trend estimates",
  "500 placebo break dates are sampled with replacement from the trimmed interior of the Shanghai window. The solid vertical line marks the true Shanghai coefficient.",
  top_pad = 0.085,
  bottom_pad = 0.085
)
save_plot_dual(pA8, "Figure_A8_placebo_distribution", 8.2, 8.4)

plot_kgrid <- function(df, yvar, title_prefix, filename) {
  df <- df %>% mutate(date = as.Date(date))
  p_full <- ggplot(df, aes(x = tail_pct, y = .data[[yvar]], color = factor(date), linetype = factor(date))) +
    geom_line(linewidth = 0.7) +
    geom_vline(xintercept = c(0.5, 1, 5, 10, 15), linetype = "22", color = "grey70", linewidth = 0.4) +
    labs(title = "Panel A. Full range", x = "Tail cutoff (%)", y = ifelse(yvar == "pareto_alpha", "Pareto alpha", "Hill xi")) +
    scale_color_manual(values = c(col_pre, col_post, col_alt)) +
    theme_paper()
  p_small <- ggplot(df %>% filter(tail_pct <= 3), aes(x = tail_pct, y = .data[[yvar]], color = factor(date), linetype = factor(date))) +
    geom_line(linewidth = 0.7) +
    geom_vline(xintercept = c(0.1, 0.5, 1), linetype = "22", color = "grey70", linewidth = 0.4) +
    labs(title = "Panel B. Zoom: 0.1% to 3%", x = "Tail cutoff (%)", y = ifelse(yvar == "pareto_alpha", "Pareto alpha", "Hill xi")) +
    scale_color_manual(values = c(col_pre, col_post, col_alt)) +
    theme_paper()
  p_large <- ggplot(df %>% filter(tail_pct >= 1), aes(x = tail_pct, y = .data[[yvar]], color = factor(date), linetype = factor(date))) +
    geom_line(linewidth = 0.7) +
    geom_vline(xintercept = c(1, 5, 10, 15), linetype = "22", color = "grey70", linewidth = 0.4) +
    labs(title = "Panel C. Zoom: 1% to 15%", x = "Tail cutoff (%)", y = ifelse(yvar == "pareto_alpha", "Pareto alpha", "Hill xi")) +
    scale_color_manual(values = c(col_pre, col_post, col_alt)) +
    theme_paper()
  pg <- wrap_figure(
    plot_grid(p_full, p_small, p_large, ncol = 1, align = "v"),
    title_prefix,
    top_pad = 0.07,
    bottom_pad = 0.03
  )
  save_plot_dual(pg, filename, 8.2, 10.4)
}

kgrid_sh <- read_csv(file.path(root, "data", "H2_Shanghai", "h2_kgrid_3dates_v1.csv"), show_col_types = FALSE)
kgrid_st <- read_csv(file.path(root, "data", "H2_Staking", "h2_kgrid_3dates_20220615_20221215_v1.csv"), show_col_types = FALSE)

plot_kgrid(kgrid_sh, "pareto_alpha", "Figure A1. H2 Shanghai Pareto alpha(k) stability across tail cutoffs", "Figure_A1_shanghai_alpha_kgrid")
plot_kgrid(kgrid_sh, "hill_xi", "Figure A2. H2 Shanghai Hill xi(k) stability across tail cutoffs", "Figure_A2_shanghai_hillxi_kgrid")
plot_kgrid(kgrid_st, "pareto_alpha", "Figure A3. H2 staking-event Pareto alpha(k) stability across tail cutoffs", "Figure_A3_staking_alpha_kgrid")
plot_kgrid(kgrid_st, "hill_xi", "Figure A4. H2 staking-event Hill xi(k) stability across tail cutoffs", "Figure_A4_staking_hillxi_kgrid")

