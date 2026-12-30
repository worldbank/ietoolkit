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

    * Tests for LaTeX format: savetex() suboptions booktabs and threeparttable

    sysuse auto, clear
    gen byte arm = mod(_n, 3)

    tempfile out
    local balvars price mpg weight

    * Count the lines in a file that contain a string
    cap program drop count_in_file
    program define   count_in_file, rclass
        args file string
        tempname fh
        local n 0
        file open `fh' using "`file'", read text
        file read `fh' line
        while r(eof) == 0 {
            if strpos(`"`macval(line)'"', "`string'") local ++n
            file read `fh' line
        }
        file close `fh'
        return local n `n'
    end

    ************
    * Default output only uses \hline

    iebaltab `balvars', groupvar(arm) ftest savetex("`out'.tex") replace
    foreach rule in toprule midrule bottomrule addlinespace {
        count_in_file "`out'.tex" "`rule'"
        assert `r(n)' == 0
    }
    count_in_file "`out'.tex" "\hline"
    assert `r(n)' == 4

    ************
    * booktabs replaces all \hline: one \midrule each for titles, ftest and onerow,
    * and one \addlinespace between each balance variable and one before the note

    iebaltab `balvars', groupvar(arm) ftest feqtest onerow total ///
        texdocument savetex("`out'.tex", booktabs) replace
    foreach test in "\hline 0" "\toprule 1" "\midrule 3" "\bottomrule 1" ///
                    "\addlinespace 3" "\usepackage{booktabs} 1" {
        gettoken string expected : test
        count_in_file "`out'.tex" "`string'"
        assert `r(n)' == `expected'
    }

    ************
    * File names without quotes, without extension, or with a comma in quotes

    iebaltab `balvars', groupvar(arm) savetex(`out'.tex, booktabs) replace
    count_in_file "`out'.tex" "\toprule"
    assert `r(n)' == 1

    iebaltab `balvars', groupvar(arm) savetex(`out'.tex) replace
    count_in_file "`out'.tex" "\toprule"
    assert `r(n)' == 0

    * Temporary file names include a dot, so replace it to get a name without extension
    local noext = subinstr("`out'", ".", "_", .)
    iebaltab `balvars', groupvar(arm) savetex("`noext'" , booktabs) replace
    count_in_file "`noext'.tex" "\toprule"
    assert `r(n)' == 1
    erase "`noext'.tex"

    foreach subopt in "" ", booktabs" {
        iebaltab `balvars', groupvar(arm) savetex("`out'_a, b.tex"`subopt') replace
        confirm file "`out'_a, b.tex"
        erase        "`out'_a, b.tex"
    }

    ************
    * Incorrect use

    * Unknown suboption, no comma, no file name, and booktabs as a separate option
    cap iebaltab `balvars', groupvar(arm) replace savetex("`out'.tex", wrong)
    assert _rc == 198
    cap iebaltab `balvars', groupvar(arm) replace savetex("`out'.tex" booktabs)
    assert _rc == 198
    cap iebaltab `balvars', groupvar(arm) replace savetex(, booktabs)
    assert _rc == 198
    cap iebaltab `balvars', groupvar(arm) replace savetex("", booktabs)
    assert _rc == 198
    cap iebaltab `balvars', groupvar(arm) replace savetex("`out'.tex") booktabs
    assert _rc == 198

    ************
    * threeparttable: the note is in tablenotes, after the end of the tabular

    iebaltab `balvars', groupvar(arm) texdocument savetex("`out'.tex", threeparttable) replace
    foreach test in "\begin{threeparttable} 1" "\end{threeparttable} 1" "\end{tabular} 1" ///
                    "\begin{tablenotes}[flushleft]\footnotesize 1" "\end{tablenotes} 1"   ///
                    "\usepackage{threeparttable} 1" "\textwidth} 1" "\toprule 0" {
        gettoken string expected : test
        count_in_file "`out'.tex" "`string'"
        assert `r(n)' == `expected'
    }

    * Both suboptions, in any order, and without a note
    foreach subopts in "booktabs threeparttable" "threeparttable booktabs" {
        iebaltab `balvars', groupvar(arm) nonote savetex("`out'.tex", `subopts') replace
        foreach test in "\toprule 1" "\begin{threeparttable} 1" "\end{threeparttable} 1" ///
                        "\end{tabular} 1" "tablenotes 0" {
            gettoken string expected : test
            count_in_file "`out'.tex" "`string'"
            assert `r(n)' == `expected'
        }
    }

    * Not used by default
    iebaltab `balvars', groupvar(arm) nonote addnote("A note") savetex("`out'.tex", booktabs) replace
    count_in_file "`out'.tex" "threeparttable"
    assert `r(n)' == 0

    * Options that set the note width or location cannot be combined with threeparttable
    cap iebaltab `balvars', groupvar(arm) replace savetex("`out'.tex", threeparttable) texnotewidth(.8)
    assert _rc == 198
    cap iebaltab `balvars', groupvar(arm) replace savetex("`out'.tex", threeparttable) texnotefile("`out'_n.tex")
    assert _rc == 198
    cap iebaltab `balvars', groupvar(arm) replace savetex("`out'.tex", threeparttable wrong)
    assert _rc == 198

    ************
    * The note row spans all columns, also when each test pair has a column for N

    * Three groups and three pairs, with feqtest: 1 + 2*(3+3+1) columns, or 1 + 3+3+1 with onerow
    iebaltab `balvars', groupvar(arm) feqtest savetex("`out'.tex") replace
    count_in_file "`out'.tex" "\multicolumn{15}{@{} p{"
    assert `r(n)' == 1
    iebaltab `balvars', groupvar(arm) feqtest onerow savetex("`out'.tex") replace
    count_in_file "`out'.tex" "\multicolumn{8}{@{} p{"
    assert `r(n)' == 1
