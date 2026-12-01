#!/usr/bin/env bash
# A Windows 11 VM with no network, to test inside/windows/SETUP.ps1 in.
#   vm.sh install ISO   install Windows, once (accepts the evaluation licence), 25 min
#   vm.sh media DIR     the CD the VM sees: DIR/ as D:\
#   vm.sh up | down     start, or stop (a clean shutdown)
#   vm.sh reset [NAME]  back to the fresh install, or to `vm.sh save NAME`
#   vm.sh ps [TIMEOUT]  run PowerShell from stdin in it, as the logged-in user
#   vm.sh shot FILE     screenshot (PPM)
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" repo="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
W="${TWENTYY_WIN:-$HOME/Projects/twentyy-win}"
mkdir -p "$W"
pkg() { nix build --inputs-from "$repo" --no-link --print-out-paths "nixpkgs#$1" 2>/dev/null | grep -v -- -man | head -1; }
tools() { nix build "$repo#gate-tools" --no-link --print-out-paths 2>/dev/null; }
py() { "$(tools)/bin/python3" -I "$@"; }
mon() { printf '%s\n' "$1" | "$(tools)/bin/socat" - "UNIX-CONNECT:$W/mon.sock" >/dev/null; }
media() { # OUT.iso DIR
    "$(pkg xorriso)/bin/xorriso" -as mkisofs -quiet -iso-level 3 -J -joliet-long -f -o "$1" "$2"
}
qemu() {
    local q ovmf
    q="$(pkg qemu_kvm)" ovmf="$(pkg OVMFFull.fd)/FV"
    if [ ! -e "$W/vars.fd" ]; then
        cp "$ovmf/OVMF_VARS.fd" "$W/vars.fd"
        chmod 644 "$W/vars.fd"
    fi
    "$q/bin/qemu-system-x86_64" -name twentyy-win -machine q35,accel=kvm -smp 4 -m "${TWENTYY_WIN_MB:-6144}" \
        -cpu host,hv_relaxed,hv_vapic,hv_spinlocks=0x1fff,hv_time,hv_vpindex,hv_synic,hv_stimer \
        -drive "if=pflash,format=raw,readonly=on,file=$ovmf/OVMF_CODE.fd" -drive "if=pflash,format=raw,file=$W/vars.fd" \
        -nic none -display none -vga std -usb -device usb-tablet \
        -drive "if=none,id=disk,format=qcow2,cache=unsafe,discard=unmap,file=$W/win.qcow2" -device ide-hd,drive=disk,bus=ide.0,bootindex=0 \
        -chardev "socket,id=ser,path=$W/ser.sock,server=on,wait=off" -serial chardev:ser \
        -monitor "unix:$W/mon.sock,server,nowait" -pidfile "$W/pid" -daemonize "$@"
}
cd_of() { printf '%s\n' -drive "if=none,id=$1,media=cdrom,readonly=on,file=$2" -device "ide-cd,drive=$1,bus=ide.$3${4:+,bootindex=$4}"; }
ready() { # SECONDS
    local end=$((SECONDS + $1))
    while [ $SECONDS -lt $end ]; do
        [ "$("$0" ps 8 <<< 'Write-Output alive' 2>/dev/null)" != alive ] || return 0
        sleep 5
    done
    return 1
}
case "${1:-}" in
    install)
        [ ! -e "$W/win.qcow2" ] || { echo "$W/win.qcow2 is there" >&2; exit 1; }
        "$(pkg qemu_kvm)/bin/qemu-img" create -q -f qcow2 "$W/win.qcow2" 64G
        t="$(mktemp -d)"
        cp "$here/autounattend.xml" "$here/agent.ps1" "$t/"
        media "$W/answer.iso" "$t"
        mapfile -t cds < <(cd_of win "${2:?ISO}" 1 1; cd_of ans "$W/answer.iso" 2)
        qemu "${cds[@]}"
        # "Press any key to boot from CD"
        for _ in $(seq 1 25); do mon "sendkey spc" || true; sleep 0.5; done
        ready 5400 || { echo "Windows did not come up" >&2; exit 1; }
        "$0" down
        "$(pkg qemu_kvm)/bin/qemu-img" snapshot -c fresh "$W/win.qcow2"
        echo installed ;;
    media) media "$W/media.iso" "${2:?DIR}" ;;
    up)
        cds=()
        [ ! -e "$W/media.iso" ] || mapfile -t cds < <(cd_of med "$W/media.iso" 1)
        qemu "${cds[@]}"
        ready 600 || { echo "no answer from Windows" >&2; exit 1; } ;;
    wait) ready "${2:-600}" ;;
    down) # the PID is gone when the disk is safe
        "$0" ps 20 <<< 'shutdown /s /t 2' >/dev/null || mon system_powerdown
        pid="$(cat "$W/pid")"
        for _ in $(seq 1 180); do kill -0 "$pid" 2>/dev/null || exit 0; sleep 1; done
        echo "it does not shut down" >&2; exit 1 ;;
    reset) "$(pkg qemu_kvm)/bin/qemu-img" snapshot -a "${2:-fresh}" "$W/win.qcow2" ;;
    save) "$(pkg qemu_kvm)/bin/qemu-img" snapshot -c "${2:?NAME}" "$W/win.qcow2" ;;
    ps) py "$here/client.py" "$W/ser.sock" "${2:-120}" ;;
    shot) mon "screendump ${2:?FILE}" ;;
    *) sed -n '2,9s/^# *//p' "$0" >&2; exit 2 ;;
esac
