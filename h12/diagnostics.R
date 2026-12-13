# Event study and robust Wald tests. Omitted week -1 spans days -7 to -1.
weekly_model <- function(x, y, event, outcome) {
  x$week <- floor(as.numeric(x$date - events[event]) / 7)
  x <- x[x$week %in% -12:12, ]
  x$bin <- relevel(factor(x$week, levels = -12:12), ref = "-1")
  x$trend_es <- seq_len(nrow(x))
  fit <- lm(reformulate(c("bin", "trend_es", full), y), data = x)
  vc <- nw(fit)
  z <- estimates(fit, vc)
  z <- z[startsWith(z$term, "bin"), ]
  z$week <- as.integer(sub("^bin", "", z$term))
  terms <- z$term[z$week < -1]
  b <- coef(fit)[terms]
  q <- length(b)
  stopifnot(q == 11, nrow(z) == 24)
  f <- as.numeric(crossprod(b, qr.solve(vc[terms, terms], b))) / q
  df <- df.residual(fit)
  test <- data.frame(event, outcome, restrictions = q, f_statistic = f, df1 = q, df2 = df,
                     p_value = pf(f, q, df, lower.tail = FALSE))
  list(test = test, weekly = data.frame(event, outcome, z))
}
weekly_fits <- lapply(1:6, function(i) {
  weekly_model(panel(i), models$y[i], models$event[i], models$outcome[i])
})
tests <- stack(lapply(weekly_fits, "[[", "test"))
save_csv(tests, "pretrend_tests")
save_csv(stack(lapply(weekly_fits, "[[", "weekly")), "weekly")

# The earlier appendix plots used Stata's decimal CSV export for Merge alpha.
# Baseline, HAC lag tests, correlations and pre-trend tests above retain DTA precision.
m2_plot <- read.csv(file.path(input, "panel_H1_H2alpha_20220615_20221215_v2_merged_ok.csv"))
dates_en <- paste0(format(m2$date, "%d"), tolower(month.abb[as.integer(format(m2$date, "%m"))]),
                   format(m2$date, "%Y"))
stopifnot(identical(m2_plot$date, dates_en))
m2_plot$date <- m2$date
m2_plot <- scale_tail(m2_plot)
# Figure 5 used the rounded Stata CSV for the two Merge tail regressions.
weekly_plot <- stack(lapply(1:6, function(i) {
  if (i <= 4) return(weekly_fits[[i]]$weekly)
  weekly_model(m2_plot, models$y[i], models$event[i], models$outcome[i])$weekly
}))
save_csv(weekly_plot, "weekly_for_plot")
plot_format <- function(z) {
  data.frame(term = z$term, estimate = z$estimate, std.error = z$se,
             statistic = z$estimate / z$se, p.value = z$p_value,
             conf.low = z$conf_low, conf.high = z$conf_high)
}
figure_coefs <- function(i) {
  x <- if (i %in% 5:6) m2_plot else panel(i)
  x <- center_event(x, events[models$event[i]])
  label <- paste0(if (i <= 3) "Shanghai" else "Staking",
                  switch(models$outcome[i], hhi = "", top5 = " T5", top10 = " T10"))
  stack(lapply(c("none", "full"), function(spec) {
    z <- estimates(fit_its(x, models$y[i], spec))
    d <- plot_format(z[z$term %in% c("post", "post_trend"), ])
    d$spec <- paste0(label, if (spec == "none") ", no ctrls" else ", ctrls")
    d
  }))
}
save_csv(stack(lapply(c(1, 4), figure_coefs)), "h1_core_coefficients_for_plot")
save_csv(stack(lapply(c(2, 3, 5, 6), figure_coefs)), "h2_core_coefficients_for_plot")

# The same 500 sampled break dates are used for both Shanghai tails.
# Evaluate each unique date once, then restore the draw order and duplicates.
set.seed(20260418, kind = "Mersenne-Twister", sample.kind = "Rejection")
draws <- sample(sh$date[31:(nrow(sh) - 30)], 500, replace = TRUE)
save_csv(data.frame(draw = seq_along(draws), date = draws), "placebo_dates")
placebo <- stack(lapply(2:3, function(i) {
  slope <- function(date) {
    fit <- fit_its(center_event(sh, date), models$y[i], "full")
    unname(coef(fit)["post_trend"])
  }
  unique_slopes <- vapply(unique(draws), slope, numeric(1))
  data.frame(fake_coef = unique_slopes[match(draws, unique(draws))],
             true_coef = slope(events["shanghai"]), series = if (i == 2) "Top 5%" else "Top 10%")
}))
save_csv(placebo, "h2_placebo_posttrend_distribution")

# Shanghai cutoff grid for Appendix Figures A7 and A11.
grid <- lapply(c(1:10, 12, 15), function(pct) {
  d <- read_daily(sprintf("h2_daily_cutoff_%dpct.csv", pct), sh$date, pct)
  x <- center_event(sh, events["shanghai"])
  x$y <- 10000 * d$pareto_alpha
  z <- estimates(fit_its(x, "y", "full"))
  slope <- plot_format(z[z$term == "post_trend", ])
  slope$tail_pct <- pct
  pre <- x$post == 0
  a <- x$y[pre]
  xi <- d$hill_xi[pre]
  n <- sum(pre)
  band <- 1.96 / sqrt(n)
  stability <- data.frame(tail_pct = pct, mean_alpha = mean(a), sd_alpha = sd(a),
                          mean_xi = mean(xi), sd_xi = sd(xi), n = n,
                          alpha_low = mean(a) - band*sd(a), alpha_high = mean(a) + band*sd(a),
                          xi_low = mean(xi) - band*sd(xi), xi_high = mean(xi) + band*sd(xi))
  list(slope = slope, stability = stability)
})
save_csv(stack(lapply(grid, "[[", "slope")), "h2_sensitivity_posttrend_by_cutoff")
save_csv(stack(lapply(grid, "[[", "stability")), "h2_pre_event_stability_by_cutoff")

# Alternative tail indicators for A6. As in the archived analysis, displayed
# counts come from the main panel. Save the approximate threshold counts too.
alt <- stack(lapply(c("shanghai", "merge"), function(event) {
  x <- if (event == "shanghai") sh else m2
  window <- if (event == "shanghai") "shanghai" else "staking"
  keys <- c("1", "0_5", "0_1", "1", "5")
  stack(lapply(seq_along(keys), function(i) {
    pct <- as.numeric(sub("_", ".", keys[i]))
    d <- read_daily(sprintf("alt_tail_%s_%spct.csv", window, keys[i]), x$date, pct)
    x$y <- 10000 * (if (i <= 3) d$top_share else d$tail_hhi)
    count <- x[[paste0("k_top", sub("_", "", keys[i]), "pct")]]
    z <- estimates(fit_its(x, "y", "full"))
    indicator <- if (i <= 3) "Top %g%% ETH share (x10000)" else "Tail HHI among top %g%% (x10000)"
    data.frame(event, indicator = sprintf(indicator, pct), count_n = sum(count),
               threshold_count = sum(d$k), z)
  }))
}))
save_csv(alt, "alternative_coefficients")
