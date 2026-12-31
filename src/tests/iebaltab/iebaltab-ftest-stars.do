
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

    * Tests that stars are added to pairwise tests and to the ftest F-statistic, but not
    * when these display p-values, nor to feqtest, as stars and p-values are redundant

    sysuse auto, clear

    tempfile out

    * Test that a file has a given number of variable rows with stars, with one starred
    * value in each, and a given number of starred values in the ftest row (. if the
    * table has no such row). The table note is skipped as it lists the star levels
    cap program drop assert_stars
    program define   assert_stars
        args file var_rows ftest_stars
        tempname fh
        local n_var_rows 0
        local n_ftest    .
        file open `fh' using "`file'", read text
        file read `fh' line
        while r(eof) == 0 {
            if !strpos(`"`macval(line)'"', "Significance:") {
                local no_stars : subinstr local line "***" "", all count(local n_stars)
                if strpos(`"`macval(line)'"', "F-test of joint significance") {
                    local n_ftest `n_stars'
                }
                else if `n_stars' > 0 {
                    assert `n_stars' == 1
                    local ++n_var_rows
                }
            }
            file read `fh' line
        }
        file close `fh'
        assert `n_var_rows' == `var_rows'
        assert `n_ftest'    == `ftest_stars'
    end

    * All tests are highly significant when comparing foreign and domestic cars
    foreach onerow in "" "onerow" {

        * The ftest F-statistic has stars, the ftest p-value does not. Only one value
        * has stars in each variable row, the pairwise test, so feqtest has none
        foreach fstat in f p {
            iebaltab weight mpg, groupvar(foreign) ftest feqtest `onerow' ///
                stats(f(`fstat')) savetex("`out'.tex") savecsv("`out'.csv") replace
            assert_stars "`out'.tex" 2 `= "`fstat'" == "f"'
            assert_stars "`out'.csv" 2 `= "`fstat'" == "f"'
            assert strpos(fileread("`out'.tex"), "Significance:")
        }

        * No stars without pairwise tests, so the note does not mention them
        iebaltab weight mpg, groupvar(foreign) feqtest `onerow' stats(pair(none)) ///
            savetex("`out'.tex") savecsv("`out'.csv") replace
        assert_stars "`out'.tex" 0 .
        assert_stars "`out'.csv" 0 .
        assert !strpos(fileread("`out'.tex"), "Significance:")
    }

    * Pairwise p-values have no stars, all other pairwise statistics do
    foreach pstat in diff beta t nrmd nrmb se sd p {
        iebaltab weight mpg, groupvar(foreign) stats(pair(`pstat')) ///
            savetex("`out'.tex") savecsv("`out'.csv") replace
        local rows = cond("`pstat'" == "p", 0, 2)
        assert_stars "`out'.tex" `rows' .
        assert_stars "`out'.csv" `rows' .
        assert (strpos(fileread("`out'.tex"), "Significance:") > 0) == (`rows' > 0)
    }

    * With pairwise p-values, the note explains stars only if the ftest F-statistic is used
    foreach fstat in f p {
        iebaltab weight mpg, groupvar(foreign) ftest feqtest ///
            stats(pair(p) f(`fstat')) savetex("`out'.tex") savecsv("`out'.csv") replace
        local fstars = "`fstat'" == "f"
        assert_stars "`out'.tex" 0 `fstars'
        assert_stars "`out'.csv" 0 `fstars'
        assert (strpos(fileread("`out'.tex"), "Significance:") > 0) == `fstars'
    }
