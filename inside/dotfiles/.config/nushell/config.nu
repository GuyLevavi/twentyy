# Secondary shell, typed from fish; it inherits fish's environment. starship,
# zoxide and atuin load from vendor/autoload, which `twentyy link` writes.
$env.config.show_banner = false


$env.DIRENV_LOG_FORMAT = ""
$env.config.hooks.env_change.PWD = ($env.config.hooks.env_change.PWD? | default [] | append {||
    let d = (direnv export json | complete)
    if ($d.stdout | is-not-empty) {
        $d.stdout | from json | transpose k v | each { |r|
            if $r.k == "PATH" { { PATH: ($r.v | split row (char esep)) } } else { { $r.k: $r.v } }
        } | reduce -f {} { |it, acc| $acc | merge $it } | load-env
    }
})
