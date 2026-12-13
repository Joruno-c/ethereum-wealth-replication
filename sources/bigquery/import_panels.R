# Offline, from repository root: Rscript --vanilla sources/bigquery/import_panels.R <export-dir>
args <- commandArgs(trailingOnly = TRUE)
if (length(args) != 1L)
  stop("Expected an export directory, --historical or --example.")
example <- args[1] == "--example"
historical <- args[1] == "--historical"
input <- if (historical) "outputs/bigquery/historical" else args[1]
if (historical && !all(file.exists(file.path(input, c("shanghai.csv", "merge.csv")))))
  stop("Run python sources/bigquery/check_exports.py first.")
if (!example && !dir.exists(input)) stop("Cannot find export directory: ", input)
if (dir.exists(".r-library")) .libPaths(c(".r-library", .libPaths()))
for (pkg in c("haven", "sandwich")) {
  if (!requireNamespace(pkg, quietly = TRUE)) stop("Missing R package: ", pkg)
}
options(na.action = "na.fail", stringsAsFactors = FALSE)
out <- "outputs/bigquery"
if (example) out <- file.path(out, "example")
if (historical) out <- file.path(input, "comparison")
if (!example && dir.exists(out) &&
    identical(normalizePath(input), normalizePath(out))) {
  stop("Move or copy the exports to a separate input directory first.")
}
windows <- list(shanghai = c("2023-01-12", "2023-04-12", "2023-07-12"),
                merge = c("2022-06-15", "2022-09-15", "2022-12-15"))
required <- c("date", "hhi_entity", "n_entities", "active_addr_cnt",
              "n_entities_positive", "hill_xi_top5pct", "hill_xi_top10pct")
market <- c("eth_return", "realized_vol", "usd_index", "weekend")
f32 <- function(x) readBin(writeBin(as.double(x), raw(), size = 4), double(), length(x), size = 4)
stack <- function(x) do.call(rbind, unname(x))
read_archive <- function(name, dates) {
  p <- file.path("h12", "data", name)
  x <- as.data.frame(haven::read_dta(readBin(p, raw(), file.size(p))))
  stopifnot(nrow(x) == length(dates), all(x$date == dates))
  x
}
read_daily <- function(event, dates) {
  name <- paste0(event, ".csv")
  file <- file.path(input, name)
  # Keep dates as text until after checking that the ISO keys match exactly.
  x <- read.csv(file, check.names = FALSE, colClasses = "character", row.names = NULL,
                na.strings = c("", "NA", "NULL"), fill = FALSE)
  if (anyDuplicated(names(x))) stop(name, ": duplicate header")
  missing <- setdiff(required, names(x))
  if (length(missing)) stop(name, ": missing columns ", paste(missing, collapse = ", "))
  x <- x[required]
  if (anyNA(x)) stop(name, ": missing date or value")
  if (anyDuplicated(x$date)) stop(name, ": duplicate date ", x$date[anyDuplicated(x$date)])
  absent <- setdiff(as.character(dates), x$date)
  extra <- setdiff(x$date, as.character(dates))
  if (length(absent) || length(extra)) {
    stop(name, ": expected one row per day. Missing: ", paste(head(absent), collapse = ", "),
         ". Unexpected: ", paste(head(extra), collapse = ", "))
  }
  x <- x[match(as.character(dates), x$date), ]
  x$date <- dates
  for (v in required[-1]) {
    z <- suppressWarnings(as.numeric(x[[v]]))
    ok <- is.finite(z) & z > 0
    if (v == "hhi_entity") ok <- ok & z <= 1
    if (v %in% c("n_entities", "n_entities_positive", "active_addr_cnt"))
      ok <- ok & z == floor(z) & z < 2^53
    if (!all(ok)) stop(name, ": invalid ", v, " on ", x$date[which(!ok)[1]])
    x[[v]] <- z
  }
  x
}

# Retain both populations. The final Shanghai HHI export had a different
# entity count from the earlier count used in the reported regressions.
source_data <- function(event, dates) {
  read <- function(suffix) {
    x <- read.csv(file.path("sources", "data", paste0(event, "_", suffix, ".csv")))
    stopifnot(nrow(x) == length(dates), all(as.Date(x$date) == dates))
    x
  }
  a <- read("hhi")
  b <- read("hill")
  data.frame(date = dates, hhi_entity = a$hhi, n_entities = a$n_clean,
             active_addr_cnt = a$active_addr_cnt, b[-1])
}

# Refit only the six headline outcomes with K = 0 or 4 market controls.
# The Merge H1 interaction uses the uncentered time index, as in h12/run.R.
fit_models <- function(event, d) {
  ys <- c(hhi = if (event == "shanghai") "hhi_entity_10000" else "hhi_entity_clean_10000",
          top5 = "h2alpha_top5_10000", top10 = "h2alpha_top10_10000")
  terms <- c("trend", "post", "post_trend")
  stack(lapply(names(ys), function(outcome) {
    x <- d
    if (event == "merge" && outcome == "hhi") {
      x$trend <- x$h1_trend
      x$post_trend <- x$h1_post_trend
    }
    stack(lapply(c("none", "market"), function(spec) {
      rhs <- c(terms, if (spec == "market") market)
      fit <- lm(reformulate(rhs, ys[[outcome]]), data = x)
      b <- coef(fit)[terms]
      v <- sandwich::NeweyWest(fit, lag = 7, prewhite = FALSE, adjust = TRUE)
      se <- sqrt(diag(v))[terms]
      if (any(!is.finite(b)) || any(!is.finite(se)) || any(se <= 0))
        stop(event, ": unusable regression for ", outcome, " / ", spec)
      data.frame(event, outcome, spec, term = terms, n = nobs(fit), estimate = b, se,
                 p_value = 2 * pt(-abs(b / se), df.residual(fit)),
                 adj_r2 = summary(fit)$adj.r.squared, row.names = NULL)
    }))
  }))
}

process <- function(event) {
  sh <- event == "shanghai"
  w <- as.Date(windows[[event]])
  dates <- seq(w[1], w[3], by = "day")
  src <- source_data(event, dates)
  x <- if (example) src else read_daily(event, dates)
  ref <- read_archive(if (sh) "panel_H1_H2alpha_20230112_20230712_v2.dta" else
                      "panel_H1_H2alpha_20220615_20221215_v2_merged_ok.dta", dates)
  # Only market and calendar controls are shared with the frozen study.
  day <- as.integer(dates - w[2])
  d <- data.frame(date = dates, rel_day = day, post = as.integer(day >= 0),
                  trend = if (sh) seq_along(day) else day, post_trend = pmax(day, 0L),
                  active_addr_cnt = x$active_addr_cnt, ref[c(market, "us_macro_day")],
                  n_entities = x$n_entities, n_clean = x$n_entities,
                  n_entities_positive = x$n_entities_positive,
                  k_top5pct = ceiling(x$n_entities_positive / 20),
                  k_top10pct = ceiling(x$n_entities_positive / 10),
                  h2alpha_top5 = f32(1 / x$hill_xi_top5pct),
                  h2alpha_top10 = f32(1 / x$hill_xi_top10pct))
  ref$n_clean <- src$n_entities
  if (sh) {
    d$hhi_entity <- f32(x$hhi_entity)
    d$hhi_entity_10000 <- f32(10000 * x$hhi_entity)
  } else {
    h1 <- read_archive("h1_placebo_modelready_20220615_20221215_v6.dta", dates)
    stopifnot(all(h1[market] == ref[market]), all(h1$n_entities == ref$n_entities))
    ref$hhi_entity_clean <- h1$hhi_entity_clean
    d$hhi_entity_clean <- f32(x$hhi_entity)
    d$hhi_entity_clean_10000 <- d$hhi_entity_clean * 10000
    ref$hhi_entity_clean_10000 <- ref$hhi_entity_clean * 10000
    ref$h1_trend <- d$h1_trend <- seq_along(day)
    ref$h1_post_trend <- d$h1_post_trend <- d$h1_trend * d$post
  }
  for (v in c("h2alpha_top5", "h2alpha_top10")) {
    d[[paste0(v, "_10000")]] <- 10000 * d[[v]]
    ref[[paste0(v, "_10000")]] <- 10000 * ref[[v]]
  }
  for (v in c("hill_xi_top5pct", "hill_xi_top10pct")) {
    d[[v]] <- x[[v]]
    ref[[v]] <- src[[v]]
  }
  d$hhi_input <- x$hhi_entity
  ref$hhi_input <- src$hhi_entity
  if (any(!is.finite(as.matrix(d[-1]))) ||
      any(d$h2alpha_top5 <= 0 | d$h2alpha_top10 <= 0 | f32(x$hhi_entity) <= 0))
    stop(event, ": inputs are out of range after conversion to single precision.")

  daily <- stack(lapply(setdiff(names(d), "date"), function(v) {
    data.frame(event, date = dates, variable = v, imported = d[[v]], archived = ref[[v]],
               delta = d[[v]] - ref[[v]])
  }))
  summary <- stack(lapply(split(daily, daily$variable), function(z) {
    data.frame(event, variable = z$variable[1], days = nrow(z),
               different_days = sum(z$delta != 0), max_abs_delta = max(abs(z$delta)),
               mean_abs_delta = mean(abs(z$delta)), sum_delta = sum(z$delta))
  }))
  new <- fit_models(event, d)
  old <- fit_models(event, ref)
  keys <- c("event", "outcome", "spec", "term", "n")
  stopifnot(identical(new[keys], old[keys]))
  comp <- new[keys]
  for (v in c("estimate", "se", "p_value", "adj_r2")) {
    comp[[paste0("imported_", v)]] <- new[[v]]
    comp[[paste0("archived_", v)]] <- old[[v]]
    comp[[paste0("delta_", v)]] <- new[[v]] - old[[v]]
  }
  list(panel = d, daily = daily, summary = summary, coefficients = comp)
}

# Validate both exports and fit all specifications before writing anything.
result <- lapply(names(windows), process)
names(result) <- names(windows)
dir.create(out, showWarnings = FALSE, recursive = TRUE)
save <- function(x, name) {
  write.csv(x, file.path(out, paste0(name, ".csv")), row.names = FALSE)
}
for (event in names(result)) save(result[[event]]$panel, event)
combine <- function(key) stack(lapply(result, "[[", key))
save(combine("daily"), "daily_comparison")
s <- combine("summary")
save(s, "comparison_summary")
cfs <- combine("coefficients")
save(cfs, "coefficient_comparison")
if (example) message("EXAMPLE: archived aggregates used as input. No cloud data downloaded.")
message(sprintf("Imported 366 days. %d/%d daily series differ at stored precision.",
                sum(s$different_days > 0), nrow(s)))
message(sprintf("Maximum absolute change across 36 coefficients: %.9g", max(abs(cfs$delta_estimate))))
message("Comparison files: ", out)

# Only the pinned historical exports should reproduce the displayed results.
# Fresh exports are always reported on their own terms, even when they differ.
if (historical) {
  stars <- function(p) as.integer(p < .1) + as.integer(p < .05) + as.integer(p < .01)
  matches <- stars(cfs$imported_p_value) == stars(cfs$archived_p_value)
  for (v in c("estimate", "se", "adj_r2")) {
    matches <- matches & (sprintf("%.4f", cfs[[paste0("imported_", v)]]) ==
                          sprintf("%.4f", cfs[[paste0("archived_", v)]]))
  }
  if (length(matches) != 36 || !all(matches)) {
    print(cfs[!matches, ])
    stop("Historical results changed. Inspect ", file.path(out, "coefficient_comparison.csv"))
  }
  message("Historical comparison: 36/36 terms match at report precision, including SEs and stars.")
}
