#!/usr/bin/env bash
# The probe for VS Code, as the gates in a pod have it.
sudo mkdir -p /gates && sudo tar -xzf /mnt/c/twentyy/gate/probe.tgz -C /gates
bash -lc 'bash /gates/vscode-seed.sh'
mkdir -p ~/.vscode-server/extensions
rm -f ~/probe.out; cp -rT /gates/vscode-probe ~/.vscode-server/extensions/twentyy.probe-0.0.1
