* ARCHIVE FOR INSPECTION ONLY. All commands are inside an inactive block.
* The replication uses python h3/run.py from the repository root.
* No Stata installation is needed. The original local directory setup,
* logging, persistent exports and exit commands are omitted. The original
* DTA read is represented by a relative CSV import of the rebuilt panel.
* Table A9. Original common-sample and lagged-adoption specifications.
* run.py main() creates a calendar-year lag on the unique merged panel.
* regress() implements regress with vce(cluster ctry_id_h3). The post_result
* rows correspond to H3_robustness_results_long.csv in h3/checks.

/*
import delimited using "outputs/h3/h3_lagged.csv", varnames(1) asdouble clear

capture drop ctry_id_h3
encode iso3, gen(ctry_id_h3)

capture confirm variable lngdp
if _rc {
    gen lngdp = ln(gdp_per_capita_l1)
}

* Generate lagged CA from a unique ISO3-year adoption series, then merge it back.
preserve
    keep iso3 year ca_score
    bysort iso3 year: egen ca_min = min(ca_score)
    bysort iso3 year: egen ca_max = max(ca_score)
    assert ca_min == ca_max if !missing(ca_min) & !missing(ca_max)
    duplicates drop iso3 year, force
    capture drop ctry_id_h3
    encode iso3, gen(ctry_id_h3)
    xtset ctry_id_h3 year
    gen ca_score_l1 = L.ca_score
    keep iso3 year ca_score_l1
    tempfile lagca
    save `lagca', replace
restore
merge m:1 iso3 year using `lagca', keep(master match) nogen
label variable ca_score_l1 "Lagged cryptocurrency adoption score"

capture drop sample_common sample_lag_m1 sample_lag_m2 sample_lag_m3
gen byte sample_common = !missing(wealth_gini, ca_score, fi_star_l1, fm_star_l1, lngdp, inflation_rate_l1, trade_gdp_ratio_l1, unemployment_rate_l1, urbanization_rate_l1, compulsory_edu_years_l1, ctry_id_h3, year)
gen byte sample_lag_m1 = !missing(wealth_gini, ca_score_l1, ctry_id_h3, year)
gen byte sample_lag_m2 = !missing(wealth_gini, ca_score_l1, fi_star_l1, fm_star_l1, ctry_id_h3, year)
gen byte sample_lag_m3 = !missing(wealth_gini, ca_score_l1, fi_star_l1, fm_star_l1, lngdp, inflation_rate_l1, trade_gdp_ratio_l1, unemployment_rate_l1, urbanization_rate_l1, compulsory_edu_years_l1, ctry_id_h3, year)

tempfile results
postfile res str24 test str20 model str24 keyvar str90 controls str90 sample_rule double b double se double p str3 stars int obs int countries double r2 str3 country_fe str3 year_fe using `results', replace

capture program drop post_result
program define post_result
    syntax, Test(string) Model(string) Keyvar(name) Controls(string) Samplerule(string)
    local b = _b[`keyvar']
    local se = _se[`keyvar']
    local t = `b' / `se'
    local p = 2*ttail(e(df_r), abs(`t'))
    local stars = cond(`p' < 0.01, "***", cond(`p' < 0.05, "**", cond(`p' < 0.10, "*", "")))
    local obs = e(N)
    local countries = e(N_clust)
    local r2 = e(r2)
    post res ("`test'") ("`model'") ("`keyvar'") ("`controls'") ("`samplerule'") (`b') (`se') (`p') ("`stars'") (`obs') (`countries') (`r2') ("Yes") ("Yes")
end

* Robustness 1: common sample based on the fullest specification.
reg wealth_gini ca_score i.ctry_id_h3 i.year if sample_common, vce(cluster ctry_id_h3)
post_result, test("Common sample") model("(1) FE only") keyvar(ca_score) controls("No FD or macro controls") samplerule("Full-model common sample")

reg wealth_gini ca_score fi_star_l1 fm_star_l1 i.ctry_id_h3 i.year if sample_common, vce(cluster ctry_id_h3)
post_result, test("Common sample") model("(2) + FD controls") keyvar(ca_score) controls("Lagged FI and FM controls") samplerule("Full-model common sample")

reg wealth_gini ca_score fi_star_l1 fm_star_l1 lngdp inflation_rate_l1 trade_gdp_ratio_l1 unemployment_rate_l1 urbanization_rate_l1 compulsory_edu_years_l1 i.ctry_id_h3 i.year if sample_common, vce(cluster ctry_id_h3)
post_result, test("Common sample") model("(3) + Macro controls") keyvar(ca_score) controls("Lagged FI/FM and macro controls") samplerule("Full-model common sample")

* Robustness 2: one-year lagged cryptocurrency adoption score.
reg wealth_gini ca_score_l1 i.ctry_id_h3 i.year if sample_lag_m1, vce(cluster ctry_id_h3)
post_result, test("Lagged CA") model("(1) FE only") keyvar(ca_score_l1) controls("No FD or macro controls") samplerule("Model-specific lagged-CA sample")

reg wealth_gini ca_score_l1 fi_star_l1 fm_star_l1 i.ctry_id_h3 i.year if sample_lag_m2, vce(cluster ctry_id_h3)
post_result, test("Lagged CA") model("(2) + FD controls") keyvar(ca_score_l1) controls("Lagged FI and FM controls") samplerule("Model-specific lagged-CA sample")

reg wealth_gini ca_score_l1 fi_star_l1 fm_star_l1 lngdp inflation_rate_l1 trade_gdp_ratio_l1 unemployment_rate_l1 urbanization_rate_l1 compulsory_edu_years_l1 i.ctry_id_h3 i.year if sample_lag_m3, vce(cluster ctry_id_h3)
post_result, test("Lagged CA") model("(3) + Macro controls") keyvar(ca_score_l1) controls("Lagged FI/FM and macro controls") samplerule("Model-specific lagged-CA sample")

postclose res

use `results', clear
format b se p r2 %9.6f
*/
