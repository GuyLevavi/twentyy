# Questions for the inner agent, round 2

Short on purpose: the answers come back as photos. Round 1 is digested in `INNER-REPLY.md`.

- **Change nothing** that exists. Question 4 uploads one test package and deletes that one again.
- Answer by number. Paste output as it is, at most 25 lines each. Redact tokens only.
- Say which pod or box you ran it on. "Couldn't run it" is a fine answer. A guess is not.

## Needed before the first transfer

1. **How a vscode pod starts.** Full text of `pod/vscode-launcher` and of the nginx
   configuration it writes or uses. One photo each if they are long.
2. **What the base would have started**, from the image's recorded variable and the files
   it names:
   ```sh
   echo "$BASE_ENTRYPOINT"
   for f in $BASE_ENTRYPOINT; do [ -f "$f" ] && { ls -l "$f"; head -n 40 "$f"; }; done
   ```
3. **How RunAI reaches it.** Which port and path the workspace template opens, whether a path
   prefix is added (what the browser's address looks like after the host), and who asks for a
   password: RunAI, nginx or code-server.
4. **Can GitLab take the release?** From the WSL distro, with the token in `$GITLAB_TOKEN`,
   the API URL in `$API` and the project id in `$ID`:
   ```sh
   head -c 2000000000 /dev/urandom > /tmp/big
   curl -sS -o /dev/null -w '%{http_code} %{time_total}s\n' --header "PRIVATE-TOKEN: $GITLAB_TOKEN" \
     --upload-file /tmp/big "$API/projects/$ID/packages/generic/twentyy-test/0/big"
   ```
   Then the same with a 100 MB file (`head -c 100000000`). If the big one fails, give the code and
   the body. Delete only the `twentyy-test` package afterwards, in the UI.
5. **CI.** Full text of `.gitlab-ci.yml`, and the `crane` and `curl` lines of the script it calls.
6. **The CA**, on any box:
   ```sh
   openssl x509 -in <ca file> -noout -subject -dates -ext keyUsage,basicConstraints
   grep -c BEGIN <ca file>
   ```
7. **Does `noble` install?** In a throwaway Ubuntu 24.04 container or distro that uses the internal
   Debian mirror:
   ```sh
   apt-get update 2>&1 | tail -n 5
   apt-get install -s build-essential libgl1 uidmap openssh-client 2>&1 | tail -n 3
   ```
8. **opencode's provider.** The `provider` and `model` parts of the pod's `opencode.jsonc`, with
   the key replaced by `KEY`.

## Two that decide details

9. **The pod's user.** These contradict each other in round 1, so please run exactly this:
   ```sh
   id; ls -ln /etc/passwd /etc/group; grep -n 10001 /etc/passwd; grep -n workspace /etc/group
   test -w /etc/passwd; echo "writable: $?"; /usr/bin/ldd --version | head -n 1
   ```
10. **On a GPU pod:**
    ```sh
    /sbin/ldconfig -p | grep nvidia-ml; ls -l /usr/lib/x86_64-linux-gnu/libnvidia-ml.so.1
    echo "$LD_PRELOAD"; python3 -c 'import torch; print(torch.cuda.is_available())'
    ```
    and the last line again, run by opencode.

## If there is time

11. **fish copy.** In a pod, in fish, inside tmux and outside it: type a word, press Ctrl-X, paste
    in Windows. Which of the two works?
12. **nu http.** The one URL where `nu -c 'http get <url>'` fails and `curl <url>` works, with nu's
    error text.
13. What `sqlitedump` in REQUESTS means: a program (which?), or SQL text from a sqlite file?
14. Windows, per machine: `winver` build, `wsl --version`, `$PSVersionTable.PSVersion`,
    `code --version`.
