#!/usr/bin/env bash
# Runs INSIDE the pod: size, speed, parallelism, and what is left behind.
set -uo pipefail
fails=0
ok() { printf 'ok   %s\n' "$1"; }
bad() { printf 'FAIL %s\n' "$1"; fails=$((fails + 1)); [ $# -lt 2 ] || printf '%s\n' "$2" | tail -5 | sed 's/^/       /'; }
ms() { echo $(($(date +%s%N) / 1000000)); }
# under NAME LIMIT_MS CMD...
under() {
    local n="$1" lim="$2" s e o rc
    shift 2
    s="$(ms)"; o="$("$@" 2>&1)"; rc=$?; e=$(($(ms) - s))
    if [ $rc = 0 ] && [ $e -le "$lim" ]; then ok "$n (${e} ms, limit $lim)"; else bad "$n (${e} ms, limit $lim, exit $rc)" "$o"; fi
}
procs() { local a=(/proc/[0-9]*); echo ${#a[@]}; }
zombies() { grep -l '^State:.Z' /proc/[0-9]*/status 2>/dev/null | wc -l; }
W="$HOME/s"
mkdir -p "$W" && cd "$W" || exit 1

echo "── data"
python3.12 -I - <<'P'
import os
os.makedirs("many", exist_ok=True)
for i in range(5000):
    d = f"many/d{i % 50}"
    os.makedirs(d, exist_ok=True)
    open(f"{d}/f{i}.txt", "w").write(f"line {i}\nneedle{i}\n" * 20)
with open("big.py", "w") as f:
    f.write("import os\n")
    for i in range(10000):
        f.write(f"def f{i}(a: int) -> int:\n    return a + {i}\n\n\n")
open("long.json", "w").write("[" + ",".join('{"k":%d}' % i for i in range(200000)) + "]")
open("lines.txt", "w").write("\n".join(f"row {i}" for i in range(500000)))
P
ok "5000 files, a 40000-line module, a 2 MB one-line json"
git init -q . && git add many && git -c user.email=a@b -c user.name=x commit -qm x
base=$(procs)

echo "── nvims on an empty cache"
under "10 nvims at once, cold" 90000 bash -c 'for i in $(seq 10); do nvim --headless "+lua vim.defer_fn(function() vim.cmd(\"qa!\") end, 1500)" par$i.py >/dev/null 2>err$i & done; wait; cat err*; ! cat err* | grep -qE "E[0-9]+:|stack traceback"'
echo "── start-up"
for _ in 1 2; do fish -ic true; done >/dev/null 2>&1
under "fish starts" 1500 fish -ic true
under "nu starts" 1500 nu -l -c 'exit'
under "starship prompt in a 5000-file repo" 1000 starship prompt
under "nvim starts and quits" 4000 nvim --headless '+lua vim.defer_fn(function() vim.cmd("qa!") end, 10)'
under "twentyy link" 3000 twentyy link
oc() {
    tmux -L oc -f /dev/null new-session -d -x 140 -y 45 "cd $W; opencode"
    for _ in $(seq 1 200); do sleep 0.1; tmux -L oc capture-pane -p | grep -q 'ctrl+p' && { tmux -L oc kill-server; return 0; }; done
    tmux -L oc capture-pane -p; tmux -L oc kill-server; return 1
}
under "opencode's UI is up" 15000 oc
t_net() { ! grep -rqiE 'npm|install failed' ~/.local/share/opencode/log/*.log; }
if t_net; then ok "opencode installed nothing"; else bad "opencode installed nothing" "$(grep -hiE 'npm|install failed' ~/.local/share/opencode/log/*.log)"; fi

echo "── volume"
under "rg through 5000 files" 3000 rg -c needle4999 many
under "fd over 5000 files" 2000 bash -c '[ "$(fd -t f . many | wc -l)" = 5000 ]'
under "fzf filters 500000 lines" 4000 bash -c 'fzf -f "row 499999" < lines.txt | head -1 | grep -q "row 499999"'
under "jq on 200000 objects" 8000 bash -c '[ "$(jq length long.json)" = 200000 ]'
under "bat on 40000 lines" 15000 bash -c 'bat --color=always big.py > /dev/null'
sqlite3 m.db "create table t(a integer, b text); with recursive n(i) as (select 1 union all select i+1 from n where i<1000000) insert into t select i, 'v'||i from n;"
sqlit connections add sqlite --name m --file-path "$W/m.db" >/dev/null 2>&1
under "sqlit aggregates 1000000 rows" 10000 bash -c 'sqlit query -c m -q "select count(*) from t" | grep -q 1000000'
under "ruff on 40000 lines" 5000 bash -c 'ruff check -q --select E9 big.py'
under "delta on a 10000-line diff" 8000 bash -c 'sed s/needle/noodle/ lines.txt | head -10000 > b; head -10000 lines.txt | sed "s/row/raw/" > a; git diff --no-index a b | delta > /dev/null; true'

echo "── nvim under load"
cat > edit.lua <<'L'
local out = {}
vim.defer_fn(function()
  vim.cmd.edit("big.py")
  vim.wait(90000, function() return #vim.lsp.get_clients({ bufnr = 0, name = "basedpyright" }) > 0 end)
  out[#out + 1] = "clients " .. #vim.lsp.get_clients({ bufnr = 0 })
  local t = vim.uv.hrtime()
  for i = 1, 500 do
    vim.api.nvim_buf_set_lines(0, 1, 1, false, { "x" .. i .. " = " .. i })
    vim.cmd("redraw")
  end
  out[#out + 1] = "edits_ms " .. math.floor((vim.uv.hrtime() - t) / 1e6)
  for i = 0, 99 do vim.cmd.edit(("many/d%d/f%d.txt"):format(i % 50, i)) end
  out[#out + 1] = "buffers " .. #vim.fn.getbufinfo({ buflisted = 1 })
  out[#out + 1] = "errors " .. (vim.v.errmsg == "" and 0 or 1) .. " " .. vim.v.errmsg
  vim.fn.writefile(out, "edit.out")
  vim.cmd("qa!")
end, 1500)
L
under "500 edits in 40000 lines with LSPs, 100 buffers" 120000 bash -c 'nvim --headless -c "luafile edit.lua" >/dev/null 2>&1; cat edit.out; grep -q "errors 0" edit.out && grep -q "clients [1-9]" edit.out && [ "$(sed -n "s/edits_ms //p" edit.out)" -lt 10000 ]'

echo "── parallel"
under "20 twentyy link at once" 30000 bash -c 'for i in $(seq 20); do twentyy link >/dev/null 2>&1 & done; wait; twentyy doctor | grep -q "dotfiles in place (0"'
panes() {
    tmux -L st -f ~/.config/tmux/tmux.conf new-session -d -x 200 -y 60
    for _ in $(seq 24); do tmux -L st new-window || return 1; done
    sleep 5
    [ "$(tmux -L st list-windows | wc -l)" = 25 ] || return 1
    tmux -L st list-panes -s -F '#{pane_current_command}' | sort | uniq -c
    tmux -L st kill-server
}
under "25 tmux windows of fish" 40000 panes

echo "── what is left behind"
for _ in $(seq 40); do (sleep 0.3 & exec sleep 0.1) & done; wait; sleep 1.5
if [ "$(zombies)" = 0 ]; then ok "40 orphans were reaped"; else bad "zombies: $(zombies)"; fi
sleep 5
now=$(procs)
if [ "$now" -le $((base + 4)) ]; then ok "no leaked processes ($base before, $now after)"; else bad "leaked processes: $base before, $now after" "$(for p in /proc/[0-9]*; do tr '\0' ' ' < "$p/cmdline"; echo; done 2>/dev/null | sort | uniq -c | sort -rn | head -12)"; fi
peak="$(cat /sys/fs/cgroup/pids.peak 2>/dev/null || echo 0)"
if [ "$peak" -lt 1000 ]; then ok "peak PIDs $peak of $(cat /sys/fs/cgroup/pids.max 2>/dev/null)"; else bad "peak PIDs $peak"; fi
if grep -q '^oom_kill 0' /sys/fs/cgroup/memory.events 2>/dev/null; then ok "nothing was OOM-killed"; else bad "OOM kills" "$(cat /sys/fs/cgroup/memory.events)"; fi

echo
if [ $fails = 0 ]; then echo "stress: all passed"; else echo "stress: $fails failed"; exit 1; fi
