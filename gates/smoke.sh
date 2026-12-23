#!/usr/bin/env bash
# Runs INSIDE the pod: what twentyx's container test asserted, minus what needs
# the internal network or a real cluster.
set -uo pipefail
fails=0
ok() { printf 'ok   %s\n' "$1"; }
bad() { printf 'FAIL %s\n' "$1"; fails=$((fails + 1)); [ $# -lt 2 ] || printf '%s\n' "$2" | tail -5 | sed 's/^/       /'; }
# t NAME CMD...: passes when CMD exits 0
t() { local n="$1" o; shift; if o="$("$@" 2>&1)"; then ok "$n"; else bad "$n" "$o"; fi; }
# has NAME PATTERN CMD...: passes when the output matches
has() { local n="$1" p="$2" o; shift 2; o="$("$@" 2>&1)"; if grep -Eq -- "$p" <<<"$o"; then ok "$n"; else bad "$n" "$o"; fi; }
REPO=/opt/twentyy/repo
CUR=/opt/twentyy/current
cd "$HOME" || exit 1

echo "── pod"
t "HOME is on the PVC, from the hostname" test "$HOME" = /data/guy/twentyy
has "PID 1 is tini" tini cat /proc/1/comm
t "nothing of Nix on PATH" bash -c 'for c in nix nix-store nix-env nixd nixfmt statix nil; do ! command -v $c || exit 1; done'
t "image ENV is complete" bash -c 'while IFS= read -r l; do case "$l" in [A-Z]*=*) k=${l%%=*}; [ "${!k-x}" = "${l#*=}" ] || { echo "$k=${!k-unset}"; exit 1; };; esac; done < /opt/twentyy/repo/env'
t "ENV names only paths that exist" bash -c 'for p in $LOCALE_ARCHIVE $PIP_FIND_LINKS ${TERMINFO_DIRS%%:*}; do [ -e "$p" ] || { echo $p; exit 1; }; done'
t "an exec session finds the home" env -i PATH="$PATH" bash -c '. /opt/twentyy/etc/session.env && test "$HOME" = /data/guy/twentyy'

echo "── link"
t "dotfiles are links into the repo" bash -c '[ "$(readlink ~/.config/nvim/init.lua)" = '$REPO'/dotfiles/.config/nvim/init.lua ]'
mkdir -p ~/.config/atuin
t "a real file is yours" bash -c 'f=~/.config/git/config; cp --remove-destination "$(readlink -f $f)" $f.new && mv -f $f.new $f && echo "# mine" >> $f && twentyy link | grep -q "yours, kept: ~/.config/git/config" && [ ! -L $f ] && grep -q mine $f'
t "linking twice changes nothing" bash -c 'twentyy link >/dev/null && a=$(find ~/.config -type l | sort | md5sum) && twentyy link >/dev/null && [ "$a" = "$(find ~/.config -type l | sort | md5sum)" ]'
t "git identity never goes through the link" bash -c 'git config --global user.email t@x && grep -q t@x ~/.gitconfig'
t "session env parses in fish" fish -c 'source ~/.config/twentyy/env; and source /opt/twentyy/etc/session.env'

echo "── tools run"
while read -r cmd; do
    t "$cmd" timeout 60 bash -c "$cmd"
done <<'L'
nvim --version
tree-sitter --version
fish --version
nu --version
starship --version
zoxide --version
atuin --version
direnv version
fzf --version
tmux -V
rg --version
fd --version
bat --version
eza --version
git --version
delta --version
lazygit --version
jq --version
yq --version
yazi --version
tldr --version
tldr tar
openssl version
ssh -V
basedpyright --version
ruff --version
taplo --version
lua-language-server --version
shellcheck --version
shfmt --version
opencode --version
ocr version
uv --version
python3.10 --version
python3.11 --version
node --version
make --version
sqlite3 --version
psql --version
rainfrog --version
vi-mongo --version
mongosh --version
kcat -V
kafkactl version
posting --help
pg_dump --version
sqlit --version
ffmpeg -version
glab --version
oc version --client
code-server --version
zstd --version
age --version
L

printf 'def f(a, *b):\n    return a, b\n\n\nx: int = "s"\nprint(f(1), x)\n' > bp.py
has "basedpyright CLI is on standard" '^1 error, 0 warnings' basedpyright bp.py
printf '{"typeCheckingMode":"recommended"}' > pyrightconfig.json
has "a project can still ask for recommended" '[1-9][0-9]* warnings' basedpyright bp.py
mv pyrightconfig.json pyrightconfig.json.off

echo "── shells"
has "bash execs into fish" 'FISH[0-9]' bash -c 'printf "echo FISH\$FISH_VERSION; exit\n" | script -qec "bash -i" /dev/null || true'
t "fish config starts with no output" bash -c '[ -z "$(fish -ic true 2>&1 >/dev/null)" ]'
has "fish prompt is starship's" starship fish -ic 'functions fish_prompt'
has "nu starts, prompt is starship's" closure nu -l -c '$env.PROMPT_COMMAND | describe'
t "nu starts with no errors" bash -c '[ -z "$(nu -l -c "1 + 1 | ignore" 2>&1)" ]'
nu_start() {
    tmux -L nu -f /dev/null new-session -d -x 120 -y 40 "nu -l"
    for _ in 1 2 3 4 5 6; do sleep 1; tmux -L nu capture-pane -p | grep -q '❯' && break; done
    tmux -L nu capture-pane -p
    tmux -L nu kill-server
}
NU="$(nu_start 2>&1)"
if grep -qi -e warning -e error <<<"$NU" || ! grep -q '❯' <<<"$NU"; then bad "interactive nu starts clean" "$NU"; else ok "interactive nu starts clean"; fi
t "nu's two atuin bindings have their own names" bash -c 'f=~/.local/share/nushell/vendor/autoload/atuin.nu; grep -A2 "name: atuin_up" $f | grep -q "keycode: up" && [ "$(grep -c "name: atuin$" $f)" = 1 ]'
has "nu indicator" 'nu ' env STARSHIP_SHELL=nu starship prompt
has "pod badge" '⎈' env KUBERNETES_SERVICE_HOST=x starship prompt
t "locale is UTF-8" bash -c 'locale -a 2>/dev/null; [ "$(printf "é" | wc -m)" = 1 ]'

echo "── themes (Tokyo Night)"
tui() { # screen of a program, with colours
    tmux -L th -f /dev/null new-session -d -x 140 -y 45 "COLORTERM=truecolor $1"
    tmux -L th set -as terminal-features ",*:RGB" 2>/dev/null
    sleep "${2:-3}"; tmux -L th capture-pane -e -p; tmux -L th kill-server 2>/dev/null
}
has "bat" '38;2;' bash -c 'printf "def f(): return 1\n" > th.py; bat --color=always --theme tokyonight_night th.py'
t "bat's default theme" test "$BAT_THEME" = tokyonight_night
has "delta" tokyonight_night delta --list-syntax-themes
t "delta config parses" bash -c 'printf -- "--- a\n+++ b\n@@ -1 +1 @@\n-x\n+y\n" | delta > /dev/null'
has "btop (blue title, #c0caf5 text)" '38;2;(207;201;194|169;177;214|192;202;245|122;162;247|125;207;255)' tui btop 4
# These have no colours of ours: the terminal's 16 decide.
ansi='\[([0-9;]*;)?(3|9)[0-7](;[0-9;]*)?m'
has "fzf (terminal colours)" "$ansi" tui 'ls / | fzf'
has "lazygit (terminal colours)" "$ansi" tui 'sh -c "git init -q lgt; cd lgt; lazygit"' 4
has "yazi (terminal colours)" "$ansi" tui yazi 3
has "lazygit draws its diff with delta" '(48;2;(74;39;47|36;62;74|113;49;55|44;90;102))' tui 'sh -c "mkdir -p lgd; cd lgd; git init -q .; git config user.email a@b; git config user.name x; echo one > f; git add f; git commit -qm x; echo two > f; lazygit"' 5
has "sqlit (tokyo-night)" '38;2;192;202;245' tui 'sqlit' 8
has "rainfrog shows a SQLite table" 'rf_t' tui 'sh -c "sqlite3 rf.db \"create table rf_t(a)\"; rainfrog --url sqlite://rf.db"' 5
has "posting (tokyo-night)" '38;2;(192;202;245|122;162;247|26;27;38)' tui posting 6
has "vi-mongo starts" '[Cc]onnection|[Cc]onnect' tui vi-mongo 4
has "opencode (tokyonight)" '(26;27;38|130;170;255|192;153;255)' tui 'opencode' 12
o="$(fish -ic 'for v in (set -n | string match -r "^fish_(pager_)?color"); echo $v $$v; end' 2>&1)"
t "fish has no colours of ours" bash -c '! grep -E "\b[0-9a-fA-F]{6}\b" <<<"$1"' _ "$o"
has "glow" '38;2;|38;5;' bash -c 'echo "# t" > t.md; CLICOLOR_FORCE=1 glow -s tokyo-night t.md'
has "tmux status bar" 'bg=default' bash -c 'tmux -L ts -f ~/.config/tmux/tmux.conf new-session -d; tmux -L ts show -gv status-style; tmux -L ts kill-server'
t "no Nix in nvim or VS Code" bash -c '! ls -d '$CUR'/share/nvim/site/{parser/nix.so,queries/nix} 2>/dev/null && ! grep -rqE "nixd|nixfmt|statix|nil_ls|lang.nix|nix-ide" '$REPO'/dotfiles'
t "no zed anywhere" bash -c '! grep -rniwq zed '$REPO' && ! ls ~/.zed_server 2>/dev/null'

echo "── clipboard (OSC 52 in fish)"
B64="$(printf 'hello' | base64)"
has "yank, plain pty" "52;c;$B64" script -qec "fish -c 'printf hello | yank'" /dev/null
tmux_osc() {
    # The outer pty is what WezTerm would see. stty: script's pty has no size.
    TERM=xterm-256color timeout 12 script -qfec "stty rows 24 cols 80; tmux -L osc -f $HOME/.config/tmux/tmux.conf new-session 'fish -c \"printf hello | yank; sleep 2\"'" /dev/null
}
has "yank inside tmux reaches the outer terminal" "52;[a-z]*;$B64" tmux_osc
has "fish_clipboard_copy is ours" yank fish -c 'functions fish_clipboard_copy'

echo "── team extensions (vsix/)"
mkdir -p vx && python3.12 - <<'P'
import zipfile
with zipfile.ZipFile("vx/twentyy.teamext-0.0.1.vsix", "w") as z:
    z.writestr("extension/package.json", '{"name":"teamext","publisher":"twentyy","version":"0.0.1","engines":{"vscode":"^1.80.0"}}')
    z.writestr("extension.vsixmanifest", '<?xml version="1.0"?><PackageManifest Version="2.0.0" xmlns="http://schemas.microsoft.com/developer/vsx-schema/2011"><Metadata><Identity Language="en-US" Id="teamext" Version="0.0.1" Publisher="twentyy"/><DisplayName>t</DisplayName><Description>t</Description><Categories>Other</Categories></Metadata><Installation><InstallationTarget Id="Microsoft.VisualStudio.Code"/></Installation><Dependencies/><Assets><Asset Type="Microsoft.VisualStudio.Code.Manifest" Path="extension/package.json" Addressable="true"/></Assets></PackageManifest>')
P
has "link installs the team's extensions" 'extension: twentyy.teamext' env TWENTYY_VSIX_DIR="$HOME/vx" twentyy link
t "into code-server" bash -c 'ls -d ~/.local/share/code-server/extensions/twentyy.teamext-0.0.1'
t "and into VS Code's server" bash -c 'ls -d ~/.vscode-server/extensions/twentyy.teamext-0.0.1'
has "and only once" '^0$' bash -c 'TWENTYY_VSIX_DIR=$HOME/vx twentyy link | grep -c extension:'

echo "── sqlit"
sqlite3 t.db 'create table t(a); insert into t values (42);'
t "sqlite connection, no keyring" timeout 60 sqlit connections add sqlite --name s --file-path "$HOME/t.db"
has "sqlite query" '^42$' timeout 60 sqlit query -c s -q 'select a from t'
# A refused connection means the driver loaded; a missing one asks to install.
t "postgres connection, no keyring" bash -c 'printf "pw\n" | timeout 60 sqlit connections add postgresql --name p --server 127.0.0.1 --port 1 --database d --username u --password-stdin'
has "postgres driver is built in, password is asked for" '[Rr]efused' bash -c 'echo pw | timeout 60 sqlit query -c p -q "select 1"'

echo "── python, offline"
t "venv + sdist build from the wheelhouse" bash -c '
    set -e; mkdir -p pkg/m; cd pkg; echo "x=1" > m/__init__.py
    printf "[build-system]\nrequires=[\"setuptools\",\"wheel\"]\nbuild-backend=\"setuptools.build_meta\"\n[project]\nname=\"m\"\nversion=\"1\"\n" > pyproject.toml
    uv venv -q -p 3.11 ../v && UV_OFFLINE=1 uv pip install -q -p ../v --no-index . && ../v/bin/python -c "import m"'

kern() { # KERNEL: run one cell through jupyter_client, the way an IDE does
    python3.12 -I -c "
import sys; sys.path.append('/opt/twentyy/current/share/jupyter/site/3.12')
from jupyter_client.manager import start_new_kernel
km, kc = start_new_kernel(kernel_name='$1', startup_timeout=60)
kc.execute_interactive('import sys, ipywidgets; print(sys.version_info[:2])', timeout=60)
km.shutdown_kernel(now=True)"
}
for v in 3.10 3.11 3.12 3.13; do has "jupyter kernel python$v" "\(3, ${v#3.}\)" kern "python$v"; done
t "a venv's own packages win over the kernel's" bash -c 'uv venv -q -p 3.12 vk && mkdir -p vk/lib/python3.12/site-packages/traitlets_probe && vk/bin/python -c "
import sys, runpy; sys.argv=[\"x\",\"--version\"]
try: runpy.run_path(\"/opt/twentyy/current/share/jupyter/launch.py\")
except SystemExit: pass
assert sys.path[-1].endswith(\"site/3.12\"), sys.path"'
t "uv pip install ipykernel, offline" bash -c 'uv venv -q -p 3.13 vj && UV_OFFLINE=1 uv pip install -q -p vj --no-index ipykernel && vj/bin/python -c "import ipykernel, zmq"'
has "uv lists 3.10 to 3.13" '3\.13.*3\.12.*3\.11.*3\.10' bash -c 'uv python list --only-installed --offline | grep -o "cpython-3[.0-9]*" | sort -Vr | tr "\n" " "'
t "uv venv -p 3.12 and -p 3.13" bash -c 'uv venv -q -p 3.12 v12 && uv venv -q -p 3.13 v13 && v12/bin/python -c "import ssl, sqlite3" && v13/bin/python -c "import ssl, sqlite3"'
t "a base image's python3.12 would win" bash -c 'mkdir -p basebin && ln -sf /bin/true basebin/python3.12 && [ "$(PATH=${PATH/:\/usr\/bin/:$PWD\/basebin:\/usr\/bin} command -v python3.12)" = "$PWD/basebin/python3.12" ]'

echo "── WSL macros (with stand-ins for the .exe files)"
mkdir -p wslbin && cd wslbin
for x in explorer.exe clip.exe powershell.exe; do printf '#!/bin/bash\necho "%s|$*" >> ~/wsl.log\n[ %s != clip.exe ] || cat >> ~/wsl.log\n[ %s != explorer.exe ] || exit 1\n' $x $x $x > $x; done
cat > wslpath <<'SH'
#!/bin/bash
shift
[ "$1" != -- ] || shift
case "$1" in
    C:*) echo /data/guy/twentyy ;;
    *) printf '%s%s\n' '\\wsl.localhost\twentyy' "$(realpath "$1" | tr / '\\')" ;;
esac
SH
chmod +x *; cd ..
wsl() { : > wsl.log; WSL_DISTRO_NAME=twentyy PATH="$PWD/wslbin:$PATH" fish -ic "$1" 2>&1; cat wsl.log; }
mkdir -p 'a dir' && : > 'a dir/f.txt'
has "e opens a folder" 'explorer.exe\|\\\\wsl.localhost\\twentyy.*a dir$' wsl "e 'a dir'"
has "e selects a file" 'explorer.exe\|/select,.*f.txt' wsl "e 'a dir/f.txt'"
t "e succeeds although explorer exits 1" bash -c "WSL_DISTRO_NAME=x PATH=$PWD/wslbin:\$PATH fish -ic 'e .'"
has "o opens a URL" 'explorer.exe\|https://x/y' wsl 'o https://x/y'
has "wpath copies the Windows path" 'clip.exe' wsl 'wpath .'
has "wcd takes a Windows path" '^/data/guy/twentyy$' wsl "cd /; wcd 'C:\\Users\\x'; pwd"
has "wshot asks PowerShell for the image" 'powershell.exe.*GetImage' wsl 'wshot s.png'
has "wsl-help lists them" 'Explorer' wsl wsl-help
t "nothing of it outside WSL" bash -c '! fish -ic "functions -q e"'

echo "── sqlit passwords in passage"
sqlit_ps() { # passage store with a plain identity (no tty to ask on here)
    mkdir -p ~/.passage/store && age-keygen -o ~/.passage/identities 2>/dev/null
    age-keygen -y ~/.passage/identities > ~/.passage/store/.age-recipients
    printf 'hunter2\n' | sqlit connections add postgresql --name kr --server 127.0.0.1 --port 1 --database d --username u --password-stdin
}
t "a saved connection" sqlit_ps
t "its password is an age file in the store" bash -c 'ls ~/.passage/store/sqlit/*.age && ! grep -rq hunter2 ~/.config/sqlit ~/.passage ~/.sqlit 2>/dev/null'
has "passage reads it" '^hunter2$' bash -c 'passage show "$(cd ~/.passage/store; ls sqlit/*.age | head -1 | sed s/.age$//)"'
has "sqlit uses it without asking" '[Rr]efused' bash -c 'timeout 60 sqlit query -c kr -q "select 1" < /dev/null'
tui_sqlit() { tmux -L sq -f /dev/null new-session -d -x 140 -y 45 sqlit; sleep 8; tmux -L sq capture-pane -p; tmux -L sq kill-server; }
SQ="$(tui_sqlit)"
if grep -qi keyring <<<"$SQ" || [ "$(wc -w <<<"$SQ")" -lt 5 ]; then bad "sqlit opens with no keyring warning" "$SQ"; else ok "sqlit opens with no keyring warning"; fi

echo "── opencode and LD_PRELOAD"
t "opencode PT_LOADs are address-ascending (kernel <= 6.6)" bash -c 'set -o pipefail; prev=0; readelf -lW '$CUR'/bin/.opencode-wrapped | { while read -r ty off va rest; do [ "$ty" = LOAD ] || continue; v=$((va)); [ $v -ge $prev ] || exit 1; prev=$v; done; [ $prev -gt 0 ]; }'
t "opencode is the launcher" test "$(readlink -f "$(command -v opencode)")" = $REPO/libexec/opencode
if [ -r /gates/hostile.so ]; then
    LD_PRELOAD=/gates/hostile.so $CUR/bin/opencode --version >/dev/null 2>&1
    if [ $? -ge 128 ]; then ok "repro: a hostile preloader kills opencode"; else bad "repro: a hostile preloader kills opencode"; fi
    has "the launcher survives it" '^[0-9]+\.' env LD_PRELOAD=/gates/hostile.so PRELOAD_PATTERN=hostile opencode --version
fi
t "children get the original preload back" bash -c 'PRELOAD_ORIGINAL=/x BASH_ENV='$REPO'/libexec/restore-preload.sh bash -c "[ \"\$LD_PRELOAD\" = /x ]" 2>/dev/null'

echo "── code-server"
(timeout 40 code-server --auth none --bind-addr 127.0.0.1:8099 > cs.log 2>&1 &)
for _ in $(seq 1 30); do curl -sf -o /dev/null http://127.0.0.1:8099/healthz && break; sleep 1; done
has "code-server answers on loopback" '(alive|expired)' curl -s http://127.0.0.1:8099/healthz

echo "── credentials"
t "passage stores and reads a secret" bash -c '
    set -e; [ -e ~/.passage/identities ] || { mkdir -p ~/.passage/store; age-keygen -o ~/.passage/identities 2>/dev/null; }
    age-keygen -y ~/.passage/identities > ~/.passage/store/.age-recipients
    printf "s3cret\n" | passage insert -m a/b >/dev/null; [ "$(passage show a/b)" = s3cret ]'

echo
if [ $fails = 0 ]; then echo "smoke: all passed"; else echo "smoke: $fails failed"; exit 1; fi
