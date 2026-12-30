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
    local testfldr "${adwn_clone}/src/tests"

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

    * Tests that the LaTeX note row spans all columns of the table

    sysuse auto, clear
    gen byte arm = mod(_n, 3)

    tempfile out

    * Test that the note row in a file spans a given number of columns
    cap program drop assert_note_span
    program define   assert_note_span
        args file span
        tempname fh
        local n 0
        file open `fh' using "`file'", read text
        file read `fh' line
        while r(eof) == 0 {
            if strpos(`"`macval(line)'"', "\multicolumn{`span'}{@{} p{") local ++n
            file read `fh' line
        }
        file close `fh'
        assert `n' == 1
    end

    * Three groups and three pairs. Each has two columns, or one column with onerow

    iebaltab price mpg, groupvar(arm) savetex("`out'.tex") replace
    assert_note_span "`out'.tex" 13

    iebaltab price mpg, groupvar(arm) feqtest savetex("`out'.tex") replace
    assert_note_span "`out'.tex" 15

    iebaltab price mpg, groupvar(arm) feqtest onerow savetex("`out'.tex") replace
    assert_note_span "`out'.tex" 8
