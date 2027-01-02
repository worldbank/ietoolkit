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

    * Tests for LaTeX tables with multiple panels: options append, fragment,
    * nocoltitles, noobs, prehead(), posthead(), prefoot() and postfoot()

    sysuse auto, clear
    gen byte arm = mod(_n, 3)

    tempfile out
    local balvars price mpg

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
    * Default output is unchanged when none of the options are used, so only test count of parts

    iebaltab `balvars', groupvar(arm) savetex("`out'.tex") replace
    foreach test in "\begin{tabular} 1" "\end{tabular} 1" "Variable 1" "Pairwise 1" "\hline 3" {
        gettoken string expected : test
        count_in_file "`out'.tex" "`string'"
        assert `r(n)' == `expected'
    }

    ************
    * fragment: keeps column titles and the line below them, drops all other lines and the note

    iebaltab `balvars', groupvar(arm) savetex("`out'.tex") replace fragment
    foreach test in "tabular 0" "\multicolumn{13} 0" "textwidth 0" "Variable 1" "Pairwise 1" "\hline 1" {
        gettoken string expected : test
        count_in_file "`out'.tex" "`string'"
        assert `r(n)' == `expected'
    }

    * nocoltitles also drops the titles and the line. Use the abbreviations
    iebaltab `balvars', groupvar(arm) savetex("`out'.tex") replace f nocolt
    foreach test in "tabular 0" "Variable 0" "Pairwise 0" "\hline 0" "price 2" {
        gettoken string expected : test
        count_in_file "`out'.tex" "`string'"
        assert `r(n)' == `expected'
    }

    ************
    * noobs: drops the rows that onerow adds, and the line above them

    gen byte cl = mod(_n, 20)
    foreach opts in "onerow" "onerow noobs" "noobs" {
        local rows = "`opts'" == "onerow"
        iebaltab `balvars', groupvar(arm) vce(cluster cl) savetex("`out'.tex") replace `opts'
        foreach string in "Number of observations" "Number of clusters" {
            count_in_file "`out'.tex" "`string'"
            assert `r(n)' == `rows'
        }
        count_in_file "`out'.tex" "\hline"
        local hlines_`=strtoname("`opts'")' `r(n)'
    }
    * Only the line above the rows is dropped. Without onerow, noobs has no effect
    assert `hlines_onerow' == `hlines_onerow_noobs' + 1
    assert `hlines_noobs'  == `hlines_onerow_noobs'

    ************
    * prehead(), posthead() and postfoot() each only replace their own part

    iebaltab `balvars', groupvar(arm) savetex("`out'.tex") replace prehead("PRE @span" "PRE line 2")
    foreach test in "\begin{tabular} 0" "\end{tabular} 1" "Variable 1" "\hline 2" {
        gettoken string expected : test
        count_in_file "`out'.tex" "`string'"
        assert `r(n)' == `expected'
    }

    * The full command is also included in a comment and in the note, so use nonote
    * and only count lines that start with the string
    cap program drop count_starts_with
    program define   count_starts_with, rclass
        args file string
        tempname fh
        local n 0
        file open `fh' using "`file'", read text
        file read `fh' line
        while r(eof) == 0 {
            if strpos(`"`macval(line)'"', "`string'") == 1 local ++n
            file read `fh' line
        }
        file close `fh'
        return local n `n'
    end

    * Number of columns in @span: 1 for labels, 3 groups, 3 pairs, and when used total and feqtest
    local opts1 ""
    local span1 13
    local opts2 "onerow"
    local span2 7
    local opts3 "total feqtest"
    local span3 17
    local opts4 "total feqtest onerow"
    local span4 9
    forvalues i = 1/4 {
        iebaltab `balvars', groupvar(arm) `opts`i'' nonote addnote("A_note 5%") ///
            savetex("`out'.tex") replace fragment                               ///
            prehead("PRE @span" "PRE line 2") posthead(POST head @span) postfoot("FOOT @span: @note")
        foreach line in "PRE `span`i''" "PRE line 2" "POST head `span`i''" "FOOT `span`i'': A\_note 5\%" {
            count_starts_with "`out'.tex" "`line'"
            assert `r(n)' == 1
        }
    }

    * An empty string drops the part without leaving an empty line
    iebaltab `balvars', groupvar(arm) savetex("`out'.tex") replace fragment posthead("") postfoot("")
    count_in_file "`out'.tex" "\hline"
    assert `r(n)' == 0

    ************
    * prefoot(): replaces the line above the number of observations, and is
    * written after the F-test. Without that row, it is written before the end

    * Position of the first line in a file that starts with a string
    cap program drop first_line_with
    program define   first_line_with, rclass
        args file string
        tempname fh
        local n 0
        local first 0
        file open `fh' using "`file'", read text
        file read `fh' line
        while r(eof) == 0 & `first' == 0 {
            local ++n
            if strpos(`"`macval(line)'"', "`string'") == 1 local first `n'
            file read `fh' line
        }
        file close `fh'
        return local n `first'
    end

    foreach opts in "onerow" "onerow ftest" "onerow noobs" "ftest" "" {

        local obs_row = strpos("`opts'", "onerow") > 0 & strpos("`opts'", "noobs") == 0

        iebaltab `balvars', groupvar(arm) savetex("`out'.tex") replace nonote `opts'
        count_starts_with "`out'.tex" "\hline"
        local hlines `r(n)'

        iebaltab `balvars', groupvar(arm) savetex("`out'.tex") replace nonote `opts' ///
            prefoot("PREFOOT @span" "PREFOOT line 2")
        count_starts_with "`out'.tex" "PREFOOT"
        assert `r(n)' == 2

        * Only the line above the number of observations is replaced
        count_starts_with "`out'.tex" "\hline"
        assert `r(n)' == `hlines' - `obs_row'

        foreach part in "price" "F-test" "PREFOOT line 2" "Number of observations" "\end{tabular}" {
            first_line_with "`out'.tex" "`part'"
            local line_`=strtoname("`part'")' `r(n)'
        }
        local prefoot `line_PREFOOT_line_2'
        assert `prefoot' > `line_price'
        assert `prefoot' > `line_F_test'
        assert `prefoot' < `line__end_tabular_'
        assert (`line_F_test' > 0) == (strpos("`opts'", "ftest") > 0)
        assert (`line_Number_of_observations' > 0) == `obs_row'
        if `obs_row' assert `prefoot' < `line_Number_of_observations'
    }

    ************
    * append

    * Creates the file if it does not exist
    cap erase "`out'_new.tex"
    iebaltab `balvars', groupvar(arm) savetex("`out'_new.tex") append
    confirm file "`out'_new.tex"

    * Keeps the content of existing files
    iebaltab `balvars', groupvar(arm) savetex("`out'_new.tex") append
    count_in_file "`out'_new.tex" "\end{tabular}"
    assert `r(n)' == 2
    erase "`out'_new.tex"

    * Without append or replace, existing files are not modified
    cap iebaltab `balvars', groupvar(arm) savetex("`out'.tex")
    assert _rc == 602

    ************
    * Table with three panels: one header and one footer, with and without packages

    local panel "\multicolumn{@span}{l}{\textit{Panel"
    foreach subopts in "" "booktabs" "threeparttable" "booktabs threeparttable" {
        iebaltab price mpg, groupvar(arm) savetex("`out'.tex", `subopts') replace ///
            posthead("\hline" "`panel' A}} \\") postfoot("\hline")
        iebaltab weight length, groupvar(arm) savetex("`out'.tex", booktabs) append ///
            fragment nocoltitles prehead("`panel' B}} \\") postfoot("\hline")
        iebaltab trunk turn, groupvar(arm) savetex("`out'.tex", `subopts') append ///
            nocoltitles prehead("`panel' C}} \\")

        foreach test in "\begin{tabular} 1" "\end{tabular} 1" "Variable 1" "Pairwise 1" {
            gettoken string expected : test
            count_starts_with "`out'.tex" "`string'"
            if "`string'" == "Pairwise" count_in_file "`out'.tex" "Pairwise"
            assert `r(n)' == `expected'
        }
        foreach letter in A B C {
            count_starts_with "`out'.tex" "\multicolumn{13}{l}{\textit{Panel `letter'}}"
            assert `r(n)' == 1
        }
        local expected = strpos("`subopts'", "threeparttable") > 0
        foreach string in "\begin{threeparttable}" "\end{threeparttable}" {
            count_starts_with "`out'.tex" "`string'"
            assert `r(n)' == `expected'
        }
    }

    ************
    * Incorrect use

    * LaTeX panel options without savetex()
    foreach opt in "append" "fragment" "nocoltitles" "noobs" `"prehead("a")"' `"posthead("a")"' `"prefoot("a")"' `"postfoot("a")"' {
        cap iebaltab `balvars', groupvar(arm) browse `opt'
        assert _rc == 198
    }

    * Options that cannot be combined
    foreach opts in "append replace" `"append savecsv("`out'.csv")"' `"append savexlsx("`out'.xlsx")"' ///
                    `"append texnotefile("`out'_n.tex")"' `"replace fragment texnotefile("`out'_n.tex")"' ///
                    "append texdocument" "replace fragment texdocument"                            ///
                    `"replace texdocument prehead("a")"' "replace fragment texcolwidth(3cm)"       ///
                    `"replace texcolwidth(3cm) prehead("a")"' "replace fragment texnotewidth(.8)"  ///
                    `"replace texnotewidth(.8) postfoot("a")"' {
        cap iebaltab `balvars', groupvar(arm) savetex("`out'.tex") `opts'
        assert _rc == 198
    }
    cap iebaltab `balvars', groupvar(arm) savetex("`out'.tex", threeparttable) replace fragment
    assert _rc == 198
