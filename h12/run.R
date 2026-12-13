# Daily on-chain replication. Run from the repository root.
options(stringsAsFactors = FALSE, scipen = 10, na.action = "na.fail")
for (pkg in c("haven", "sandwich")) {
  if (!requireNamespace(pkg, quietly = TRUE)) stop("Please install R package ", pkg)
}
input <- "h12/data"
rebuilt <- "--rebuilt" %in% commandArgs(trailingOnly = TRUE)
output <- if (rebuilt) "outputs/h12/rebuilt" else "outputs/h12"
dir.create(output, recursive = TRUE, showWarnings = FALSE)
save_csv <- function(x, name) {
  write.csv(x, file.path(output, paste0(name, ".csv")), row.names = FALSE, na = "")
}
stack <- function(xs) do.call(rbind, unname(xs))
read_panel <- function(filename, start, end, window) {
  if (rebuilt) {
    path <- file.path("outputs", "sources", paste0(window, ".csv"))
    if (!file.exists(path)) stop("Run Rscript --vanilla sources/run.R first.")
    x <- read.csv(path)
    x$date <- as.Date(x$date)
    x$k_top1pct <- ceiling(x$n_entities_positive / 100)
    x$k_top05pct <- ceiling(x$n_entities_positive / 200)
    x$k_top01pct <- ceiling(x$n_entities_positive / 1000)
  } else {
    path <- file.path(input, filename)
    # Read bytes directly to allow Unicode parent directories on Windows.
    x <- as.data.frame(haven::read_dta(readBin(path, "raw", file.size(path))))
  }
  dates <- seq(as.Date(start), as.Date(end), by = "day")
  stopifnot(nrow(x) == length(dates), all(x$date == dates), !anyDuplicated(x$date),
            all(x$weekend == (as.POSIXlt(x$date)$wday %in% c(0,6))))
  x
}
read_daily <- function(filename, dates, pct) {
  x <- read.csv(file.path(input, filename))
  x$date <- as.Date(x$date)
  x <- x[order(x$date), ]
  stopifnot(length(x$date) == length(dates), all(x$date == dates), all(x$tail_pct == pct))
  x
}

events <- as.Date(c(shanghai = "2023-04-12", merge = "2022-09-15"))
market <- c("eth_return", "realized_vol", "usd_index", "weekend")
full <- c("active_addr_cnt", "eth_return", "realized_vol", "usd_index", "us_macro_day", "weekend")
controls <- list(none = character(), market = market, full = full)
terms_its <- c("trend", "post", "post_trend")
scale_tail <- function(x) {
  x$h2alpha_top5_10000 <- x$h2alpha_top5 * 10000
  x$h2alpha_top10_10000 <- x$h2alpha_top10 * 10000
  x
}
center_event <- function(x, date) {
  x$trend <- as.integer(x$date - date)
  x$post <- as.integer(x$date >= date)
  x$post_trend <- x$post * x$trend
  x
}
sh <- scale_tail(read_panel("panel_H1_H2alpha_20230112_20230712_v2.dta",
                            "2023-01-12", "2023-07-12", "shanghai"))
m1 <- read_panel("h1_placebo_modelready_20220615_20221215_v6.dta",
                 "2022-06-15", "2022-12-15", "merge")
m2 <- scale_tail(read_panel("panel_H1_H2alpha_20220615_20221215_v2_merged_ok.dta",
                            "2022-06-15", "2022-12-15", "merge"))
# Preserve the three original time codings. They matter for the Post coefficient.
stopifnot(all(sh$trend == seq_len(nrow(sh))), all(sh$post == (sh$date >= events["shanghai"])),
          all(sh$post_trend == sh$post * as.integer(sh$date - events["shanghai"])),
          all(m2$trend == as.integer(m2$date - events["merge"])),
          all(m2$post == (m2$date >= events["merge"])), all(m2$post_trend == m2$post*m2$trend))
m1$hhi_entity_clean_10000 <- m1$hhi_entity_clean * 10000
m1$trend <- seq_len(nrow(m1))
m1$post <- as.integer(m1$date >= events["merge"])
m1$post_trend <- m1$post * m1$trend
save_csv(sh, "shanghai")
save_csv(m1, "merge_h1")
save_csv(m2, "merge_h2")

# Six main series in report order, plus two unscaled HHI robustness regressions.
models <- data.frame(
  event = c(rep("shanghai", 3), rep("merge", 3), "shanghai", "merge"),
  outcome = c(rep(c("hhi", "top5", "top10"), 2), "raw_hhi", "raw_hhi"),
  panel = c("sh", "sh", "sh", "m1", "m2", "m2", "sh", "m1"),
  y = c("hhi_entity_10000", "h2alpha_top5_10000", "h2alpha_top10_10000",
        "hhi_entity_clean_10000", "h2alpha_top5_10000", "h2alpha_top10_10000",
        "hhi_entity", "hhi_entity_clean"),
  count = c(rep(c("n_entities", "k_top5pct", "k_top10pct"), 2), "n_entities", "n_entities")
)
panels <- list(sh = sh, m1 = m1, m2 = m2)
panel <- function(i) panels[[models$panel[i]]]
models$count_n <- vapply(1:8, function(i) sum(panel(i)[[models$count[i]]]), numeric(1))
nw <- function(fit, lag = 7) sandwich::NeweyWest(fit, lag = lag, prewhite = FALSE, adjust = TRUE)
estimates <- function(fit, vc = nw(fit)) {
  b <- coef(fit)
  se <- sqrt(diag(vc))
  df <- df.residual(fit)
  stopifnot(identical(names(b), names(se)), all(is.finite(se)))
  half <- qt(.975, df) * se
  data.frame(term = names(b), estimate = b, se = se,
             p_value = 2 * pt(-abs(b/se), df), conf_low = b - half,
             conf_high = b + half, n = nobs(fit), adj_r2 = summary(fit)$adj.r.squared,
             row.names = NULL)
}
fit_its <- function(x, y, spec) lm(reformulate(c(terms_its, controls[[spec]]), y), data = x)
results <- stack(lapply(1:8, function(i) {
  specs <- if (i <= 6) names(controls) else "market"
  stack(lapply(specs, function(spec) {
    fit <- fit_its(panel(i), models$y[i], spec)
    lags <- if (spec == "market") c(7, 14, 30) else 7
    stack(lapply(lags, function(lag) {
      data.frame(models[i, c("event", "outcome")], spec = spec, lag = lag, model = i,
                 estimates(fit, nw(fit, lag)), row.names = NULL)
    }))
  }))
}))
save_csv(results, "coefficients")

source("h12/diagnostics.R")
source("h12/tables.R")
source("h12/verify.R")
