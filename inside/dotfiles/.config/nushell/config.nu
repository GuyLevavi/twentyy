# Secondary shell, typed from fish; it inherits fish's environment. starship,
# zoxide and atuin load from vendor/autoload, which `twentyy link` writes.
$env.config.show_banner = false

# Tokyo Night
$env.config.color_config = {
    separator: "#565f89"
    header: { fg: "#7aa2f7" attr: b }
    row_index: { fg: "#7aa2f7" attr: b }
    empty: "#565f89"
    hints: "#565f89"
    bool: "#ff9e64"
    int: "#ff9e64"
    float: "#ff9e64"
    string: "#c0caf5"
    datetime: "#bb9af7"
    duration: "#bb9af7"
    filesize: "#7dcfff"
    nothing: "#565f89"
    shape_internalcall: { fg: "#7dcfff" attr: b }
    shape_external: "#7dcfff"
    shape_externalarg: "#9ece6a"
    shape_string: "#9ece6a"
    shape_int: "#ff9e64"
    shape_float: "#ff9e64"
    shape_bool: "#ff9e64"
    shape_flag: { fg: "#bb9af7" attr: b }
    shape_variable: "#c0caf5"
    shape_operator: "#89ddff"
    shape_pipe: "#89ddff"
    shape_keyword: { fg: "#bb9af7" attr: b }
    shape_garbage: { fg: "#1a1b26" bg: "#f7768e" attr: b }
}

$env.DIRENV_LOG_FORMAT = ""
$env.config.hooks.env_change.PWD = ($env.config.hooks.env_change.PWD? | default [] | append {||
    let d = (direnv export json | complete)
    if ($d.stdout | is-not-empty) {
        $d.stdout | from json | transpose k v | each { |r|
            if $r.k == "PATH" { { PATH: ($r.v | split row (char esep)) } } else { { $r.k: $r.v } }
        } | reduce -f {} { |it, acc| $acc | merge $it } | load-env
    }
})
