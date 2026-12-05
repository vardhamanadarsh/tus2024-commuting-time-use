/********************************************************************
 PROJECT: THE TIME COST OF WORK
 Commuting and Daily Time Allocation in India (TUS 2024)
********************************************************************/

// version 15.0
// clear all
// set more off
// capture log close _all

*===================================================================*
* 1. PROJECT SETUP: EDIT THESE PATHS
*===================================================================*
local project_dir "Indian Economy 2026 Submission/Term Paper Submission with Data Codes Nov 23/Group 6"
local data_dir "`project_dir'\data"
local output_dir "`project_dir'\output"

* Input datasets.
local person_file "`data_dir'\tus106PER.dta"
local household_file "`data_dir'\tus106HH.dta"

* output location
//
// * dataset location

* Create separate output folders.
capture mkdir "`project_dir'"
capture mkdir "`project_dir'\logs"
capture mkdir "`project_dir'\intermediate"
capture mkdir "`project_dir'\final"
capture mkdir "`project_dir'\tables"
capture mkdir "`project_dir'\graphs"

* Close previously open logs
capture log close _all

log using "`project_dir'\logs\TUS_analysis.log", text replace

*===================================================================*
* 2. LOAD PERSON-LEVEL DATA AND CREATE UNIQUE PERSON ID
*===================================================================*

use "`person_file'", clear

* Create a unique individual identifier (FSU + Sample HH + Person Sl. No.).
egen long person_id = group(FSU_Serial_No Sample_HH_No Person_Serial_No)

*===================================================================*
* 3. CREATE ONE RECORD PER PERSON DEMOGRAPHIC FILE
*===================================================================*

* Demographic and diary day characteristics repeat across activity rows.
* Retain only variables required for sample selection, controls, and survey design.
tempfile person_base diary_aggregated household_data

preserve
collapse (firstnm) FSU_Serial_No Sample_HH_No Person_Serial_No ///
    Gender Age Marital_Status Highest_Education ///
    Principal_Activity_Status Day_of_Week ///
    Sector NSS_Region Stratum Sub_Stratum MULT, by(person_id)

isid person_id
save `person_base', replace
restore

*===================================================================*
* 4. PREPARE THE TIME-USE DIARY
*===================================================================*
destring Activity_Code_3Digit, replace
destring Major_Activity_Flag, replace

* Time_From and Time_To are recorded in 24-hour HH:MM format covering
* 04:00 AM on the previous day to 04:00 AM on the interview day.
gen double start_minutes = clock(Time_From, "hm") / 60000 ///
    if !missing(Time_From)
gen double end_minutes = clock(Time_To, "hm") / 60000 ///
    if !missing(Time_To)

* Calculate slot duration, correcting for midnight crossover (e.g., 22:00-04:00)
* and full 24-hour slots (04:00-04:00, where end_minutes - start_minutes == 0).
gen double duration_min = end_minutes - start_minutes
replace duration_min = duration_min + 1440 ///
    if duration_min <= 0 & !missing(duration_min)

* Set implausible durations to missing.
replace duration_min = . if duration_min <= 0 | duration_min > 1440

* Count activities within each recorded time slot for equal-allocation robustness.
egen long slot_id = group(person_id Time_From Time_To)
bysort slot_id: gen int activities_in_slot = _N

* Official primary allocation: 100% of slot duration to Major Activity (Flag == 1).
gen double major_minutes = duration_min if Major_Activity_Flag == 1
replace major_minutes = 0 if missing(major_minutes)

* Official alternative allocation: divide slot duration equally across all
* activities recorded in the same time slot.
gen double equal_minutes = duration_min / activities_in_slot ///
    if activities_in_slot > 0 & !missing(duration_min)

* Person-level diary completeness checks.
egen double diary_total_major = total(major_minutes), by(person_id)
egen int missing_major_code = total( ///
    Major_Activity_Flag==1 & missing(Activity_Code_3Digit)), by(person_id)
egen int missing_duration_records = total(missing(duration_min)), by(person_id)

*===================================================================*
* 5. CONSTRUCT COMMUTING AND ACTIVITY OUTCOMES (ALL 7 CATEGORIES)
*===================================================================*

* Commuting (ICATUS 182) and employment-related travel (ICATUS 181).
gen double commute_min = 0
replace commute_min = duration_min if ///
    Major_Activity_Flag==1 & Activity_Code_3Digit==182

gen double employment_travel_min = 0
replace employment_travel_min = duration_min if ///
    Major_Activity_Flag==1 & Activity_Code_3Digit==181

* Alternative commuting definitions for robustness checks:
*   (a) Broad work travel (codes 182 + 181)
*   (b) Equal-allocation commuting (code 182)
gen double commute_alt_min = commute_min + employment_travel_min

gen double commute_equal_min = 0
replace commute_equal_min = equal_minutes if Activity_Code_3Digit==182

* Seven non-commuting activity categories,
* each constructed under both Major-Activity and Equal-Allocation rules:

* 1. Sleep (Division 91: codes 911, 912, 913, 919)
gen double sleep_min = 0
replace sleep_min = duration_min if Major_Activity_Flag==1 & ///
    inlist(Activity_Code_3Digit,911,912,913,919)

gen double sleep_equal_min = 0
replace sleep_equal_min = equal_minutes if ///
    inlist(Activity_Code_3Digit,911,912,913,919)

* 2. Personal care (Divisions 92-99: eating, hygiene, self-care, related travel)
gen double personalcare_min = 0
replace personalcare_min = duration_min if Major_Activity_Flag==1 & ///
    (inlist(Activity_Code_3Digit,921,922,931,932,939,941,942,949,950) ///
    | Activity_Code_3Digit==990)

gen double personalcare_equal_min = 0
replace personalcare_equal_min = equal_minutes if ///
    (inlist(Activity_Code_3Digit,921,922,931,932,939,941,942,949,950) ///
    | Activity_Code_3Digit==990)

* 3. Leisure (Major Division 8, including leisure travel 860)
gen double leisure_min = 0
replace leisure_min = duration_min if ///
    Major_Activity_Flag==1 & floor(Activity_Code_3Digit/100)==8

gen double leisure_equal_min = 0
replace leisure_equal_min = equal_minutes if floor(Activity_Code_3Digit/100)==8

* 4. Social activities (Major Division 7, including social/religious travel 750)
gen double social_min = 0
replace social_min = duration_min if ///
    Major_Activity_Flag==1 & floor(Activity_Code_3Digit/100)==7

gen double social_equal_min = 0
replace social_equal_min = equal_minutes if floor(Activity_Code_3Digit/100)==7

* 5. Learning (Major Division 6, including learning travel 640)
gen double learning_min = 0
replace learning_min = duration_min if ///
    Major_Activity_Flag==1 & floor(Activity_Code_3Digit/100)==6

gen double learning_equal_min = 0
replace learning_equal_min = equal_minutes if floor(Activity_Code_3Digit/100)==6

* 6. Unpaid domestic work (Major Division 3, including domestic travel 380)
gen double domestic_min = 0
replace domestic_min = duration_min if ///
    Major_Activity_Flag==1 & floor(Activity_Code_3Digit/100)==3

gen double domestic_equal_min = 0
replace domestic_equal_min = equal_minutes if floor(Activity_Code_3Digit/100)==3

* 7. Unpaid caregiving (Major Division 4, including caregiving travel 441-444)
gen double caregiving_min = 0
replace caregiving_min = duration_min if ///
    Major_Activity_Flag==1 & floor(Activity_Code_3Digit/100)==4

gen double caregiving_equal_min = 0
replace caregiving_equal_min = equal_minutes if floor(Activity_Code_3Digit/100)==4

* Supplementary outcome: Paid employment work (codes 110-142 and 150; excludes 181/182)
gen double paidwork_min = 0
replace paidwork_min = duration_min if Major_Activity_Flag==1 & ///
    (inrange(Activity_Code_3Digit,110,142) | Activity_Code_3Digit==150)

*===================================================================*
* 6. AGGREGATE DIARY RECORDS TO THE INDIVIDUAL LEVEL
*===================================================================*

collapse (sum) commute_min commute_alt_min commute_equal_min ///
    sleep_min sleep_equal_min personalcare_min personalcare_equal_min ///
    leisure_min leisure_equal_min social_min social_equal_min ///
    learning_min learning_equal_min domestic_min domestic_equal_min ///
    caregiving_min caregiving_equal_min paidwork_min ///
    (firstnm) diary_total_major missing_major_code missing_duration_records, ///
    by(person_id)

isid person_id
save `diary_aggregated', replace

*===================================================================*
* 7. MERGE INDIVIDUAL CHARACTERISTICS AND HOUSEHOLD DATA
*===================================================================*

use `diary_aggregated', clear
merge 1:1 person_id using `person_base'
keep if _merge==3
drop _merge

* Load household dataset, verify primary key uniqueness, and keep needed fields.
preserve
use "`household_file'", clear
isid FSU_Serial_No Sample_HH_No
keep FSU_Serial_No Sample_HH_No Household_Size Social_Group Monthly_Exp_E_Total
save `household_data', replace
restore

* Merge household characteristics using official key (FSU_Serial_No + Sample_HH_No).
merge m:1 FSU_Serial_No Sample_HH_No using `household_data'
tabulate _merge
keep if _merge==3
drop _merge

destring NSS_Region, replace
destring Sector, replace
destring Stratum, replace
destring Sub_Stratum, replace
destring Principal_Activity_Status, replace

* Official MPCE = Monthly_Exp_E_Total [A + B + C + (D + E)/12] / Household_Size.
gen double mpce = Monthly_Exp_E_Total / Household_Size ///
    if Household_Size>0 & !missing(Monthly_Exp_E_Total)
gen double ln_mpce = ln(mpce) if mpce>0

* Final sampling weight per official README: MULT / 100.
gen double final_weight = MULT/100
label variable final_weight "Final sampling weight (MULT/100)"

* Survey design identifiers: PSU (FSU), composite Stratum, and State code.
egen long psu_id = group(FSU_Serial_No Sector NSS_Region)
egen long stratum_id = group(Sector NSS_Region Stratum Sub_Stratum)
gen int state_code = floor(NSS_Region/10)

*===================================================================*
* 8. CONSTRUCT ANALYTICAL VARIABLES
*===================================================================*

* Employed by Usual Principal Activity Status (codes 11, 12, 21, 31, 41, 51).
gen byte employed = inlist(Principal_Activity_Status,11,12,21,31,41,51)

* Broad employment type: 1 = Self-employed, 2 = Regular salaried, 3 = Casual.
gen byte employment_type = .
replace employment_type = 1 if inlist(Principal_Activity_Status,11,12,21)
replace employment_type = 2 if Principal_Activity_Status==31
replace employment_type = 3 if inlist(Principal_Activity_Status,41,51)
label define emp_type_lbl 1 "Self-employed" 2 "Regular salaried" 3 "Casual"
label values employment_type emp_type_lbl
label variable employment_type "Broad usual principal employment type"

* Complete diary indicator: major activity minutes sum to 1,440 with no missing codes.
gen byte complete_diary = ///
    (diary_total_major==1440 & missing_major_code==0 & ///
    missing_duration_records==0) if !missing(diary_total_major)

* Explanatory commuting variables (in hours) and age squared.
gen double commute_hr = commute_min/60
gen double commute_alt_hr = commute_alt_min/60
gen double commute_equal_hr = commute_equal_min/60
gen double age_sq = Age^2

label variable commute_min "Daily commuting time, major activity (minutes)"
label variable commute_hr "Daily commuting time, major activity (hours)"
label variable sleep_min "Sleep and related activities (minutes)"
label variable personalcare_min "Personal care (minutes)"
label variable leisure_min "Leisure and culture (minutes)"
label variable social_min "Social and community activities (minutes)"
label variable learning_min "Learning activities (minutes)"
label variable domestic_min "Unpaid domestic services (minutes)"
label variable caregiving_min "Unpaid caregiving (minutes)"
label variable paidwork_min "Paid employment activities (minutes)"
label variable mpce "Monthly per capita consumer expenditure (Rs.)"

*===================================================================*
* 9. SAMPLE SELECTION TABLE
*===================================================================*

tempname samplepost
tempfile sample_selection_tmp
postfile `samplepost' str80 selection_step long observations ///
    using `sample_selection_tmp', replace

count
post `samplepost' ("All individuals in person file (all ages)") (r(N))

keep if inrange(Age,15,59)
count
post `samplepost' ("Working-age population (aged 15-59)") (r(N))

keep if employed==1
count
post `samplepost' ("Employed by usual principal activity status") (r(N))

keep if complete_diary==1
count
post `samplepost' ("Complete 1,440-minute major-activity diary") (r(N))

keep if !missing(final_weight) & final_weight>0
count
post `samplepost' ("Positive non-missing final survey weight") (r(N))

capture confirm string variable Gender
if _rc == 0 {
    keep if inlist(trim(Gender), "1", "2")
}
else {
    keep if inlist(Gender, 1, 2)
}
count
post `samplepost' ("Male and female respondents (Gender codes 1 and 2)") (r(N))

keep if !missing(ln_mpce, Household_Size, state_code, Gender, Sector, ///
    employment_type, Marital_Status, Highest_Education, Social_Group, Day_of_Week)
count
post `samplepost' ("Complete non-missing regression controls (Final sample)") (r(N))

postclose `samplepost'

preserve
use `sample_selection_tmp', clear
export delimited using "`project_dir'\tables\sample_selection.csv", replace
list, noobs
restore

save "`project_dir'\intermediate\TUS_2024_employed_15_59.dta", replace

*===================================================================*
* 10. DECLARE COMPLEX SURVEY DESIGN
*===================================================================*

svyset psu_id [pweight=final_weight], strata(stratum_id) singleunit(centered)
svydescribe

*===================================================================*
* 11. SURVEY-WEIGHTED DESCRIPTIVE STATISTICS
*===================================================================*

* Overall survey weighted means of commuting and daily activity minutes.
svy: mean commute_min sleep_min personalcare_min leisure_min ///
    social_min learning_min domestic_min caregiving_min paidwork_min

destring Gender, replace
label define gender_lbl 1 "Male" 2 "Female"
label values Gender gender_lbl

* Subgroup survey weighted means by gender, sector, and employment type.
svy: mean commute_min sleep_min personalcare_min leisure_min ///
    social_min learning_min domestic_min caregiving_min, over(Gender)

svy: mean commute_min sleep_min personalcare_min leisure_min ///
    social_min learning_min domestic_min caregiving_min, over(Sector)

svy: mean commute_min sleep_min personalcare_min leisure_min ///
    social_min learning_min domestic_min caregiving_min, over(employment_type)

* Daily participation indicators (1 if > 0 minutes recorded).
foreach y in sleep personalcare leisure social learning domestic caregiving {
    gen byte participate_`y' = (`y'_min > 0)
    label variable participate_`y' "Participation in `y'"
}

svy: mean participate_sleep participate_personalcare participate_leisure ///
    participate_social participate_learning participate_domestic ///
    participate_caregiving

* Export weighted descriptive tables by gender, sector, and employment type.
preserve
collapse (mean) commute_min sleep_min personalcare_min leisure_min ///
    social_min learning_min domestic_min caregiving_min ///
    participate_sleep participate_personalcare participate_leisure ///
    participate_social participate_learning participate_domestic ///
    participate_caregiving [pw=final_weight], by(Gender)
export delimited using "`project_dir'\tables\descriptives_by_gender.csv", replace
restore

preserve
collapse (mean) commute_min sleep_min personalcare_min leisure_min ///
    social_min learning_min domestic_min caregiving_min ///
    participate_sleep participate_personalcare participate_leisure ///
    participate_social participate_learning participate_domestic ///
    participate_caregiving [pw=final_weight], by(Sector)
export delimited using "`project_dir'\tables\descriptives_by_sector.csv", replace
restore

preserve
collapse (mean) commute_min sleep_min personalcare_min leisure_min ///
    social_min learning_min domestic_min caregiving_min ///
    participate_sleep participate_personalcare participate_leisure ///
    participate_social participate_learning participate_domestic ///
    participate_caregiving [pw=final_weight], by(employment_type)
export delimited using "`project_dir'\tables\descriptives_by_employment.csv", replace
restore

*===================================================================*
* 12. DESCRIPTIVE GRAPHS
*===================================================================*

graph bar (mean) sleep_min personalcare_min leisure_min social_min ///
    learning_min domestic_min caregiving_min [pw=final_weight], ///
    title("Average daily time allocation") ///
    ytitle("Minutes per day") ///
    legend(rows(2) size(small))
graph export "`project_dir'\graphs\average_time_allocation.png", replace

graph bar (mean) commute_min [pw=final_weight], over(Gender) ///
    title("Average commuting time by gender") ///
    ytitle("Minutes per day")
graph export "`project_dir'\graphs\commute_by_gender.png", replace

graph bar (mean) commute_min [pw=final_weight], over(Sector) ///
    title("Average commuting time: rural and urban") ///
    ytitle("Minutes per day")
graph export "`project_dir'\graphs\commute_by_sector.png", replace

*===================================================================*
* 13. BASELINE SURVEY-WEIGHTED OLS REGRESSIONS (ALL 7 OUTCOMES)
*===================================================================*

* Convert categorical controls to numeric factor variables.
encode Highest_Education, gen(highest_education_num)
encode Social_Group, gen(social_group_num)
encode Day_of_Week, gen(day_of_week_num)

capture confirm string variable Marital_Status
if _rc == 0 {
    encode Marital_Status, gen(marital_status_num)
}
else {
    gen byte marital_status_num = Marital_Status
}

* Control lists (with moderator-excluded variants for interaction models).
local outcomes "sleep personalcare leisure social learning domestic caregiving"
local controls "c.Age c.age_sq i.Gender c.ln_mpce c.Household_Size i.social_group_num i.Sector i.state_code i.day_of_week_num i.highest_education_num i.employment_type i.marital_status_num"
local controls_nogen "c.Age c.age_sq c.ln_mpce c.Household_Size i.social_group_num i.Sector i.state_code i.day_of_week_num i.highest_education_num i.employment_type i.marital_status_num"
local controls_nosec "c.Age c.age_sq i.Gender c.ln_mpce c.Household_Size i.social_group_num i.state_code i.day_of_week_num i.highest_education_num i.employment_type i.marital_status_num"
local controls_nogensec "c.Age c.age_sq c.ln_mpce c.Household_Size i.social_group_num i.state_code i.day_of_week_num i.highest_education_num i.employment_type i.marital_status_num"
local controls_noemp "c.Age c.age_sq i.Gender c.ln_mpce c.Household_Size i.social_group_num i.Sector i.state_code i.day_of_week_num i.highest_education_num i.marital_status_num"

foreach y of local outcomes {
    svy: regress `y'_min c.commute_hr `controls'
    estimates store ols_`y'
}

estimates table ols_sleep ols_personalcare ols_leisure ols_social ///
    ols_learning ols_domestic ols_caregiving, ///
    keep(commute_hr) b(%9.3f) se(%9.3f) stats(N r2)

*===================================================================*
* 14. GENDER HETEROGENEITY (ALL 7 OUTCOMES)
*===================================================================*

foreach y of local outcomes {
    svy: regress `y'_min c.commute_hr##ib1.Gender `controls_nogen'
    estimates store gen_`y'
    margins Gender, dydx(commute_hr)
    if inlist("`y'", "domestic", "caregiving") {
        marginsplot, title("Commuting association with `y' by gender")
        graph export "`project_dir'\graphs\gender_margins_`y'.png", replace
    }
}

*===================================================================*
* 15. RURAL-URBAN HETEROGENEITY (ALL 7 OUTCOMES)
*===================================================================*

foreach y of local outcomes {
    svy: regress `y'_min c.commute_hr##ib1.Sector `controls_nosec'
    estimates store sec_`y'
    margins Sector, dydx(commute_hr)
    if "`y'" == "domestic" {
        marginsplot, title("Commuting association with domestic work by sector")
        graph export "`project_dir'\graphs\sector_margins_domestic.png", replace
    }
}

* Supplementary three-way interaction (Commuting x Gender x Sector) for domestic work.
svy: regress domestic_min c.commute_hr##ib1.Gender##ib1.Sector `controls_nogensec'
estimates store gensec_domestic
margins Gender#Sector, dydx(commute_hr)

*===================================================================*
* 16. EMPLOYMENT-TYPE HETEROGENEITY (ALL 7 OUTCOMES)
*===================================================================*

foreach y of local outcomes {
    svy: regress `y'_min c.commute_hr##ib1.employment_type `controls_noemp'
    estimates store emp_`y'
    margins employment_type, dydx(commute_hr)
    if inlist("`y'", "leisure", "caregiving") {
        marginsplot, title("Commuting association with `y' by employment type")
        graph export "`project_dir'\graphs\employment_margins_`y'.png", replace
    }
}

*===================================================================*
* 17. TWO-PART MODELS FOR ZERO-HEAVY OUTCOMES (>= 20% ZEROS)
*===================================================================*

tempname twopost
tempfile twopart_tmp
postfile `twopost' str24 Activity double zero_share participation_rate ///
    logit_b logit_se logit_ame logit_ame_se conditional_b conditional_se ///
    long logit_N conditional_N using `twopart_tmp', replace

foreach y of local outcomes {

    quietly summarize participate_`y' [aweight = final_weight]
    local participation = r(mean)
    local zero_share = 1 - `participation'

    if `zero_share' >= 0.20 & `participation' > 0 & `participation' < 1 {

        * Part 1: Survey-weighted logit for participation probability + AME.
        quietly svy: logit participate_`y' c.commute_hr `controls'
        estimates store logit_`y'
        local lb = _b[commute_hr]
        local lse = _se[commute_hr]
        local ln = e(N)

        quietly margins, dydx(commute_hr)
        matrix M_ame = r(table)
        local lame = M_ame[1,1]
        local lamese = M_ame[2,1]

        * Part 2: Survey-weighted OLS among participants via subpop().
        quietly svy, subpop(participate_`y'): regress `y'_min c.commute_hr `controls'
        estimates store pos_`y'
        local cb = _b[commute_hr]
        local cse = _se[commute_hr]
        local cn = e(N_sub)

        local activity "`y'"
        if "`y'"=="sleep" local activity "Sleep"
        if "`y'"=="personalcare" local activity "Personal care"
        if "`y'"=="leisure" local activity "Leisure"
        if "`y'"=="social" local activity "Social activities"
        if "`y'"=="learning" local activity "Learning"
        if "`y'"=="domestic" local activity "Domestic work"
        if "`y'"=="caregiving" local activity "Caregiving"

        post `twopost' ("`activity'") (`zero_share') (`participation') ///
            (`lb') (`lse') (`lame') (`lamese') (`cb') (`cse') (`ln') (`cn')
    }
}
postclose `twopost'

*===================================================================*
* 18. ROBUSTNESS CHECKS (ALL 7 OUTCOMES) AND PAID-WORK EXTENSION
*===================================================================*

* A. Alternative commuting definition: commuting + employment travel (182 + 181).
foreach y of local outcomes {
    svy: regress `y'_min c.commute_alt_hr `controls'
    estimates store rob_alt_`y'
}

* B. Alternative treatment of multiple activities (official equal allocation rule).
foreach y of local outcomes {
    svy: regress `y'_equal_min c.commute_equal_hr `controls'
    estimates store rob_eq_`y'
}

* C. Nonlinear (quadratic) specification in commuting duration.
foreach y of local outcomes {
    svy: regress `y'_min c.commute_hr##c.commute_hr `controls'
    estimates store rob_nl_`y'
}

* D. Positive commuting subpopulation (commute_min > 0 via subpop).
foreach y of local outcomes {
    svy, subpop(if commute_min>0): regress `y'_min c.commute_hr `controls'
    estimates store rob_pos_`y'
}

* E. Supplementary outcome: Paid employment work duration.
svy: regress paidwork_min c.commute_hr `controls'
estimates store supp_paidwork

*===================================================================*
* 19. SAVE FINAL ANALYTICAL DATASET
*===================================================================*

compress
save "`project_dir'\final\TUS_2024_final_analytical_sample.dta", replace

*===================================================================*
* 20. EXPORT CLEAN REGRESSION TABLES TO EXCEL AND CSV (ALL 7 OUTCOMES)
*===================================================================*

*------------------------------*
* 20A. BASELINE OLS TABLE
*------------------------------*
tempname prbase
tempfile base_tmp
postfile `prbase' str24 Activity str32 Coefficient_SE ///
    double coefficient standard_error p_value long N ///
    using `base_tmp', replace

foreach y of local outcomes {
    quietly estimates restore ols_`y'
    local b = _b[commute_hr]
    local se = _se[commute_hr]
    quietly test commute_hr
    local p = r(p)
    local n = e(N)
    local activity "`y'"
    if "`y'"=="sleep" local activity "Sleep"
    if "`y'"=="personalcare" local activity "Personal care"
    if "`y'"=="leisure" local activity "Leisure"
    if "`y'"=="social" local activity "Social activities"
    if "`y'"=="learning" local activity "Learning"
    if "`y'"=="domestic" local activity "Domestic work"
    if "`y'"=="caregiving" local activity "Caregiving"
    local shown = string(`b',"%9.3f") + " (" + string(`se',"%6.3f") + ")"
    post `prbase' ("`activity'") ("`shown'") (`b') (`se') (`p') (`n')
}
postclose `prbase'

preserve
use `base_tmp', clear
keep Activity Coefficient_SE p_value N
export excel using "`project_dir'\tables\TUS_2024_Regression_Tables.xlsx", ///
    sheet("Baseline OLS") firstrow(variables) replace
export delimited using "`project_dir'\tables\table_baseline_ols.csv", replace
restore

*------------------------------*
* 20B. GENDER AND RURAL URBAN SUBGROUP TABLE (ALL 7 OUTCOMES)
*------------------------------*
tempname prhet
tempfile het_tmp
postfile `prhet' byte act_id str24 Activity byte group_id str12 subgroup ///
    double coefficient standard_error p_value long N ///
    using `het_tmp', replace

local aid = 0
foreach y of local outcomes {
    local aid = `aid' + 1
    local activity "`y'"
    if "`y'"=="sleep" local activity "Sleep"
    if "`y'"=="personalcare" local activity "Personal care"
    if "`y'"=="leisure" local activity "Leisure"
    if "`y'"=="social" local activity "Social activities"
    if "`y'"=="learning" local activity "Learning"
    if "`y'"=="domestic" local activity "Domestic work"
    if "`y'"=="caregiving" local activity "Caregiving"

    foreach g in 1 2 {
        quietly svy, subpop(if Gender==`g'): regress `y'_min c.commute_hr `controls_nogen'
        local b = _b[commute_hr]
        local se = _se[commute_hr]
        quietly test commute_hr
        local p = r(p)
        local n = e(N_sub)
        if `g'==1 local subgroup "Men"
        if `g'==2 local subgroup "Women"
        post `prhet' (`aid') ("`activity'") (`g') ("`subgroup'") (`b') (`se') (`p') (`n')
    }

    foreach g in 1 2 {
        quietly svy, subpop(if Sector==`g'): regress `y'_min c.commute_hr `controls_nosec'
        local b = _b[commute_hr]
        local se = _se[commute_hr]
        quietly test commute_hr
        local p = r(p)
        local n = e(N_sub)
        if `g'==1 local subgroup "Rural"
        if `g'==2 local subgroup "Urban"
        local gid = `g' + 2
        post `prhet' (`aid') ("`activity'") (`gid') ("`subgroup'") (`b') (`se') (`p') (`n')
    }
}
postclose `prhet'

preserve
use `het_tmp', clear
gen str32 estimate_se = string(coefficient,"%9.3f") + ///
    " (" + string(standard_error,"%6.3f") + ")"
keep act_id Activity subgroup estimate_se
reshape wide estimate_se, i(act_id Activity) j(subgroup) string
sort act_id
keep Activity estimate_seMen estimate_seWomen estimate_seRural estimate_seUrban
rename estimate_seMen Men
rename estimate_seWomen Women
rename estimate_seRural Rural
rename estimate_seUrban Urban
export excel using "`project_dir'\tables\TUS_2024_Regression_Tables.xlsx", ///
    sheet("Heterogeneity") firstrow(variables) sheetreplace
export delimited using "`project_dir'\tables\table_heterogeneity.csv", replace
restore

*------------------------------*
* 20C. EMPLOYMENT TYPE SUBGROUP TABLE (ALL 7 OUTCOMES)
*------------------------------*
tempname premp
tempfile emp_tmp
postfile `premp' byte act_id str24 Activity byte group_id str24 subgroup ///
    double coefficient standard_error p_value long N ///
    using `emp_tmp', replace

local aid = 0
foreach y of local outcomes {
    local aid = `aid' + 1
    local activity "`y'"
    if "`y'"=="sleep" local activity "Sleep"
    if "`y'"=="personalcare" local activity "Personal care"
    if "`y'"=="leisure" local activity "Leisure"
    if "`y'"=="social" local activity "Social activities"
    if "`y'"=="learning" local activity "Learning"
    if "`y'"=="domestic" local activity "Domestic work"
    if "`y'"=="caregiving" local activity "Caregiving"

    forvalues g=1/3 {
        quietly svy, subpop(if employment_type==`g'): regress `y'_min c.commute_hr `controls_noemp'
        local b = _b[commute_hr]
        local se = _se[commute_hr]
        quietly test commute_hr
        local p = r(p)
        local n = e(N_sub)
        if `g'==1 local subgroup "Self-employed"
        if `g'==2 local subgroup "Regular salaried"
        if `g'==3 local subgroup "Casual"
        post `premp' (`aid') ("`activity'") (`g') ("`subgroup'") (`b') (`se') (`p') (`n')
    }
}
postclose `premp'

preserve
use `emp_tmp', clear
gen str32 estimate_se = string(coefficient,"%9.3f") + ///
    " (" + string(standard_error,"%6.3f") + ")"
keep act_id Activity group_id estimate_se
reshape wide estimate_se, i(act_id Activity) j(group_id)
sort act_id
keep Activity estimate_se1 estimate_se2 estimate_se3
rename estimate_se1 Self_employed
rename estimate_se2 Regular_salaried
rename estimate_se3 Casual
export excel using "`project_dir'\tables\TUS_2024_Regression_Tables.xlsx", ///
    sheet("Employment type") firstrow(variables) sheetreplace
export delimited using "`project_dir'\tables\table_employment_heterogeneity.csv", replace
restore

*------------------------------*
* 20D. ROBUSTNESS CHECKS TABLE (ALL 7 OUTCOMES)
*------------------------------*
tempname prob
tempfile rob_tmp
postfile `prob' byte specification_id byte activity_id str32 Specification ///
    str24 Activity double coefficient standard_error p_value long N ///
    using `rob_tmp', replace

local aid = 0
foreach y of local outcomes {
    local aid = `aid' + 1
    local activity "`y'"
    if "`y'"=="sleep" local activity "Sleep"
    if "`y'"=="personalcare" local activity "Personal care"
    if "`y'"=="leisure" local activity "Leisure"
    if "`y'"=="social" local activity "Social activities"
    if "`y'"=="learning" local activity "Learning"
    if "`y'"=="domestic" local activity "Domestic work"
    if "`y'"=="caregiving" local activity "Caregiving"

    quietly estimates restore ols_`y'
    quietly test commute_hr
    post `prob' (1) (`aid') ("Baseline") ("`activity'") ///
        (_b[commute_hr]) (_se[commute_hr]) (r(p)) (e(N))

    quietly estimates restore rob_alt_`y'
    quietly test commute_alt_hr
    post `prob' (2) (`aid') ("Alternative commute (182+181)") ("`activity'") ///
        (_b[commute_alt_hr]) (_se[commute_alt_hr]) (r(p)) (e(N))

    quietly estimates restore rob_eq_`y'
    quietly test commute_equal_hr
    post `prob' (3) (`aid') ("Equal allocation") ("`activity'") ///
        (_b[commute_equal_hr]) (_se[commute_equal_hr]) (r(p)) (e(N))

    quietly estimates restore rob_pos_`y'
    quietly test commute_hr
    post `prob' (4) (`aid') ("Positive commuters only") ("`activity'") ///
        (_b[commute_hr]) (_se[commute_hr]) (r(p)) (e(N_sub))
}
postclose `prob'

preserve
use `rob_tmp', clear
gen str32 estimate_se = string(coefficient,"%9.3f") + ///
    " (" + string(standard_error,"%6.3f") + ")"
keep specification_id Specification activity_id estimate_se
reshape wide estimate_se, i(specification_id Specification) j(activity_id)
sort specification_id
keep Specification estimate_se1 estimate_se2 estimate_se3 estimate_se4 ///
    estimate_se5 estimate_se6 estimate_se7
rename estimate_se1 Sleep
rename estimate_se2 Personal_care
rename estimate_se3 Leisure
rename estimate_se4 Social_activities
rename estimate_se5 Learning
rename estimate_se6 Domestic_work
rename estimate_se7 Caregiving
export excel using "`project_dir'\tables\TUS_2024_Regression_Tables.xlsx", ///
    sheet("Robustness") firstrow(variables) sheetreplace
export delimited using "`project_dir'\tables\table_robustness.csv", replace
restore

*------------------------------*
* 20E. NONLINEAR SPECIFICATION TABLE (ALL 7 OUTCOMES)
*------------------------------*
tempname prnonlin
tempfile nonlin_tmp
postfile `prnonlin' str24 Activity double linear_b linear_se quadratic_b ///
    quadratic_se quadratic_p long N using `nonlin_tmp', replace

foreach y of local outcomes {
    local activity "`y'"
    if "`y'"=="sleep" local activity "Sleep"
    if "`y'"=="personalcare" local activity "Personal care"
    if "`y'"=="leisure" local activity "Leisure"
    if "`y'"=="social" local activity "Social activities"
    if "`y'"=="learning" local activity "Learning"
    if "`y'"=="domestic" local activity "Domestic work"
    if "`y'"=="caregiving" local activity "Caregiving"
    quietly estimates restore rob_nl_`y'
    quietly test c.commute_hr#c.commute_hr
    post `prnonlin' ("`activity'") (_b[commute_hr]) (_se[commute_hr]) ///
        (_b[c.commute_hr#c.commute_hr]) (_se[c.commute_hr#c.commute_hr]) ///
        (r(p)) (e(N))
}
postclose `prnonlin'

preserve
use `nonlin_tmp', clear
gen str32 Linear_commute = string(linear_b,"%9.3f") + ///
    " (" + string(linear_se,"%6.3f") + ")"
gen str32 Squared_commute = string(quadratic_b,"%9.3f") + ///
    " (" + string(quadratic_se,"%6.3f") + ")"
keep Activity Linear_commute Squared_commute quadratic_p N
export excel using "`project_dir'\tables\TUS_2024_Regression_Tables.xlsx", ///
    sheet("Nonlinear") firstrow(variables) sheetreplace
export delimited using "`project_dir'\tables\table_nonlinear.csv", replace
restore

*------------------------------*
* 20F. TWO PART MODEL TABLE
*------------------------------*
preserve
use `twopart_tmp', clear
gen str32 Participation_Logit = string(logit_b,"%9.3f") + ///
    " (" + string(logit_se,"%6.3f") + ")"
gen str32 Participation_AME = string(logit_ame,"%9.4f") + ///
    " (" + string(logit_ame_se,"%6.4f") + ")"
gen str32 Conditional_OLS = string(conditional_b,"%9.3f") + ///
    " (" + string(conditional_se,"%6.3f") + ")"
gen Zero_share_percent = 100*zero_share
gen Participation_percent = 100*participation_rate
format Zero_share_percent Participation_percent %6.1f
keep Activity Zero_share_percent Participation_percent ///
    Participation_Logit Participation_AME Conditional_OLS logit_N conditional_N
export excel using "`project_dir'\tables\TUS_2024_Regression_Tables.xlsx", ///
    sheet("Two-part models") firstrow(variables) sheetreplace
export delimited using "`project_dir'\tables\table_twopart.csv", replace
restore

display "Analysis completed successfully."
log close
/********************************************************************
 END OF DO FILE
********************************************************************/
