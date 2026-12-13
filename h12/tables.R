# Display tables follow the final report, with ASCII labels and one header row.
stars <- function(p) ifelse(p < .01, "***", ifelse(p < .05, "**", ifelse(p < .10, "*", "")))
cell <- function(z) sprintf("%.4f%s (%.4f)", z$estimate, stars(z$p_value), z$se)
count_fmt <- function(n) sprintf("%.0f", n)
event_label <- function(x) ifelse(x == "shanghai", "Shanghai Upgrade", "The Merge / PoS transition")
outcome_label <- c(hhi = "H1 scaled HHI", raw_hhi = "H1 raw HHI",
                   top5 = "H2 Pareto alpha Top 5%", top10 = "H2 Pareto alpha Top 10%")
labels <- function(i) {
  data.frame(event = event_label(models$event[i]), outcome = unname(outcome_label[models$outcome[i]]))
}
extract <- function(i, spec = "market", lag = 7, terms = "post_trend") {
  z <- results[results$model == i & results$spec == spec & results$lag == lag, ]
  stopifnot(all(terms %in% z$term))
  z[match(terms, z$term), ]
}
vars <- c(models$y[1:3], "post", "trend", "post_trend", market)
desc <- stack(lapply(vars, function(var) {
  x <- sh[[var]]
  q <- quantile(x, c(.25, .5, .75), names = FALSE)
  data.frame(variable = var, mean = mean(x), sd = sd(x), min = min(x), p25 = q[1],
             median = q[2], p75 = q[3], max = max(x), N = length(x))
}))
save_csv(desc, "descriptive_statistics")
table_1 <- desc
# The v12 Word table showed up to eight characters per statistic, including
# decimal point and sign. The v13 pass then applied three-decimal rounding.
report_desc <- function(x) {
  digits <- 6 - floor(log10(pmax(abs(x), 1))) - as.integer(x < 0)
  shown <- round(x, digits)
  sprintf("%.3f", sign(shown) * floor(abs(shown)*1000 + 0.5)/1000)
}
table_1[2:8] <- lapply(desc[2:8], report_desc)

main_table <- function(ids) {
  tab <- data.frame(variable = c("Trend", "Post", "Post x Trend", "Controls", "Daily observations",
                                 "Underlying construction count", "HAC lag", "Adjusted R2"))
  for (i in ids) for (spec in c("none", "market")) {
    z <- extract(i, spec, terms = terms_its)
    tab[[paste(models$outcome[i], spec, sep = "_")]] <-
      c(cell(z), if (spec == "none") "No" else "Yes", z$n[1], count_fmt(models$count_n[i]),
        z$lag[1], sprintf("%.4f", z$adj_r2[1]))
  }
  tab
}
table_2 <- main_table(1:3)
table_3 <- main_table(4:6)
table_A3 <- stack(lapply(c(1, 7, 4, 8, 2, 3, 5, 6), function(i) {
  data.frame(labels(i), lag7 = cell(extract(i)), lag14 = cell(extract(i, lag = 14)),
             lag30 = cell(extract(i, lag = 30)), days = extract(i)$n,
             count = count_fmt(models$count_n[i]))
}))
table_A4 <- stack(lapply(1:6, function(i) {
  data.frame(labels(i), none = cell(extract(i, "none")), market = cell(extract(i)),
             full = cell(extract(i, "full")))
}))
table_A5 <- data.frame(labels(1:6), restrictions = tests$restrictions,
                       f_statistic = sprintf("%.7g", tests$f_statistic),
                       df1 = tests$df1, df2 = tests$df2,
                       p_value = sprintf("%.0f", 1 - pf(tests$f_statistic, tests$df1, tests$df2)),
                       decision = ifelse(tests$p_value < .05, "Reject", "Do not reject"))
post <- alt[alt$term == "post", ]
interaction <- alt[alt$term == "post_trend", ]
table_A6 <- data.frame(event = event_label(post$event), indicator = post$indicator,
                       post = cell(post), post_trend = cell(interaction), days = post$n,
                       count = count_fmt(post$count_n))
placebo_stats <- stack(lapply(c("Top 10%", "Top 5%"), function(series) {
  d <- placebo[placebo$series == series, ]
  observed <- unique(d$true_coef)
  exceed <- sum(abs(d$fake_coef) >= abs(observed))
  data.frame(series, draws = nrow(d), observed, exceed, p_value = (1 + exceed)/(1 + nrow(d)))
}))
save_csv(placebo_stats, "placebo_statistics")
table_A7 <- with(placebo_stats, data.frame(series, draws, observed = sprintf("%.3f", observed),
                                           p_value = sprintf("%.3f", p_value)))

# Pearson correlations with two-sided t tests. Report the lower triangle.
cor_table <- function(x, outcomes) {
  v <- c(outcomes, full)
  r <- cor(x[v])
  df <- nrow(x) - 2
  p <- 2 * pt(-abs(r) * sqrt(df/(1 - r^2)), df)
  z <- matrix(sprintf("%.3f%s", r, stars(p)), ncol = length(v), dimnames = list(v, v))
  diag(z) <- "1.000"
  z[upper.tri(z)] <- ""
  data.frame(variable = v, z, row.names = NULL)
}
table_A10 <- cor_table(sh, models$y[1])
table_A11 <- cor_table(m1, models$y[4])
table_A12 <- cor_table(sh, models$y[2:3])
table_A13 <- cor_table(m2, models$y[5:6])

table_ids <- c("1", "2", "3", paste0("A", c(3:7, 10:13)))
for (id in table_ids) {
  name <- paste0("table_", id)
  save_csv(get(name), name)
}

