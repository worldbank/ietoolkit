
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

    * Tests that the option nostars removes all stars from the table

    sysuse auto, clear

    tempfile out

    * Test if a file has any stars used for significance. The comments and the note with
    * the command as specified by the user do not include any stars
    cap program drop assert_has_stars
    program define   assert_has_stars
        args file has_stars
        assert (strpos(fileread("`file'"), "***") > 0) == `has_stars'
    end

    * All tests are highly significant when comparing foreign and domestic cars
    iebaltab weight mpg, groupvar(foreign) ftest feqtest ///
        savetex("`out'.tex") savecsv("`out'.csv") replace
    assert_has_stars "`out'.tex" 1
    assert_has_stars "`out'.csv" 1

    * No stars in the table or in the note with nostars, its abbreviation, or its
    * deprecated name starsnoadd
    foreach nostars in nostars nostar starsnoadd {
        iebaltab weight mpg, groupvar(foreign) ftest feqtest `nostars' ///
            savetex("`out'.tex") savecsv("`out'.csv") replace
        assert_has_stars "`out'.tex" 0
        assert_has_stars "`out'.csv" 0
        assert !strpos(fileread("`out'.tex"), "Significance:")
    }
