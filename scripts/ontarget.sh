#!/bin/bash
# Boot the QNX 8.0 x86_64 QEMU VM (made by mkqnximage) inside WSL2/Linux, copy the nix test binaries to it,
# run each one there single-threaded, and stop the VM. From Windows:
#   wsl -d Ubuntu-24.04 -u root -- bash scripts/ontarget.sh results/manifest.txt > results/ontarget.log
# Manifest lines: "<label> <wsl path to a QNX x86_64 test binary>".
# A test that hangs (no output for IDLE seconds) or kills its binary (signal, abort) is recorded, skipped with
# --skip <name> --exact, and the binary is run again, so one bad test cannot hide the results of the others.
# Output per attempt: "@@BEGIN <label> attempt=<n>", the binary's own output, "@@RC=<code>", "@@END <label>".
# Per binary: "@@SKIPPED <label> <test> <hang|crash>" lines and "@@SUMMARY <label> <libtest result line>".
# Needs: /root/qnx800 (SDP 8.0 Linux host), /root/qnx-vm-x86_64 (made by mkqnximage), key /root/.ssh/id_ed25519.
MANIFEST=$(readlink -f "$1")   # the script cds into $VM_DIR below
IDLE=${IDLE:-60}              # seconds without output before a test counts as hung
MAX_SKIPS=${MAX_SKIPS:-20}    # per binary
THREADS=${THREADS:-1}
VM_DIR=${VM_DIR:-/root/qnx-vm-x86_64}
source /root/qnx800/qnxsdp-env.sh >/dev/null
brctl show | grep -q ^br0 || bash $QNX_BASE/host/common/mkqnximage/qemu/net.sh /usr/lib/qemu/qemu-bridge-helper /etc/qemu/bridge.conf nat >/dev/null 2>&1
pgrep -f 'dnsmasq.*br0' >/dev/null || dnsmasq --interface=br0 --bind-interfaces --except-interface=lo --listen-address=172.31.1.1 --port=0 --dhcp-range=172.31.1.2,172.31.1.254 --pid-file=/run/dnsmasq-br0.pid
cd $VM_DIR
mkqnximage --noprompt --run=-h > run.log 2>&1 < /dev/null
for i in $(seq 1 60); do grep -q "Startup complete" output/qemu.out 2>/dev/null && break; sleep 2; done
sleep 3
IP=$(mkqnximage --getip 2>/dev/null | grep -Eo '172\.31\.1\.[0-9]+' | head -1)
[ -z "$IP" ] && IP=$(grep -Eo '172\.31\.1\.[0-9]+' /var/lib/misc/dnsmasq.leases | head -1)
O="-o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR -o ConnectTimeout=8 -o ServerAliveInterval=15 -i /root/.ssh/id_ed25519"
for i in $(seq 1 20); do ssh $O root@$IP true < /dev/null 2>/dev/null && break; sleep 2; done
echo "@@VM $(ssh $O root@$IP 'uname -a' < /dev/null)"
echo "@@HOST $(uname -sr), idle limit ${IDLE}s, --test-threads=$THREADS"
TMP=$(mktemp -d)
run_once() {  # run_once <binary name> <args...>; output in $TMP/out
  local n=$1; shift
  : > $TMP/out
  ssh $O root@$IP "cd /tmp && ./$n $* 2>&1; r=\$?; echo; echo @@RC=\$r" > $TMP/out 2>&1 < /dev/null &
  local pid=$! size=-1 last=$(date +%s) s
  while kill -0 $pid 2>/dev/null; do
    sleep 2
    s=$(stat -c %s $TMP/out)
    if [ "$s" != "$size" ]; then size=$s; last=$(date +%s); fi
    if [ $(( $(date +%s) - last )) -ge $IDLE ]; then
      kill $pid 2>/dev/null; printf "\n@@IDLE_TIMEOUT %ss\n" "$IDLE" >> $TMP/out
      ssh $O root@$IP "slay -f -Q $n" < /dev/null >/dev/null 2>&1
      break
    fi
  done
  wait $pid 2>/dev/null
}
while read -r label path; do
  path=${path%$'\r'}   # manifests written on Windows end lines with CRLF
  [ -z "$label" ] && continue
  n=$(basename "$path")
  if ! scp -q $O "$path" root@$IP:/tmp/$n < /dev/null; then echo "@@BEGIN $label attempt=0"; echo "@@RC=scp-failed"; echo "@@END $label"; continue; fi
  skips=(); attempt=0
  while :; do
    args="--test-threads=$THREADS"
    for t in "${skips[@]}"; do args="$args --skip $t"; done
    [ ${#skips[@]} -gt 0 ] && args="$args --exact"
    echo "@@BEGIN $label attempt=$attempt"
    run_once $n $args
    cat $TMP/out
    echo "@@END $label"
    result=$(grep -E '^test result: ' $TMP/out | tail -1)
    if [ -n "$result" ] || [ $attempt -ge $MAX_SKIPS ]; then break; fi
    # the binary died or hung mid-run: the last test that started without a result is the culprit
    last=$(grep -E '^test [^ ]+ \.\.\. ' $TMP/out | grep -vE '\.\.\. (ok|FAILED|ignored)' | tail -1 | awk '{print $2}')
    [ -z "$last" ] && break
    kind=crash; grep -q '^@@IDLE_TIMEOUT' $TMP/out && kind=hang
    echo "@@SKIPPED $label $last $kind"
    skips+=("$last"); attempt=$((attempt + 1))
  done
  for t in "${skips[@]}"; do echo "@@SKIPPED_FINAL $label $t"; done
  echo "@@SUMMARY $label ${result:-no libtest result} skipped=${#skips[@]}"
  ssh $O root@$IP "rm -f /tmp/$n" < /dev/null
done < "$MANIFEST"
rm -rf $TMP
mkqnximage --stop >/dev/null 2>&1; pkill -f qemu-system-x86_64
echo "@@VM_STOPPED"
