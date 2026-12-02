#!/usr/bin/env bash
bash -lc 'twentyy doctor --offline' 2>&1 | tail -5
/mnt/c/Windows/System32/cmd.exe /c 'echo interop-works'
timeout --foreground 60 bash -ic 'echo ic-ok' </dev/null 2>/dev/null
for d in "$(bash -lc 'echo $SSL_CERT_FILE')" /etc/ssl/certs/ca-certificates.crt; do
    grep -qF "$(sed -n 2p /mnt/c/twentyy/gate/ca.pem | tr -d '\r')" "$d" && echo ca-ok
done
systemctl is-system-running
