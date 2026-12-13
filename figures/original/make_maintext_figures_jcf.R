suppressPackageStartupMessages({
  library(ggplot2)
  library(dplyr)
  library(readr)
  library(haven)
  library(cowplot)
  library(lmtest)
  library(sandwich)
  library(stringr)
  library(tidyr)
})

root <- Sys.getenv("ORIGINAL_FYP_ROOT", unset = NA_character_)
if (is.na(root)) stop("Archival source only. Use python reproduce.py for the reviewer run.")
paper_add <- file.path(root, "Paper", "add")
dir.create(paper_add, showWarnings = FALSE, recursive = TRUE)

col_pre <- "#1F4E79"
col_post <- "#B35A2A"
col_event <- "#8C2D1C"
col_data <- "#8A8F93"
col_light_pre <- "#DCEAF7"
col_light_post <- "#F3E1D3"

theme_journal <- function() {
  theme_minimal(base_family = "Times New Roman", base_size = 11) +
    theme(
      panel.grid.minor = element_blank(),
      panel.grid.major.x = element_blank(),
      panel.grid.major.y = element_line(color = "grey85", linewidth = 0.25),
      axis.title = element_text(color = "black"),
      axis.text = element_text(color = "black"),
      axis.text.x = element_text(margin = margin(t = 3)),
      axis.text.y = element_text(margin = margin(r = 3)),
      plot.title = element_blank(),
      plot.subtitle = element_blank(),
      plot.caption = element_blank(),
      legend.position = "none",
      strip.text = element_text(face = "plain", size = 11),
      strip.background = element_blank(),
      plot.margin = margin(6, 8, 6, 8)
    )
}

save_plot_dual <- function(plot_obj, name, width, height) {
  pdf_path <- file.path(paper_add, paste0(name, ".pdf"))
  png_path <- file.path(paper_add, paste0(name, ".png"))
  ggsave(pdf_path, plot = plot_obj, device = cairo_pdf, width = width, height = height, bg = "white")
  ggsave(png_path, plot = plot_obj, width = width, height = height, dpi = 400, bg = "white")
}

label_month_day_en <- function(x) {
  x_date <- as.Date(x, origin = "1970-01-01")
  paste0(month.abb[as.integer(format(x_date, "%m"))], " ", format(x_date, "%d"))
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

format_date_long_en <- function(x) {
  x_date <- as.Date(x)
  paste0(month.name[as.integer(format(x_date, "%m"))], " ", format(x_date, "%d"), ", ", format(x_date, "%Y"))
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

  fit <- lm(
    as.formula(
      paste0(
        yvar,
        " ~ week_fac + trend_es + active_addr_cnt + eth_return + realized_vol + usd_index + us_macro_day + weekend"
      )
    ),
    data = out
  )

  nw_tidy(fit) %>%
    filter(grepl("^week_facw", term)) %>%
    mutate(event_week = as.numeric(sub("^week_facw", "", term))) %>%
    arrange(event_week)
}

parse_coef_cell <- function(x) {
  tibble(
    estimate = as.numeric(str_extract(x, "^-?[0-9]+\\.?[0-9]*")),
    std.error = as.numeric(str_match(x, "\\(([-0-9.]+)\\)")[, 2])
  )
}

sh_event <- as.Date("2023-04-12")
st_event <- as.Date("2022-09-15")

h2_main <- read_dta(file.path(root, "data", "H2_Shanghai", "panel_H1_H2alpha_20230112_20230712_v2.dta")) %>%
  mutate(
    date = as.Date(date, origin = "1960-01-01"),
    hhi_entity_10000 = hhi_entity * 10000,
    h2alpha_top5_10000 = h2alpha_top5 * 10000,
    h2alpha_top10_10000 = h2alpha_top10 * 10000
  )

fig1_data <- tibble(
  panel = factor(
    c("A. Secondary event window", "B. Main event window"),
    levels = c("A. Secondary event window", "B. Main event window")
  ),
  start = as.Date(c("2022-06-15", "2023-01-12")),
  event = as.Date(c("2022-09-15", "2023-04-12")),
  end = as.Date(c("2022-12-15", "2023-07-12")),
  event_label = c("The Merge / PoS transition", "Shanghai Upgrade"),
  window_label = c(
    "H1 staking and H2 staking window",
    "H1 Shanghai and H2 Shanghai window"
  )
) %>%
  mutate(
    start_label = format_date_long_en(start),
    end_label = format_date_long_en(end),
    event_date_label = format_date_long_en(event)
  )

p1 <- ggplot(fig1_data) +
  geom_segment(aes(x = start, xend = end, y = 0, yend = 0), linewidth = 1.0, color = "black") +
  geom_rect(aes(xmin = start, xmax = event, ymin = -0.12, ymax = 0.12), fill = col_light_pre, color = col_pre) +
  geom_rect(aes(xmin = event, xmax = end, ymin = -0.12, ymax = 0.12), fill = col_light_post, color = col_post) +
  geom_vline(aes(xintercept = event), linetype = "22", linewidth = 0.45, color = col_event) +
  geom_point(aes(x = event, y = 0), size = 2.7, shape = 16, color = col_event) +
  geom_text(aes(x = event, y = 0.19, label = event_label), size = 3.8, family = "Times New Roman") +
  geom_text(aes(x = event, y = 0.135, label = event_date_label), size = 3.2, family = "Times New Roman") +
  geom_text(aes(x = start, y = -0.18, label = start_label), hjust = 0, size = 3.2, family = "Times New Roman") +
  geom_text(aes(x = end, y = -0.18, label = end_label), hjust = 1, size = 3.2, family = "Times New Roman") +
  geom_text(aes(x = start + (event - start) / 2, y = 0.02, label = window_label), size = 3.2, family = "Times New Roman") +
  facet_grid(panel ~ ., switch = "y") +
  labs(x = NULL, y = NULL) +
  theme_journal() +
  theme(
    axis.text = element_blank(),
    axis.text.x = element_blank(),
    axis.text.y = element_blank(),
    axis.ticks = element_blank(),
    panel.grid = element_blank(),
    strip.placement = "outside",
    plot.margin = margin(8, 10, 8, 10)
  )
save_plot_dual(p1, "Figure_01_institutional_timeline", 8.8, 5.6)

segmented_plot <- function(df, yvar, ylab, panel_label, event_date) {
  dat <- df %>%
    mutate(date = as.Date(date)) %>%
    arrange(date)
  ggplot(dat, aes(x = date, y = .data[[yvar]])) +
    geom_line(color = col_data, linewidth = 0.35) +
    geom_smooth(
      data = dat %>% filter(date < .env$event_date),
      method = "lm",
      se = FALSE,
      color = col_pre,
      linewidth = 0.65
    ) +
    geom_smooth(
      data = dat %>% filter(date >= .env$event_date),
      method = "lm",
      se = FALSE,
      color = col_post,
      linetype = "22",
      linewidth = 0.65
    ) +
    geom_vline(xintercept = event_date, linetype = "22", color = col_event, linewidth = 0.45) +
    scale_x_date(date_breaks = "1 month", labels = label_month_day_en) +
    labs(title = panel_label, x = "Date", y = ylab) +
    theme_journal() +
    theme(
      plot.title = element_text(face = "plain", hjust = 0, size = 11)
    )
}

p2a <- segmented_plot(h2_main, "hhi_entity_10000", "Scaled HHI (x10,000)", "Panel A. H1 Scaled HHI", sh_event)
p2b <- segmented_plot(h2_main, "h2alpha_top5_10000", "Pareto Alpha, Top 5% (x10,000)", "Panel B. H2 Pareto Alpha, Top 5%", sh_event)
p2c <- segmented_plot(h2_main, "h2alpha_top10_10000", "Pareto Alpha, Top 10% (x10,000)", "Panel C. H2 Pareto Alpha, Top 10%", sh_event)
p2 <- plot_grid(p2a, p2b, p2c, ncol = 1, align = "v")
save_plot_dual(p2, "Figure_02_shanghai_raw_dynamics", 7.2, 9.2)

plot_es <- function(td, panel_label) {
  td <- td %>% mutate(period = ifelse(event_week >= 0, "Post-event", "Pre-event"))
  ggplot(td, aes(x = event_week, y = estimate, color = period)) +
    geom_hline(yintercept = 0, color = "grey25", linewidth = 0.4) +
    geom_errorbar(aes(ymin = conf.low, ymax = conf.high), width = 0.16, linewidth = 0.35) +
    geom_point(size = 1.7) +
    scale_x_continuous(breaks = c(-12, -8, -4, -1, 0, 4, 8, 12)) +
    scale_color_manual(values = c("Pre-event" = col_pre, "Post-event" = col_post)) +
    labs(title = panel_label, x = "Event week (omitted = -1)", y = "Coefficient") +
    theme_journal() +
    theme(
      plot.title = element_text(face = "plain", hjust = 0, size = 11)
    )
}

es_h1 <- event_study_df(h2_main, "hhi_entity_10000", sh_event)
es_h2_5 <- event_study_df(h2_main, "h2alpha_top5_10000", sh_event)
es_h2_10 <- event_study_df(h2_main, "h2alpha_top10_10000", sh_event)

p3 <- plot_grid(
  plot_es(es_h1, "Panel A. H1 Scaled HHI"),
  plot_es(es_h2_5, "Panel B. H2 Pareto Alpha, Top 5%"),
  plot_es(es_h2_10, "Panel C. H2 Pareto Alpha, Top 10%"),
  ncol = 1,
  align = "v"
)
save_plot_dual(p3, "Figure_03_shanghai_event_study", 7.2, 9.2)

table2 <- read_csv(file.path(root, "Paper", "reg result", "Table_2_shanghai_baseline_results.csv"), show_col_types = FALSE)
table3 <- read_csv(file.path(root, "Paper", "reg result", "Table_3_merge_secondary_event_evidence.csv"), show_col_types = FALSE)

panel_map <- c(
  "Panel A. H1 scaled HHI" = "H1 scaled HHI",
  "Panel B. H2 Pareto alpha Top 5%" = "H2 Pareto alpha Top 5%",
  "Panel C. H2 Pareto alpha Top 10%" = "H2 Pareto alpha Top 10%"
)

coef_df <- bind_rows(
  table2 %>%
    filter(row_label == "Post x trend") %>%
    pivot_longer(-row_label, names_to = "panel_raw", values_to = "cell") %>%
    mutate(event = "Shanghai Upgrade"),
  table3 %>%
    filter(row_label == "Post x trend") %>%
    pivot_longer(-row_label, names_to = "panel_raw", values_to = "cell") %>%
    mutate(event = "The Merge / PoS Transition")
) %>%
  mutate(outcome = recode(panel_raw, !!!panel_map)) %>%
  bind_cols(parse_coef_cell(.$cell)) %>%
  mutate(
    conf.low = estimate - 1.96 * std.error,
    conf.high = estimate + 1.96 * std.error,
    outcome = factor(
      outcome,
      levels = rev(c("H1 scaled HHI", "H2 Pareto alpha Top 5%", "H2 Pareto alpha Top 10%"))
    ),
    event = factor(event, levels = c("Shanghai Upgrade", "The Merge / PoS Transition"))
  )

p4 <- ggplot(coef_df, aes(x = estimate, y = outcome)) +
  geom_vline(xintercept = 0, color = "grey30", linewidth = 0.4, linetype = "22") +
  geom_errorbarh(aes(xmin = conf.low, xmax = conf.high, color = event), height = 0.10, linewidth = 0.45) +
  geom_point(aes(fill = event, color = event), size = 2.6, shape = 21, stroke = 0.7) +
  scale_color_manual(values = c("Shanghai Upgrade" = col_pre, "The Merge / PoS Transition" = col_post)) +
  scale_fill_manual(values = c("Shanghai Upgrade" = col_light_pre, "The Merge / PoS Transition" = col_light_post)) +
  facet_wrap(~ event, nrow = 1, scales = "free_x") +
  labs(x = "Coefficient on Post x Trend", y = NULL) +
  theme_journal() +
  theme(
    strip.text = element_text(face = "plain", size = 11),
    panel.grid.major.y = element_blank()
  )
save_plot_dual(p4, "Figure_04_combined_core_coefficients_maintext", 8.2, 4.9)

