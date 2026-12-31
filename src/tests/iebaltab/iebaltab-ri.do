    * This test file use utilities from the repkit package - https://github.com/worldbank/repkit
    * Test if package is installed, otherwise throw error telling user to install repkit
    cap which repkit
    if _rc == 111 {
        di as error "{pstd}You need to have {cmd:repkit} installed to run this reproducibility package. Click {stata ssc install repkit, replace} to do so.{p_end}"
    }

    ************************
    * Set up root paths (if not already set), and set up dev environment

    * Always important to version control built-in Stata functions
    version 14.1

    * Use reproot to manage root path
    reproot, project("ietoolkit") roots("clone") prefix("ietoolkit_")

    * Use locals for all non-root paths
    local testfldr "${ietoolkit_clone}/src/tests"

    * Use the /dev-env folder as a dev environment
    cap mkdir    "`testfldr'/dev-env"
    repado using "`testfldr'/dev-env"

    * Make sure repkit is installed also in the dev environment
    cap which repkit
    if _rc == 111 ssc install repkit

    * Make sure the version of ietoolkit in the dev environment us up to date with all edits.
    cap net uninstall ietoolkit
    net install ietoolkit, from("${ietoolkit_clone}/src") replace

    ************************
    * Run tests

    * Tests for option ri() - randomization inference

    ************
    * Set up data: 3 arms assigned by village within 4 strata

    clear
    set seed 20261230
    set obs 48
    gen village  = _n
    gen district = mod(_n, 4) + 1
    gen u = runiform()
    bysort district (u) : gen treat = mod(_n, 3)
    gen village_effect = rnormal()
    expand 5
    gen x1 = village_effect + rnormal()
    gen x2 = rnormal() + treat
    gen x3 = rnormal() + district
    replace x3 = . in 1/7
    gen w  = 1 + runiform()
    drop u village_effect
    tempfile data
    save    `data'

    ************
    * All tests get a p-value, and all other results are the same as without ri()

    local opts groupvar(treat) ftest feqtest vce(cluster village) fixedeffect(district) browse replace

    iebaltab x1 x2 x3, `opts'
    mat rmat0 = r(iebtab_rmat)
    mat fmat0 = r(iebtab_fmat)
    assert missing("`r(ri_reps)'")

    use `data', clear
    iebaltab x1 x2 x3, `opts' ri(reps(50) strata(district) cluster(village) seed(4821))
    mat rmat1 = r(iebtab_rmat)
    mat fmat1 = r(iebtab_fmat)
    assert r(ri_reps) == 50 & r(ri_minreps) == 50

    foreach m in rmat fmat {
        local cnames : colnames `m'1
        forvalues row = 1/`= rowsof(`m'1)' {
            forvalues col = 1/`= colsof(`m'1)' {
                local cname : word `col' of `cnames'
                if regexm("`cname'", "rip") {
                    assert `m'0[`row',`col'] == .r
                    assert inrange(`m'1[`row',`col'], 1/51 - 1e-12, 1)
                }
                * Clustered regressions vary by rounding error between identical runs
                else assert reldif(`m'0[`row',`col'], `m'1[`row',`col']) < 1e-12
            }
        }
    }

    ************
    * Same seed gives same results, set in ri() or before the command

    use `data', clear
    iebaltab x1 x2 x3, `opts' ri(reps(50) strata(district) cluster(village) seed(4821))
    mat rmat2 = r(iebtab_rmat)
    assert mreldif(rmat1, rmat2) < 1e-12

    use `data', clear
    set seed 4821
    iebaltab x1 x2 x3, `opts' ri(reps(50) strata(district) cluster(village))
    mat rmat2 = r(iebtab_rmat)
    assert mreldif(rmat1, rmat2) < 1e-12

    ************
    * Small sample where the exact p-value is known. The difference is the largest
    * possible in 2 out of the 20 possible assignments, so the p-value is .1

    clear
    set obs 6
    gen treat = _n > 3
    gen x     = _n
    iebaltab x, groupvar(treat) ftest feqtest browse ri(reps(4000) seed(1))
    mat rmat = r(iebtab_rmat)
    mat fmat = r(iebtab_fmat)
    assert abs(rmat[1,colnumb(rmat,"rip_0_1")]  - .1) < .02
    * With two groups, all three tests are equivalent
    assert rmat[1,colnumb(rmat,"feqrip")]   == rmat[1,colnumb(rmat,"rip_0_1")]
    assert fmat[1,colnumb(fmat,"frip_0_1")] == rmat[1,colnumb(rmat,"rip_0_1")]

    ************
    * Tests that were not possible keep the missing value explaining why

    use `data', clear
    gen constant = 1
    iebaltab x1 constant, groupvar(treat) ftest browse ri(reps(5) seed(1))
    mat rmat = r(iebtab_rmat)
    mat fmat = r(iebtab_fmat)
    assert !missing(rmat[1,colnumb(rmat,"rip_0_1")])
    assert rmat[2,colnumb(rmat,"rip_0_1")]  == .n
    assert rmat[1,colnumb(rmat,"feqrip")]   == .f
    assert fmat[1,colnumb(fmat,"frip_0_1")] == .o

    ************
    * Works with string group variables, string design variables, control(),
    * weights, covariates, factor variables, if and all exports

    use `data', clear
    gen dist_str  = "d" + string(district)
    local out "`testfldr'/dev-env/iebaltab_ri"
    iebaltab x1 x2 [pw = w] if district < 4, groupvar(treat) ftest feqtest   ///
        covariates(x3 i.district) vce(robust) control(2) total                     ///
        stats(pair(rip) f(rip) feq(rip))                                           ///
        ri(reps(20) strata(dist_str) cluster(village) seed(1))                     ///
        savetex("`out'.tex") savecsv("`out'.csv") savexlsx("`out'.xlsx") replace
    assert r(ri_minreps) == 20

    use `data', clear
    gen treat_str = "arm " + string(treat)
    iebaltab x1, groupvar(treat_str) browse ri(reps(5) cluster(village))
    assert r(ri_minreps) == 5

    ************
    * Data in memory is not changed when not using browse

    use `data', clear
    iebaltab x1, groupvar(treat) ri(reps(5)) savecsv("`out'.csv") replace
    cf _all using `data'

    ************
    * Invalid input

    use `data', clear
    gen     bad_strata = district
    replace bad_strata = district + 1 in 1
    gen     bad_missing = village
    replace bad_missing = . in 1
    gen     same = treat

    cap iebaltab x1, groupvar(treat) browse ri(reps(0))
    assert _rc == 198
    cap iebaltab x1, groupvar(treat) browse ri(foo(5))
    assert _rc == 198
    cap iebaltab x1, groupvar(treat) browse ri(reps(5)) vce(bootstrap)
    assert _rc == 198
    cap iebaltab x1, groupvar(treat) browse stats(pair(rip))
    assert _rc == 198
    cap iebaltab x1, groupvar(treat) browse ri(cluster(not_a_var))
    assert _rc == 111
    cap iebaltab x1, groupvar(treat) browse ri(cluster(bad_missing))
    assert _rc == 459
    cap iebaltab x1, groupvar(treat) browse ri(cluster(district))
    assert _rc == 459
    cap iebaltab x1, groupvar(treat) browse ri(strata(bad_strata) cluster(village))
    assert _rc == 459
    cap iebaltab x1, groupvar(treat) browse ri(strata(same))
    assert _rc == 459

    ************************
    * Assignments loaded from file

    ************
    * All 20 possible assignments of 3 out of 6 units, apart from the actual one.
    * The p-value is then exact, 2/20

    clear
    set obs 64
    gen draw = _n - 1
    expand 6
    bysort draw : gen id = _n
    gen assign = mod(floor(draw / 2^(id - 1)), 2)
    bysort draw : egen treated = total(assign)
    keep if treated == 3
    * The actual assignment is that units 4, 5 and 6 are treated
    drop if draw == 56
    drop treated
    tempfile draws_all
    save    `draws_all'

    clear
    set obs 6
    gen id    = _n
    gen treat = _n > 3
    gen x     = _n
    tempfile small
    save    `small'

    iebaltab x, groupvar(treat) ftest feqtest browse ri(using("`draws_all'") id(id) draw(draw) assignment(assign))
    mat rmat = r(iebtab_rmat)
    mat fmat = r(iebtab_fmat)
    assert r(ri_reps) == 19
    assert reldif(rmat[1,colnumb(rmat,"rip_0_1")],  .1) < 1e-12
    assert reldif(rmat[1,colnumb(rmat,"feqrip")],   .1) < 1e-12
    assert reldif(fmat[1,colnumb(fmat,"frip_0_1")], .1) < 1e-12

    ************
    * Set up a design where the number of treated units varies: strata of different
    * sizes and with different probabilities, clusters of different sizes, and
    * units in the randomization that are not in the data

    clear
    set seed 20261231
    set obs 40
    gen village  = _n
    gen district = 1 + (_n > 5) + (_n > 15)
    gen prob     = .3 + .2 * (district == 2) + .4 * (district == 3)
    gen treat    = runiform() < prob
    tempfile villages
    save    `villages'

    expand 60
    bysort village : gen round = _n
    gen     sim   = runiform() < prob
    gen     extra = "not used"
    keep    village round sim extra
    tempfile draws
    save    `draws'

    use `villages', clear
    drop if inlist(village, 7, 21)
    gen village_effect = rnormal()
    expand 1 + ceil(6 * runiform())
    gen x1 = village_effect + rnormal() + district
    gen x2 = rnormal() + .5 * treat
    tempfile data2
    save    `data2'

    local opts groupvar(treat) ftest feqtest vce(cluster village) fixedeffect(district) browse
    local file using("`draws'") id(village) draw(round) assignment(sim)

    ************
    * Same p-value as when merging and calculating each statistic manually

    iebaltab x1 x2, `opts' ri(`file')
    mat rmat1 = r(iebtab_rmat)
    mat fmat1 = r(iebtab_fmat)
    assert r(ri_reps) == 60 & r(ri_minreps) == 60

    foreach test in x1 x2 f {
        use `data2', clear
        if "`test'" == "f" {
            reg treat x1 x2 i.district, vce(cluster village)
            testparm x1 x2
            local actual = r(F)
        }
        else {
            reg `test' treat i.district, vce(cluster village)
            local actual = abs(_b[treat] / _se[treat])
        }
        local extreme 0
        forvalues i = 1/60 {
            use `draws' if round == `i', clear
            merge 1:m village using `data2', keep(match) nogen
            if "`test'" == "f" {
                reg sim x1 x2 i.district, vce(cluster village)
                testparm x1 x2
                local stat = r(F)
            }
            else {
                reg `test' sim i.district, vce(cluster village)
                local stat = abs(_b[sim] / _se[sim])
            }
            if `stat' >= `actual' local ++extreme
        }
        local p_`test' = (1 + `extreme') / 61
    }
    assert reldif(rmat1[1,colnumb(rmat1,"rip_0_1")],  `p_x1') < 1e-12
    assert reldif(rmat1[2,colnumb(rmat1,"rip_0_1")],  `p_x2') < 1e-12
    assert reldif(fmat1[1,colnumb(fmat1,"frip_0_1")], `p_f')  < 1e-12

    ************
    * Same results with string variables and more than one id variable, when the
    * actual groups are included in the file, and data in memory is not changed

    use `draws', clear
    merge m:1 village using `villages', assert(match) nogen
    gen village_str = "v" + string(village)
    gen treat_str   = cond(treat, "treated", "control")
    gen sim_str     = cond(sim,   "treated", "control")
    gen round_str   = "r" + string(round)
    tempfile draws_str
    save    `draws_str'

    use `data2', clear
    gen village_str = "v" + string(village)
    gen treat_str   = cond(treat, "treated", "control")
    tempfile data_str
    save    `data_str'
    iebaltab x1 x2, groupvar(treat_str) ftest feqtest vce(cluster village) fixedeffect(district)  ///
        ri(using("`draws_str'") id(district village_str) draw(round_str) assignment(sim_str))         ///
        savecsv("`testfldr'/dev-env/iebaltab_ri.csv") replace
    mat rmat2 = r(iebtab_rmat)
    mat fmat2 = r(iebtab_fmat)
    assert reldif(rmat2[1,colnumb(rmat2,"rip_1_2")],  `p_x1') < 1e-12
    assert reldif(rmat2[2,colnumb(rmat2,"rip_1_2")],  `p_x2') < 1e-12
    assert reldif(fmat2[1,colnumb(fmat2,"frip_1_2")], `p_f')  < 1e-12
    cf _all using `data_str'

    * The assignment variable may have the same name as the group variable
    use `draws', clear
    rename sim treat
    tempfile draws_same
    save    `draws_same'
    use `data2', clear
    iebaltab x1 x2, `opts' ri(using("`draws_same'") id(village) draw(round) assignment(treat))
    mat rmat2 = r(iebtab_rmat)
    assert mreldif(rmat1, rmat2) < 1e-12

    ************
    * Invalid files. Each file is made from the valid file

    local i 0
    foreach edit in "drop if village == 1" "drop if village == 1 & round == 3"         ///
                    "expand 2 in 1" "replace sim = 5 in 1" "replace sim = . in 1"       ///
                    "replace round = . in 1" "gen treat = 1" {
        use `draws', clear
        sort village round
        `edit'
        tempfile bad`++i'
        save    `bad`i''
        use `data2', clear
        cap iebaltab x1 x2, `opts' ri(using("`bad`i''") id(village) draw(round) assignment(sim))
        assert _rc == 459
    }

    * Invalid input
    use `data_str', clear
    gen village_missing = village if _n > 1
    foreach input in `"using("`draws'")"'                                               ///
                     `"id(village) draw(round) assignment(sim)"'                        ///
                     `"`file' reps(10)"' `"`file' strata(district)"' `"`file' seed(1)"' ///
                     `"using("`draws'") id(village) draw(sim) assignment(sim)"' {
        cap iebaltab x1, groupvar(treat) browse ri(`input')
        assert _rc == 198
    }
    cap iebaltab x1, groupvar(treat) browse ri(using("not_a_file.dta") id(village) draw(round) assignment(sim))
    assert _rc == 601
    cap iebaltab x1, groupvar(treat) browse ri(using("`draws'") id(village) draw(nope) assignment(sim))
    assert _rc == 111
    cap iebaltab x1, groupvar(treat) browse ri(using("`draws'") id(village_str) draw(round) assignment(sim))
    assert _rc == 111
    cap iebaltab x1, groupvar(treat_str) browse ri(using("`draws'") id(village) draw(round) assignment(sim))
    assert _rc == 106
    cap iebaltab x1, groupvar(treat) browse ri(using("`draws_str'") id(village_missing) draw(round) assignment(sim))
    assert _rc == 459
    cap iebaltab x1, groupvar(treat) browse ri(using("`draws_str'") id(district) draw(round) assignment(sim))
    assert _rc == 459
    cap iebaltab x1, groupvar(treat) browse vce(bootstrap) ri(`file')
    assert _rc == 198
