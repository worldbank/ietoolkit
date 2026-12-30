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

    * Test basic case of the command iesave
    iesave

    local savefile "`testfldr'/dev-env/iesave_test.dta"

    * Test option dictionary()
    sysuse auto, clear
    iesave "`savefile'", idvars(make) version(15) replace dictionary(md)
    confirm file "`testfldr'/dev-env/iesave_test_dictionary.md"
    iesave "`savefile'", idvars(make) version(15) replace dictionary(csv) userinfo
    confirm file "`testfldr'/dev-env/iesave_test_dictionary.csv"

    * Dictionary already exists and replace is not used
    cap erase "`savefile'"
    cap iesave "`savefile'", idvars(make) version(15) dictionary(md)
    assert _rc == 602

    * Invalid input in dictionary()
    cap iesave "`savefile'", idvars(make) version(15) replace dictionary(txt)
    assert _rc == 198

    // Add more tests here...
