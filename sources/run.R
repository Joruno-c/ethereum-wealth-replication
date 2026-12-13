# From repository root: Rscript --vanilla sources/run.R
# Rebuild analysis columns before opening the reference Stata panels.
out <- file.path("outputs", "sources")
dir.create(out, recursive = TRUE, showWarnings = FALSE)
as_float <- function(x) readBin(writeBin(as.double(x), raw(), size = 4), double(), length(x), size = 4)
input <- function(name) {
  d <- read.csv(file.path("sources", "data", paste0(name, ".csv")))
  d$date <- as.Date(d$date)
  stopifnot(!anyDuplicated(d$date), !anyNA(d))
  d[order(d$date), ]
}
rebuild <- function(window, start, event, end) {
  sh <- window == "shanghai"
  dates <- seq(as.Date(start), as.Date(end), by = "day")
  day <- as.integer(dates - as.Date(event))
  n <- length(dates)
  hhi <- input(paste0(window, "_hhi"))
  xi <- input(paste0(window, "_hill"))
  stopifnot(identical(hhi$date, dates), identical(xi$date, dates),
            all(hhi$hhi > 0 & hhi$hhi < 1), all(xi$hill_xi_top5pct > 0),
            all(xi$hill_xi_top10pct > 0))
  price <- input("eth_ratios")
  price <- price[match(dates, price$date), ]
  usd <- input("usd_trading")
  usd <- usd[usd$date >= min(dates) & usd$date <= max(dates), ]
  stopifnot(usd$date[1] == dates[1], all(price$high_low >= 1))
  index <- usd$usd_index[findInterval(as.numeric(dates), as.numeric(usd$date))]
  ann <- input("announcements")
  macro <- as.integer(dates %in% ann$date[pmax(ann$cpi_day, ann$nfp_day, ann$fomc_day) == 1])
  rv <- log(price$high_low) / sqrt(4 * log(2))
  ret <- if (sh) diff(c(0, price$close_relative)) else
    as_float(price$close_relative / c(1, head(price$close_relative, -1)) - 1)
  d <- data.frame(
    date = dates, rel_day = day, post = as.integer(day >= 0),
    trend = if (sh) seq_len(n) else day, post_trend = pmax(day, 0L),
    weekend = as.integer(as.POSIXlt(dates)$wday %in% c(0, 6)),
    active_addr_cnt = hhi$active_addr_cnt, us_macro_day = macro,
    usd_index = as_float(index), eth_return = ret,
    realized_vol = if (sh) rv else as_float(rv),
    n_entities = if (sh) hhi$n_panel else hhi$n_clean,
    n_clean = hhi$n_clean, n_entities_positive = xi$n_entities_positive,
    k_top5pct = ceiling(xi$n_entities_positive * 0.05),
    k_top10pct = ceiling(xi$n_entities_positive * 0.10),
    h2alpha_top5 = as_float(1 / xi$hill_xi_top5pct),
    h2alpha_top10 = as_float(1 / xi$hill_xi_top10pct)
  )
  if (sh) {
    d$hhi_entity <- hhi$hhi
    d$hhi_entity_10000 <- hhi$scaled_hhi
    stopifnot(all(abs(d$hhi_entity_10000 - 10000 * d$hhi_entity) < 2e-5))
  } else {
    d$hhi_entity_clean <- as_float(hhi$hhi)
    d$hhi_entity_clean_10000 <- 10000 * d$hhi_entity_clean
    # The archived H1 code for the Merge uses a different time origin.
    d$h1_trend <- seq_len(n)
    d$h1_post_trend <- d$h1_trend * d$post
  }
  d$h2alpha_top5_10000 <- d$h2alpha_top5 * 10000
  d$h2alpha_top10_10000 <- d$h2alpha_top10 * 10000
  stopifnot(!anyNA(d))
  write.csv(d, file.path(out, paste0(window, ".csv")), row.names = FALSE)
  d
}

sh <- rebuild("shanghai", "2023-01-12", "2023-04-12", "2023-07-12")
mg <- rebuild("merge", "2022-06-15", "2022-09-15", "2022-12-15")
check_panel <- function(built, file, h1_only = FALSE) {
  path <- file.path("h12", "data", file)
  ref <- as.data.frame(haven::read_dta(readBin(path, raw(), file.size(path))))
  stopifnot(nrow(built) == nrow(ref), all(built$date == as.Date(ref$date, origin = "1960-01-01")))
  cols <- c("weekend", "active_addr_cnt", "us_macro_day", "usd_index", "eth_return",
            "realized_vol", "n_entities", if ("hhi_entity" %in% names(built))
              c("hhi_entity", "hhi_entity_10000") else "hhi_entity_clean")
  if (!h1_only) {
    cols <- c(cols, "rel_day", "post", "trend", "post_trend", "n_entities_positive",
              "k_top5pct", "k_top10pct", "h2alpha_top5", "h2alpha_top10")
  }
  stopifnot(all(cols %in% names(ref)))
  do.call(rbind, lapply(cols, function(v) {
    delta <- abs(built[[v]] - ref[[v]])
    tol <- if (v %in% c("eth_return", "realized_vol", "hhi_entity")) 1e-13 else 0
    data.frame(file = file, column = v, days = nrow(built),
               max_abs_difference = max(delta), tolerance = tol, pass = all(delta <= tol))
  }))
}
audit <- rbind(
  check_panel(sh, "panel_H1_H2alpha_20230112_20230712_v2.dta"),
  check_panel(mg, "panel_H1_H2alpha_20220615_20221215_v2_merged_ok.dta"),
  check_panel(mg, "h1_placebo_modelready_20220615_20221215_v6.dta", h1_only = TRUE)
)
write.csv(audit, file.path(out, "panel_checks.csv"), row.names = FALSE)
if (!all(audit$pass)) {
  print(audit[!audit$pass, ])
  stop("Rebuilt inputs differ from archived data.")
}
cat(sprintf("Source reconciliation passed for %d series (%d daily comparisons).\n",
            nrow(audit), sum(audit$days)))
cat(sprintf("Shanghai entity-days: archived %.0f, cleaned %.0f. See sources/README.md.\n",
            sum(sh$n_entities), sum(sh$n_clean)))


# Compare counts and identities in the exported diagnostic grids as well.
grids <- list.files(file.path("h12", "data"), pattern = "pct[.]csv$", full.names = TRUE)
stopifnot(length(grids) == 20L)
counts <- do.call(rbind, lapply(grids, function(f) {
  d <- read.csv(f)
  d <- d[order(d$date), ]
  staking <- grepl("staking", basename(f))
  x <- if (staking) mg else sh
  stopifnot(nrow(d) == nrow(x), all(as.Date(d$date) == x$date),
            all(d$k > 0 & d$k <= d$n_entities_positive),
            all(d$top_share > 0 & d$top_share <= 1))
  if ("hill_xi" %in% names(d)) {
    stopifnot(all(abs(d$hill_xi * d$pareto_alpha - 1) < 1e-12))
  } else {
    stopifnot(all(d$tail_hhi > 0 & d$tail_hhi <= 1))
  }
  expected <- if (staking) x$n_clean else x$n_entities_positive
  stopifnot(all(d$n_entities_positive == expected))
  data.frame(file = basename(f), days = nrow(d),
             diagnostic_entity_days = sum(d$n_entities_positive),
             hhi_clean_entity_days = sum(x$n_clean), hill_entity_days = sum(x$n_entities_positive))
}))
write.csv(counts, file.path(out, "diagnostic_counts.csv"), row.names = FALSE)
cat(sprintf("Checked %d diagnostic export files (%d rows).\n", nrow(counts), sum(counts$days)))
