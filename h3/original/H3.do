* ARCHIVE FOR INSPECTION ONLY. All commands are inside an inactive block.
* The replication uses python h3/run.py from the repository root.
* No Stata installation is needed. The original local directory setup,
* logging, persistent exports and exit commands are omitted. The original
* DTA read is represented by a relative CSV import of the rebuilt panel.
* Table 5. Original nested country/year FE specifications.
* run.py main() builds the model-specific samples and regress() implements
* regress with vce(cluster country_id). The postcoef rows match the
* H3_baseline_results_long.csv checks. Constants also appear in table_5.csv.

/*
import delimited using "outputs/h3/h3_lagged.csv", varnames(1) asdouble clear
capture drop country_id
encode iso3, gen(country_id)
capture drop lngdp
gen lngdp = ln(gdp_per_capita_l1)

capture drop sample_m1 sample_m2 sample_m3
gen byte sample_m1 = !missing(wealth_gini, ca_score, country_id, year)
gen byte sample_m2 = !missing(wealth_gini, ca_score, fi_star_l1, fm_star_l1, country_id, year)
gen byte sample_m3 = !missing(wealth_gini, ca_score, fi_star_l1, fm_star_l1, lngdp, inflation_rate_l1, trade_gdp_ratio_l1, unemployment_rate_l1, urbanization_rate_l1, compulsory_edu_years_l1, country_id, year)

tempfile results
postfile res str24 model str36 variable double b double se double p str3 stars int obs int countries double r2 str3 country_fe str3 year_fe using `results', replace

capture program drop postcoef
program define postcoef
    syntax, Model(string) Var(name)
    local b = _b[`var']
    local se = _se[`var']
    local t = `b'/`se'
    local p = 2*ttail(e(df_r), abs(`t'))
    local stars = cond(`p' < 0.01, "***", cond(`p' < 0.05, "**", cond(`p' < 0.10, "*", "")))
    post res ("`model'") ("`var'") (`b') (`se') (`p') ("`stars'") (e(N)) (e(N_clust)) (e(r2)) ("Yes") ("Yes")
end

reg wealth_gini ca_score i.country_id i.year if sample_m1, vce(cluster country_id)
postcoef, model("(1) FE only") var(ca_score)

reg wealth_gini ca_score fi_star_l1 fm_star_l1 i.country_id i.year if sample_m2, vce(cluster country_id)
postcoef, model("(2) + FD controls") var(ca_score)
postcoef, model("(2) + FD controls") var(fi_star_l1)
postcoef, model("(2) + FD controls") var(fm_star_l1)

reg wealth_gini ca_score fi_star_l1 fm_star_l1 lngdp inflation_rate_l1 trade_gdp_ratio_l1 unemployment_rate_l1 urbanization_rate_l1 compulsory_edu_years_l1 i.country_id i.year if sample_m3, vce(cluster country_id)
foreach v in ca_score fi_star_l1 fm_star_l1 lngdp inflation_rate_l1 trade_gdp_ratio_l1 unemployment_rate_l1 urbanization_rate_l1 compulsory_edu_years_l1 {
    postcoef, model("(3) + Macro controls") var(`v')
}

postclose res
use `results', clear
format b se p r2 %12.6f
*/
