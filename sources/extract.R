# Recreate the small research inputs if the original project exports are available.
# Optional. This script has no network access and does not write into sources/data.
args <- commandArgs(trailingOnly = TRUE)
if (length(args) != 1L) stop("Supply the project data directory as one argument.")
root <- args[1]
market <- file.path(root, "H1、H2控制变量")
merge <- file.path(root, "H1稳健性", "HHI指数")
out <- file.path("outputs", "sources", "reexport")
dir.create(out, recursive = TRUE, showWarnings = FALSE)
as_float <- function(x) readBin(writeBin(as.double(x), raw(), size = 4), double(), length(x), size = 4)
stata <- function(f) as.data.frame(haven::read_dta(readBin(f, raw(), file.size(f))))
read <- function(dir, file, ...) read.csv(file.path(dir, file), ...)
save_panel <- function(d, name) {
  d <- d[order(d$date), ]
  stopifnot(!anyDuplicated(d$date), !anyNA(d))
  for (k in names(d)) {
    if (is.double(d[[k]]) && !inherits(d[[k]], "Date")) d[[k]] <- sprintf("%.17g", d[[k]])
  }
  write.csv(d, file.path(out, paste0(name, ".csv")), row.names = FALSE, quote = FALSE)
}

# The 2023 panel stores two distinct entity counts. Keep both visible.
s <- stata(file.path(market, "hhi_entity_final_20230112_20230712_fixmerge.dta"))
old <- read(market, "hhi_entity_20230112_20230712.csv")
active <- read(market, "ctrl_active_addr_std_20230112_20230712.csv")
save_panel(data.frame(
  date = s$date, hhi = s$hhi_entity, scaled_hhi = s$hhi_entity_10000,
  n_clean = s$n_entities, n_panel = old$n_entities[match(s$date, as.Date(old$date))],
  active_addr_cnt = active$active_addr_cnt[match(s$date, as.Date(active$date))]
), "shanghai_hhi")
m <- read(merge, "h1_placebo_modelready_20220615_20221215.csv")
save_panel(data.frame(date = m$date, hhi = m$hhi_entity_clean,
                      n_clean = m$n_entities, active_addr_cnt = m$active_addr_cnt), "merge_hhi")

for (year in 2022:2023) {
  daily <- if (year == 2022) {
    read(file.path(root, "H2稳健性"), "h2alpha_daily_entity_clean_20220615_20221215_v2.csv")
  } else {
    read(file.path(root, "H2 帕累托"), "h2alpha_daily_entity_clean_20230112_20230712_v2.csv")
  }
  save_panel(daily[, c("date", "n_entities_positive", "hill_xi_top5pct", "hill_xi_top10pct")],
             if (year == 2022) "merge_hill" else "shanghai_hill")
}
# Retain the event calendar, omitting dates on which no announcements occurred.
days <- c("date", "cpi_day", "nfp_day", "fomc_day")
ms <- read(market, "ctrl_us_macro_day_20230112_20230712_clean.csv")
invisible(Sys.setlocale("LC_TIME", "C"))
ms$date <- as.Date(ms$date, "%d%b%Y")
mm <- stata(file.path(merge, "ctrl_us_macro_day_20220615_20221215.dta"))
ann <- rbind(ms[, days], mm[, days])
save_panel(ann[rowSums(ann[, -1]) > 0, ], "announcements")

# Retain only the daily high/low ratio and the close relative to the first
# lagged close. In 2023 the closing-price series was logged before differencing.
eth <- read(market, "Bitfinex_ETHUSD_d.csv", skip = 1)
eth$date <- as.Date(eth$date)
prices <- lapply(list(m$date, s$date), function(win) {
  dates <- sort(as.Date(win))
  x <- eth[match(c(min(dates) - 1, dates), eth$date), ]
  end <- as_float(x$close)
  if (format(dates[1], "%Y") == "2023") {
    logged <- as_float(log(end))
    relative <- logged - logged[1]
  } else {
    relative <- end / end[1]
  }
  data.frame(date = dates, close_relative = tail(relative, -1),
             high_low = tail(as_float(x$high) / as_float(x$low), -1))
})
save_panel(do.call(rbind, prices), "eth_ratios")

# Market-control observations for trading dates only.
usd <- lapply(c("US Dollar Index Historical Data 2022.csv", "US Dollar Index Historical Data.csv"),
              function(f) {
                x <- read(market, f)
                data.frame(date = as.Date(x$Date, "%m/%d/%Y"), usd_index = x$Price)
              })
save_panel(do.call(rbind, usd), "usd_trading")
