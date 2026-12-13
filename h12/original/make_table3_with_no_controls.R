# Audit copy with relative paths. For replication run Rscript --vanilla h12/run.R
suppressPackageStartupMessages({
  library(dplyr)
  library(haven)
  library(sandwich)
  library(lmtest)
  library(readr)
})
root <- 'h12'
dir.create("outputs/h12/original", recursive = TRUE, showWarnings = FALSE)
market_ctrl <- c('eth_return', 'realized_vol', 'usd_index', 'weekend')
st_event <- as.Date('2022-09-15')
hac_lag <- 7
stars <- function(p) ifelse(p < 0.01, '***', ifelse(p < 0.05, '**', ifelse(p < 0.10, '*', '')))
fmt_num <- function(x, digits = 4) formatC(x, format = 'f', digits = digits)
fmt_cell <- function(est, se, p, digits = 4) paste0(fmt_num(est, digits), stars(p), ' (', fmt_num(se, digits), ')')
build_formula <- function(yvar, ctrl_vars = character()) as.formula(paste(yvar, '~', paste(c('trend','post','post_trend', ctrl_vars), collapse=' + ')))
nw_extract <- function(fit, terms = c('trend','post','post_trend'), lag = hac_lag) {
  vc <- NeweyWest(fit, lag = lag, prewhite = FALSE, adjust = TRUE)
  ct <- coeftest(fit, vcov. = vc)
  tibble(term = rownames(ct), estimate = unname(ct[,1]), std_error = unname(ct[,2]), p_value = unname(ct[,4])) %>% filter(term %in% terms)
}
fit_spec <- function(df, yvar, ctrl_vars = character()) {
  fit <- lm(build_formula(yvar, ctrl_vars), data=df)
  td <- nw_extract(fit) %>% mutate(cell = fmt_cell(estimate, std_error, p_value))
  list(terms=td, adj_r2=summary(fit)$adj.r.squared, n=nobs(fit))
}
st_h1 <- read_dta(file.path(root, 'data', 'h1_placebo_modelready_20220615_20221215_v6.dta')) %>%
  mutate(
    date = as.Date(date, origin='1960-01-01'),
    hhi_entity_clean_10000 = hhi_entity_clean * 10000,
    post = as.integer(date >= st_event),
    trend = row_number(),
    post_trend = post * trend
  ) %>% arrange(date)
st_h2 <- read_dta(file.path(root, 'data', 'panel_H1_H2alpha_20220615_20221215_v2_merged_ok.dta')) %>%
  mutate(
    date = as.Date(date, origin='1960-01-01'),
    h2alpha_top5_10000 = h2alpha_top5 * 10000,
    h2alpha_top10_10000 = h2alpha_top10 * 10000
  ) %>% arrange(date)
counts <- list(
  hhi = sum(st_h1$n_entities, na.rm=TRUE),
  top5 = sum(st_h2$k_top5pct, na.rm=TRUE),
  top10 = sum(st_h2$k_top10pct, na.rm=TRUE)
)
panels <- list(
  list(name='Panel A. H1 scaled HHI', key='hhi', data=st_h1, y='hhi_entity_clean_10000'),
  list(name='Panel B. H2 Pareto alpha Top 5%', key='top5', data=st_h2, y='h2alpha_top5_10000'),
  list(name='Panel C. H2 Pareto alpha Top 10%', key='top10', data=st_h2, y='h2alpha_top10_10000')
)
rows <- c('Trend','Post','Post x Trend','Controls','Daily regression observations','Underlying construction count','HAC lag','Adjusted R2')
out <- tibble(Variable=rows)
term_map <- c('Trend'='trend','Post'='post','Post x Trend'='post_trend')
for (panel in panels) {
  for (spec in list(list(label='No controls', ctrl=character()), list(label='Market controls only', ctrl=market_ctrl))) {
    fit <- fit_spec(panel$data, panel$y, spec$ctrl)
    vals <- c()
    for (r in rows) {
      if (r %in% names(term_map)) {
        vals <- c(vals, fit$terms$cell[match(term_map[[r]], fit$terms$term)])
      } else if (r == 'Controls') {
        vals <- c(vals, spec$label)
      } else if (r == 'Daily regression observations') {
        vals <- c(vals, format(nrow(panel$data), big.mark=',', scientific=FALSE, trim=TRUE))
      } else if (r == 'Underlying construction count') {
        vals <- c(vals, format(counts[[panel$key]], big.mark=',', scientific=FALSE, trim=TRUE))
      } else if (r == 'HAC lag') {
        vals <- c(vals, as.character(hac_lag))
      } else if (r == 'Adjusted R2') {
        vals <- c(vals, fmt_num(fit$adj_r2, 4))
      }
    }
    out[[paste(panel$name, spec$label, sep=' | ')]] <- vals
  }
}
write_csv(out, 'outputs/h12/original/Table_3_Merge_with_no_controls.csv')
print(out, width=Inf)