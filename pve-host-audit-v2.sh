#!/usr/bin/env bash
# pve-host-audit-v2.sh — read-only Proxmox VE host inventory.
# Run as root on EVERY node. Changes nothing on the host; writes only its own
# report directory under /root.
#
# Evidence mapping:
#   Architecture Feasibility Assessment (Document 1) §3, §7, §9, §11, §12
#   Migration Plan and UAT Programme (Document 2) §6, §14
#
# Resilience contract:
#   - No single check failure (missing tool, non-zero exit, timeout, missing
#     file) aborts the audit or skips later sections. Every check records its
#     own exit status; a missing tool produces an explicit
#     "SKIPPED: <tool> not installed" line in its section file.
#   - missing-tools.txt inventories every external tool used, present or
#     missing, distinguishing core tools from optional ones. Absence of an
#     optional tool is itself a finding (e.g. no perccli64/storcli64 means
#     the RAID controller mode cannot be evidenced from the host).
#   - README.txt ends with a summary: checks attempted / non-zero / skipped
#     and the missing-tool lists. The script exits 0 when the audit ran,
#     even if individual checks failed or were skipped.
#
# Secrets are deliberately not captured: private keys and subscription key
# material are excluded, and password/token/secret lines in captured
# configuration files are redacted.
#
# What this script CANNOT capture (needs companion evidence):
#   - Guest internals: filesystem type/usage inside each VM, partitioning,
#     application/database configuration (only virtual-disk config is seen).
#   - Proxmox Backup Server server side: datastore, verify/prune/GC jobs,
#     retention, restore-test evidence (only client-side backup jobs).
#   - Network fabric beyond the host: switch configuration, VLANs, cabling,
#     inter-node latency under load.
#   - iDRAC/BMC inventory, PSU/UPS state, physical bay/slot mapping.
#   - Workload facts: service dependencies, RPO/RTO, application state.

set -u
export LC_ALL=C
[ "$(id -u)" -eq 0 ] || { echo "Run as root" >&2; exit 1; }
umask 077

NODE=$(hostname -s 2>/dev/null || echo unknown-node)
export NODE
OUT=$(mktemp -d "/root/pve-audit-${NODE}-XXXXXX") || exit 1

have() { command -v "$1" >/dev/null 2>&1; }

# --- Check accounting -------------------------------------------------------
CHECKS_ATTEMPTED=0
CHECKS_NONZERO=0
CHECKS_SKIPPED=0

# skip <report-file> <tool> [reason] — explicit, never silent.
skip() {
  local name=$1 tool=$2 reason=${3:-not installed}
  CHECKS_SKIPPED=$((CHECKS_SKIPPED + 1))
  {
    echo "SKIPPED: $tool $reason"
    echo
  } >>"$OUT/$name.txt" 2>&1
  return 0
}

# note <report-file> <text...> — finding/observation line, not a check.
note() {
  local name=$1; shift
  {
    echo "NOTE: $*"
    echo
  } >>"$OUT/$name.txt" 2>&1
  return 0
}

# run_t <report-file> <timeout-seconds> <command...>
# Missing tool -> SKIPPED line. Non-zero exit / timeout -> recorded.
# Either way the audit continues with the next check.
run_t() {
  local name=$1 secs=$2; shift 2
  if ! have "$1"; then
    skip "$name" "$1"
    return 0
  fi
  CHECKS_ATTEMPTED=$((CHECKS_ATTEMPTED + 1))
  local rc
  {
    echo "\$ $*"
    if have timeout; then
      timeout "$secs" "$@"
    else
      "$@"
    fi
    rc=$?
    echo "[exit $rc]"
    echo
  } >>"$OUT/$name.txt" 2>&1
  [ "$rc" -ne 0 ] && CHECKS_NONZERO=$((CHECKS_NONZERO + 1))
  return 0
}

# run <report-file> <command...> — default 60s budget per check.
run() {
  local name=$1; shift
  run_t "$name" 60 "$@"
}

# run_sh_t <report-file> <timeout-seconds> <shell>
# Compound read-only commands (loops, filters). Loops must apply their own
# per-item timeouts so one slow item cannot consume the whole budget.
run_sh_t() {
  local name=$1 secs=$2 cmd=$3
  CHECKS_ATTEMPTED=$((CHECKS_ATTEMPTED + 1))
  local rc
  {
    echo "\$ $cmd"
    if have timeout; then
      timeout "$secs" bash -c "$cmd"
    else
      bash -c "$cmd"
    fi
    rc=$?
    echo "[exit $rc]"
    echo
  } >>"$OUT/$name.txt" 2>&1
  [ "$rc" -ne 0 ] && CHECKS_NONZERO=$((CHECKS_NONZERO + 1))
  return 0
}

run_sh() {
  run_sh_t "$1" 60 "$2"
}

# run_sh_tool <report-file> <tool> <timeout-seconds> <shell>
# Like run_sh_t, but skipped explicitly when <tool> is absent.
run_sh_tool() {
  local name=$1 tool=$2 secs=$3 cmd=$4
  if ! have "$tool"; then
    skip "$name" "$tool"
    return 0
  fi
  run_sh_t "$name" "$secs" "$cmd"
}

# Redact secret-bearing lines from captured configuration.
# Matches key=value, key: value and "key value" forms for password / token /
# secret / authkey / private key / api key / authorization material.
REDACT_SED='s/^([[:space:]]*[^#=:]*\b(password|passwd|secret|token|authkey|private[-_ ]?key|api[-_ ]?key|authorization|bearer)\b[^=:]*[=:]).*/\1 [REDACTED]/I; s/^([[:space:]]*(password|passwd|secret|token|authkey)[[:space:]]+).*/\1[REDACTED]/I'

# run_file <report-file> <path> [redact]
# Missing file -> explicit SKIPPED line; never aborts.
run_file() {
  local name=$1 path=$2 mode=${3:-plain}
  if [ ! -f "$path" ]; then
    skip "$name" "$path" "not present (file missing)"
    return 0
  fi
  CHECKS_ATTEMPTED=$((CHECKS_ATTEMPTED + 1))
  local rc
  {
    echo "\$ cat $path"
    if [ "$mode" = "redact" ]; then
      sed -E "$REDACT_SED" "$path"
    else
      cat "$path"
    fi
    rc=$?
    echo "[exit $rc]"
    echo
  } >>"$OUT/$name.txt" 2>&1
  [ "$rc" -ne 0 ] && CHECKS_NONZERO=$((CHECKS_NONZERO + 1))
  return 0
}

# --- Tool inventory ---------------------------------------------------------
# Core: expected on any Proxmox VE host; absence is a serious gap.
CORE_TOOLS="awk bash basename cat date df dmidecode findmnt free grep hostname id ip journalctl ls lsblk lscpu lspci mktemp pvecm pvesh pvesm pveversion qm pct sed sha256sum smartctl ss swapon systemctl tar timeout uname uptime zfs zpool"
# Optional: absence is a finding to record, not a failure of the audit.
OPTIONAL_TOOLS="apt blkid bridge ceph chronyc corosync-cfgtool corosync-cmapctl dmesg efibootmgr ethtool ha-manager iostat iptables-save iscsiadm lsmod lsusb megacli multipath nft nvme openssl perccli64 proxmox-backup-client proxmox-boot-tool pve-firewall pve8to9 pvesr pvesubscription pveum pvs sas2ircu storcli64 timedatectl vgs lvs vmstat zarcstat zarcsummary"

MISSING_CORE=""
MISSING_OPTIONAL=""
{
  echo "# Tool inventory"
  echo "captured_at: $(date -Is 2>/dev/null || echo unknown)"
  echo
  echo "## Core tools (expected on any Proxmox VE host)"
  for tool in $CORE_TOOLS; do
    if have "$tool"; then
      echo "present  $tool  $(command -v "$tool")"
    else
      echo "MISSING  $tool  (core)"
      MISSING_CORE="$MISSING_CORE $tool"
    fi
  done
  echo
  echo "## Optional tools (absence is a finding, recorded per check)"
  for tool in $OPTIONAL_TOOLS; do
    if have "$tool"; then
      echo "present  $tool  $(command -v "$tool")"
    else
      echo "missing  $tool  (optional)"
      MISSING_OPTIONAL="$MISSING_OPTIONAL $tool"
    fi
  done
  echo
  if ! have perccli64 && ! have storcli64 && ! have megacli && ! have sas2ircu; then
    echo "FINDING: no RAID/HBA controller tool (perccli64, storcli64, megacli,"
    echo "sas2ircu) is installed. Controller model, operating mode (HBA/IT vs"
    echo "hardware RAID), cache policy and BBU state cannot be evidenced from"
    echo "this host; use iDRAC or install the vendor tool and re-run."
    echo
  fi
} >"$OUT/missing-tools.txt" 2>&1

{
  echo "# pve-host-audit v2 capture"
  echo "captured_at: $(date -Is 2>/dev/null || echo unknown)"
  echo "hostname: $(hostname -f 2>/dev/null || hostname 2>/dev/null || echo unknown)"
  echo "node: $NODE"
  echo "kernel: $(uname -r 2>/dev/null || echo unknown)"
  echo
  echo "See missing-tools.txt for the tool inventory. Checks that could not"
  echo "run are marked SKIPPED in their section file; a summary is appended"
  echo "to this README at the end of the audit."
  echo
} >"$OUT/README.txt" 2>&1

# 1. Platform, boot, packages
run platform pveversion -v
run platform uname -r
run platform lscpu
run_sh platform "grep -m1 '^flags' /proc/cpuinfo || echo 'no flags line in /proc/cpuinfo'"
run platform uptime
run_t platform 180 pve8to9 --full
run_file platform /proc/cmdline
run_sh platform "grep -m1 '^microcode' /proc/cpuinfo || echo 'no microcode line in /proc/cpuinfo'"
run_sh_tool platform proxmox-boot-tool 60 'proxmox-boot-tool status; echo; proxmox-boot-tool kernel list'
run platform efibootmgr -v
run_file platform /etc/default/grub
run_sh platform 'ls -l /boot 2>/dev/null || echo "/boot not listable"'
run_sh platform 'found=0; for f in /etc/apt/sources.list /etc/apt/sources.list.d/*.list /etc/apt/sources.list.d/*.sources; do [ -f "$f" ] && { found=1; echo "== $f =="; cat "$f"; echo; }; done; [ "$found" -eq 1 ] || echo "no apt source files found"; true'
run_t platform 120 apt list --upgradable
run_sh_tool platform pvesubscription 60 "pvesubscription get 2>/dev/null | sed -E '/^[Kk]ey[: ].*$/d' || echo 'pvesubscription get failed or no subscription'"
run_sh_tool platform pvesh 60 "pvesh get \"/nodes/$NODE/status\" --output-format json"

# 2. Cluster, HA, replication, watchdog
run cluster pvecm status
run cluster pvecm nodes
run_file cluster /etc/pve/corosync.conf redact
run cluster corosync-cfgtool -s
run_sh_tool cluster corosync-cmapctl 60 "corosync-cmapctl 2>/dev/null | grep -E 'runtime.config.totem.token|runtime.config.totem.consensus' || echo 'no totem token/consensus values found'"
run cluster ha-manager status
run cluster ha-manager config
run cluster pvesr status
run cluster pvesr list
run_file cluster /etc/pve/datacenter.cfg redact
run cluster systemctl status watchdog-mux --no-pager -l
run cluster systemctl status pve-ha-crm pve-ha-lrm --no-pager -l
run cluster systemctl status corosync-qdevice --no-pager -l
run_sh_tool cluster lsmod 60 "lsmod | grep -E 'softdog|wdt' || echo 'no watchdog modules loaded'"
run_sh cluster 'ls -l /dev/watchdog* 2>/dev/null || echo "no /dev/watchdog devices"'
run_file cluster /etc/default/pve-ha-manager

# 3. Storage layout, ZFS, ARC, multipath
run_file storage /etc/pve/storage.cfg redact
run storage pvesm status
# Full volume list per active storage; per-storage timeout, no line cap.
run_sh_tool storage pvesm 600 'pvesm status 2>/dev/null | awk "NR>1 && \$3==\"active\" {print \$1}" | while read -r s; do echo "== storage $s =="; timeout 60 pvesm list "$s" 2>/dev/null; echo "[exit $?]"; echo; done; true'
run storage lsblk -o NAME,SIZE,TYPE,FSTYPE,MODEL,ROTA,TRAN,PHY-SEC,LOG-SEC,MOUNTPOINT
run storage lsblk -o NAME,SERIAL,WWN,MODEL,SIZE,TRAN,PHY-SEC,LOG-SEC
run storage lsblk -o NAME,PARTUUID,UUID,PARTLABEL,LABEL
run_sh storage 'for d in /sys/block/*; do n=$(basename "$d"); case "$n" in loop*|ram*) continue;; esac; echo "== $n =="; for a in queue/rotational queue/scheduler queue/discard_max_bytes queue/discard_granularity queue/physical_block_size queue/logical_block_size device/model device/rev; do [ -f "$d/$a" ] && echo "$a: $(cat "$d/$a" 2>/dev/null)"; done; echo; done; true'
run storage findmnt
run storage df -hT
run storage pvs
run storage vgs
run storage lvs -a -o +data_percent,metadata_percent
run storage zfs version
run storage zpool status -v
run storage zpool status -x
run storage zpool list -v
run_sh_tool storage zpool 300 'for p in $(timeout 30 zpool list -H -o name 2>/dev/null); do echo "== pool $p =="; timeout 30 zpool get -H ashift,health,autotrim,autoexpand,feature@raidz_expansion "$p" 2>/dev/null; echo "[exit $?]"; echo; done; true'
run storage zfs list -o name,used,avail,recordsize,volblocksize,compression,sync
run_sh_tool storage zfs 300 'for p in $(timeout 30 zpool list -H -o name 2>/dev/null); do echo "== datasets $p =="; timeout 60 zfs list -r -H -o name,used,avail,recordsize,volblocksize,compression,sync "$p" 2>/dev/null; echo "[exit $?]"; echo; done; true'
run_sh_tool storage zfs 300 'for p in $(timeout 30 zpool list -H -o name 2>/dev/null); do echo "== snapshots $p =="; timeout 60 zfs list -t snapshot -r -H -o name,used,refer,creation,origin "$p" 2>/dev/null; echo "[exit $?]"; echo; done; true'
run_sh_tool storage zpool 300 'for p in $(timeout 30 zpool list -H -o name 2>/dev/null); do echo "== pool properties $p =="; timeout 30 zpool get all "$p" 2>/dev/null; echo; echo "== pool history $p (last 100 lines) =="; timeout 30 zpool history "$p" 2>/dev/null | tail -n 100; echo; done; true'
run storage zfs get -H encryption,encryptionroot,keylocation,keystatus
run_sh_tool storage zfs 300 'for p in $(timeout 30 zpool list -H -o name 2>/dev/null); do echo "== holds $p =="; timeout 30 zfs holds -r "$p" 2>/dev/null; echo "[exit $?]"; echo; done; true'
run storage zfs list -o name,used,avail,refer,usedbysnapshots,usedbydataset,usedbychildren,usedbyrefreservation
run_sh_tool storage zpool 60 'zpool import 2>/dev/null || echo "zpool import: no importable pools or command failed"'
run_file storage /etc/modprobe.d/zfs.conf
run_file storage /sys/module/zfs/parameters/zfs_arc_max
run_file storage /sys/module/zfs/parameters/zfs_arc_min
run_file storage /proc/spl/kstat/zfs/arcstats
run storage zarcsummary
run storage zarcstat
run storage zpool iostat -v 1 5
run storage multipath -ll
run storage iscsiadm -m session
run_file storage /etc/multipath.conf
run storage blkid
run_sh storage 'ls -l /dev/disk/by-id/ 2>/dev/null || echo "/dev/disk/by-id not present"'
run storage ceph -s
run storage ceph osd df tree

# 3b. ZED, scrub and trim scheduling
run_sh storage 'ls -la /etc/zfs/zed.d/ 2>/dev/null || echo "/etc/zfs/zed.d not present"'
run_file storage /etc/zfs/zed.d/zed.rc redact
run storage systemctl status zfs-zed --no-pager -l
run_sh_tool storage systemctl 60 'systemctl list-timers --all --no-pager 2>/dev/null | grep -iE "zfs|scrub|trim" || echo "no zfs/scrub/trim timers found"'
run_sh_tool storage systemctl 60 'systemctl list-unit-files --no-pager 2>/dev/null | grep -iE "zfs|scrub|trim" || echo "no zfs/scrub/trim units found"'
run_sh storage 'ls -la /etc/cron.d/ 2>/dev/null | grep -iE "zfs|scrub|trim" || echo "no zfs/scrub/trim cron entries in /etc/cron.d"'

# 4. Hardware, firmware, network adapters, SMART
run hardware lspci -nnk
run hardware dmidecode -t system
run hardware dmidecode -t memory
run hardware dmidecode -t bios
run hardware dmidecode -t processor
run_sh_tool hardware dmidecode 60 'dmidecode -t 9 2>/dev/null || echo "dmidecode slot data unavailable"'

# RAID/HBA controller detail — read-only "show" commands only.
# Absence of every controller tool is a prominent finding (see
# missing-tools.txt): controller mode cannot be evidenced from this host.
CONTROLLER_TOOL_PRESENT=0
for tool in storcli64 perccli64; do
  if have "$tool"; then
    CONTROLLER_TOOL_PRESENT=1
    run_t hardware 120 "$tool" show
    run_t hardware 120 "$tool" /call show all
    run_t hardware 120 "$tool" /call/eall/sall show all
    run_t hardware 120 "$tool" /call/vall show all
    run_t hardware 120 "$tool" /call/bbu show all
    run_t hardware 120 "$tool" /call/cv show all
  else
    skip hardware "$tool"
  fi
done
if have megacli; then
  CONTROLLER_TOOL_PRESENT=1
  run_t hardware 120 megacli -AdpAllInfo -aALL
  run_t hardware 120 megacli -PDList -aALL
  run_t hardware 120 megacli -LDInfo -Lall -aALL
  run_t hardware 120 megacli -AdpBbuCmd -aALL
else
  skip hardware megacli
fi
if have sas2ircu; then
  CONTROLLER_TOOL_PRESENT=1
  run_sh_tool hardware sas2ircu 120 'for i in 0 1 2 3; do timeout 30 sas2ircu "$i" DISPLAY 2>/dev/null && break; done; true'
else
  skip hardware sas2ircu
fi
if [ "$CONTROLLER_TOOL_PRESENT" -eq 0 ]; then
  note hardware "FINDING: no controller tool installed (perccli64/storcli64/megacli/sas2ircu all missing). Controller model/mode (HBA/IT vs hardware RAID), cache policy and BBU state are NOT evidenced by this report. Obtain via iDRAC or install the vendor tool and re-run."
fi

run hardware lsusb
run_sh_tool hardware ethtool 120 'for d in /sys/class/net/*; do n=$(basename "$d"); [ -e "$d/device" ] || continue; echo "== $n =="; timeout 15 ethtool -i "$n" 2>/dev/null; timeout 15 ethtool "$n" 2>/dev/null | grep -E "Speed:|Duplex:|Link detected:|Auto-negotiation:|Supported link modes:"; echo; done; true'
run hardware nvme list
run hardware smartctl --scan-open
# Per-disk timeouts; generous outer budget so every disk gets its turn.
run_sh_tool smart smartctl 900 'lsblk -dpno NAME,TYPE 2>/dev/null | while read -r dev type; do [ "$type" = "disk" ] || continue; case "$dev" in /dev/sd*|/dev/nvme*|/dev/vd*|/dev/hd*) ;; *) continue ;; esac; echo "== $dev =="; timeout 30 smartctl -x "$dev"; echo "[exit $?]"; echo; done; true'
run_sh_tool smart smartctl 900 'smartctl --scan-open 2>/dev/null | grep -i megaraid | while read -r dev dash dtype rest; do echo "== $dev -d $dtype (behind RAID controller) =="; timeout 30 smartctl -x -d "$dtype" "$dev"; echo "[exit $?]"; echo; done; true'
run hardware systemctl status smartd --no-pager -l
run_file hardware /etc/smartd.conf

# 5. Capacity, history, current utilization
run capacity free -h
run capacity swapon --show
run_sh capacity 'cat /proc/pressure/cpu /proc/pressure/io /proc/pressure/memory 2>/dev/null || echo "pressure stats unavailable"'
run capacity qm list
run capacity pct list
run_sh_tool capacity pvesh 60 'pvesh get /cluster/resources --output-format json'
run_sh_tool capacity pvesh 60 "pvesh get \"/nodes/$NODE/status\" --output-format json"
run_sh_tool capacity pvesh 60 "pvesh get \"/nodes/$NODE/rrddata\" --timeframe week --cf AVERAGE --output-format json"
run_sh_tool capacity pvesh 60 "pvesh get \"/nodes/$NODE/rrddata\" --timeframe month --cf MAX --output-format json"
run capacity vmstat 1 5
run capacity iostat -xz 1 5

# 6. Guest configuration and snapshot inventory
# Per-guest timeouts; outer budget sized for many guests.
run_sh_tool guests qm 900 'qm list 2>/dev/null | awk "NR>1{print \$1}" | while read -r id; do echo "== VM $id =="; timeout 15 qm config "$id" 2>/dev/null; echo "[exit $?]"; echo "-- snapshots --"; timeout 15 qm listsnapshot "$id" 2>/dev/null; echo "[exit $?]"; echo; done; true'
run_sh_tool guests pct 900 'pct list 2>/dev/null | awk "NR>1{print \$1}" | while read -r id; do echo "== CT $id =="; timeout 15 pct config "$id" 2>/dev/null; echo "[exit $?]"; echo "-- snapshots --"; timeout 15 pct listsnapshot "$id" 2>/dev/null; echo "[exit $?]"; echo; done; true'

# 7. Network configuration and timing
run network ip -br link
run network ip -br addr
run network ip -s link
run network ip link show
run network ip -d link show
run network bridge link show
run network bridge vlan show
run_sh network 'found=0; for f in /proc/net/bonding/*; do [ -f "$f" ] && { found=1; echo "== $f =="; cat "$f"; echo; }; done; [ "$found" -eq 1 ] || echo "no bond interfaces (/proc/net/bonding empty)"; true'
run network ip route
run network ip -6 route
run_file network /etc/network/interfaces
run_sh network 'found=0; for f in /etc/network/interfaces.d/*; do [ -f "$f" ] && { found=1; echo "== $f =="; cat "$f"; echo; }; done; [ "$found" -eq 1 ] || echo "no files in /etc/network/interfaces.d"; true'
run_file network /etc/hosts
run_file network /etc/resolv.conf
run network timedatectl
run network chronyc tracking
run network chronyc sources -v

# 8. Backup configuration and scheduler state
run_file backup /etc/pve/jobs.cfg redact
run_file backup /etc/pve/vzdump.cron
run_sh_tool backup pvesh 60 'pvesh get /cluster/backup --output-format json 2>/dev/null || echo "backup job query failed"'
run_sh_tool backup pvesh 60 'pvesh get /cluster/backup-info --output-format json 2>/dev/null || echo "backup-info query failed"'
run_sh_tool backup pvesh 120 "pvesh get \"/nodes/$NODE/tasks\" --limit 100 --output-format json 2>/dev/null || pvesh get \"/nodes/$NODE/tasks\" --output-format json 2>/dev/null || echo 'task history query failed'"
run backup systemctl status pvescheduler --no-pager -l
run_sh_tool backup journalctl 60 'journalctl -u pvescheduler -n 200 --no-pager 2>/dev/null || echo "pvescheduler journal unavailable"'
run backup proxmox-backup-client --version

# 9. Security configuration, certificates, notifications, users/ACLs
run security pve-firewall status
run security systemctl status proxmox-firewall --no-pager -l
run_sh security "found=0; for f in /etc/pve/firewall/*.fw /etc/pve/nodes/$NODE/host.fw; do [ -f \"\$f\" ] && { found=1; echo \"== \$f ==\"; cat \"\$f\"; echo; }; done; [ \"\$found\" -eq 1 ] || echo 'no firewall .fw files found'; true"
run security iptables-save
run security nft list ruleset
run_sh_tool security journalctl 60 'journalctl -u pve-firewall -u proxmox-firewall -n 200 --no-pager 2>/dev/null || echo "firewall journal unavailable"'
run_sh_tool security openssl 60 'for f in /etc/pve/local/pve-ssl.pem /etc/pve/pve-root-ca.pem; do if [ -f "$f" ]; then echo "== $f =="; timeout 15 openssl x509 -noout -subject -issuer -dates -in "$f"; echo "[exit $?]"; echo; else echo "SKIPPED: $f not present (file missing)"; echo; fi; done; true'
run_file security /etc/pve/notifications.cfg redact
run security ss -lntup
# Users, groups, ACLs, roles, realms, API tokens (IDs only; token secrets are
# only shown at creation time and are never captured here).
run security pveum user list
run security pveum group list
run security pveum acl list
run security pveum role list
run security pveum realm list
run_sh_tool security pveum 300 'pveum user list --output-format json 2>/dev/null | grep -o "\"userid\"[[:space:]]*:[[:space:]]*\"[^\"]*\"" | sed -E "s/.*\"([^\"]+)\"$/\1/" | while read -r u; do echo "== tokens for $u =="; timeout 15 pveum user token list "$u" 2>/dev/null; echo "[exit $?]"; echo; done; true'

# 9b. Running/enabled services and scheduled-task inventory (names only)
run services systemctl list-units --type=service --state=running --no-pager
run services systemctl list-unit-files --type=service --state=enabled --no-pager
run_sh services 'ls -la /etc/cron.d /etc/cron.daily /etc/cron.hourly /etc/cron.weekly /etc/cron.monthly 2>/dev/null; ls -l /etc/crontab 2>/dev/null || echo "no /etc/crontab"; systemctl list-timers --all --no-pager 2>/dev/null || echo "systemctl list-timers failed"; true'

# 10. Recent errors and failed units
run_t errors 120 journalctl -p err --since "30 days ago" --no-pager -n 500
run_t errors 120 journalctl -k -p warning --since "30 days ago" --no-pager -n 500
run_sh_tool errors dmesg 60 'dmesg -T 2>/dev/null | tail -n 300 || echo "dmesg unavailable"'
run errors systemctl --failed --no-pager

# --- Summary, integrity manifest, archive -----------------------------------
{
  echo "## Audit summary"
  echo "checks_attempted: $CHECKS_ATTEMPTED"
  echo "checks_nonzero_exit: $CHECKS_NONZERO (includes legitimately inactive/absent services; see section files)"
  echo "checks_skipped: $CHECKS_SKIPPED (missing tool or file; each is marked SKIPPED in its section file)"
  echo "missing_core_tools:${MISSING_CORE:- none}"
  echo "missing_optional_tools:${MISSING_OPTIONAL:- none}"
  echo "finished_at: $(date -Is 2>/dev/null || echo unknown)"
} >>"$OUT/README.txt" 2>&1

echo "Audit summary for $NODE:"
echo "  checks attempted:    $CHECKS_ATTEMPTED"
echo "  checks non-zero:     $CHECKS_NONZERO"
echo "  checks skipped:      $CHECKS_SKIPPED"
echo "  missing core tools:  ${MISSING_CORE:-none}"
echo "  missing optional:    ${MISSING_OPTIONAL:-none}"
echo "  (details: missing-tools.txt and SKIPPED lines in section files)"

if have sha256sum; then
  ( cd "$OUT" && sha256sum -- *.txt > SHA256SUMS.txt ) 2>/dev/null \
    || echo "WARNING: could not create SHA256SUMS.txt manifest; report files are still in $OUT"
else
  echo "SKIPPED: sha256sum not installed — no integrity manifest created"
fi

if have tar; then
  if tar czf "$OUT.tar.gz" -C /root "$(basename "$OUT")"; then
    echo "Report: $OUT.tar.gz"
  else
    echo "WARNING: tar failed; unarchived report remains in $OUT"
  fi
else
  echo "SKIPPED: tar not installed — unarchived report remains in $OUT"
fi

# The audit ran to completion; individual check failures/skips are reported
# above and in the section files, and do not fail the script.
exit 0
