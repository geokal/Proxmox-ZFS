#!/usr/bin/env bash
# pve-host-audit-v2.sh — read-only Proxmox VE host inventory.
# Run as root on EVERY node. Changes nothing on the host; writes only its own
# report directory under /root.
#
# Evidence mapping:
#   Architecture Feasibility Assessment (Document 1) §3, §7, §9, §11, §12
#   Migration Plan and UAT Programme (Document 2) §6, §14
#
# Secrets are deliberately not captured: private keys and subscription key
# material are excluded from this report.

set -u
export LC_ALL=C
[ "$(id -u)" -eq 0 ] || { echo "Run as root" >&2; exit 1; }
umask 077

NODE=$(hostname -s)
export NODE
OUT=$(mktemp -d "/root/pve-audit-${NODE}-XXXXXX") || exit 1

have() { command -v "$1" >/dev/null 2>&1; }

# run <report-file> <command...> — missing or hanging commands are recorded, not fatal.
run() {
  local name=$1; shift
  {
    echo "\$ $*"
    timeout 60 "$@"
    echo "[exit $?]"
    echo
  } >>"$OUT/$name.txt" 2>&1
}

# run_sh <report-file> <shell> — compound read-only commands (loops, filters).
run_sh() {
  local name=$1; shift
  local cmd=$1
  {
    echo "\$ $cmd"
    timeout 60 bash -c "$cmd"
    echo "[exit $?]"
    echo
  } >>"$OUT/$name.txt" 2>&1
}

{
  echo "# pve-host-audit v2 capture"
  echo "captured_at: $(date -Is)"
  echo "hostname: $(hostname -f 2>/dev/null || hostname)"
  echo "node: $NODE"
  echo "kernel: $(uname -r)"
  echo
} >"$OUT/README.txt"

# 1. Platform, boot, packages
run platform pveversion -v
run platform uname -r
run platform lscpu
run platform uptime
if have pve8to9; then run platform pve8to9 --full; fi
run platform cat /proc/cmdline
run_sh platform "grep -m1 '^microcode' /proc/cpuinfo || true"
run_sh platform 'if command -v proxmox-boot-tool >/dev/null 2>&1; then proxmox-boot-tool status; echo; proxmox-boot-tool kernel list; else echo "proxmox-boot-tool not installed"; fi'
if have efibootmgr; then run platform efibootmgr -v; fi
run platform cat /etc/default/grub
run_sh platform 'ls -l /boot 2>/dev/null || true'
run_sh platform 'for f in /etc/apt/sources.list /etc/apt/sources.list.d/*.list /etc/apt/sources.list.d/*.sources; do [ -f "$f" ] && { echo "== $f =="; cat "$f"; echo; }; done; true'
run platform apt list --upgradable
run_sh platform "pvesubscription get 2>/dev/null | sed -E '/^[Kk]ey[: ].*$/d' || true"

# 2. Cluster, HA, replication, watchdog
run cluster pvecm status
run cluster pvecm nodes
run cluster cat /etc/pve/corosync.conf
run cluster corosync-cfgtool -s
run_sh cluster "corosync-cmapctl 2>/dev/null | grep -E 'runtime.config.totem.token|runtime.config.totem.consensus' || true"
run cluster ha-manager status
run cluster ha-manager config
run cluster pvesr status
run cluster pvesr list
run cluster cat /etc/pve/datacenter.cfg
run cluster systemctl status watchdog-mux --no-pager -l
run cluster systemctl status pve-ha-crm pve-ha-lrm --no-pager -l
run cluster systemctl status corosync-qdevice --no-pager -l
run_sh cluster "lsmod | grep -E 'softdog|wdt' || true"
run_sh cluster 'ls -l /dev/watchdog* 2>/dev/null || true'
run cluster cat /etc/default/pve-ha-manager

# 3. Storage layout, ZFS, ARC, multipath
run storage cat /etc/pve/storage.cfg
run storage pvesm status
run_sh storage 'pvesm status 2>/dev/null | awk "NR>1 && \$3==\"active\" {print \$1}" | while read -r s; do echo "== storage $s =="; pvesm list "$s" 2>/dev/null | head -n 500; echo; done; true'
run storage lsblk -o NAME,SIZE,TYPE,FSTYPE,MODEL,ROTA,TRAN,PHY-SEC,LOG-SEC,MOUNTPOINT
run storage lsblk -o NAME,SERIAL,WWN,MODEL,SIZE,TRAN,PHY-SEC,LOG-SEC
run storage findmnt
run storage df -hT
run storage pvs
run storage vgs
run storage lvs -a -o +data_percent,metadata_percent
run storage zfs version
run storage zpool status -v
run storage zpool status -x
run storage zpool list -v
run_sh storage 'for p in $(zpool list -H -o name 2>/dev/null); do echo "== pool $p =="; zpool get -H ashift,health,autotrim,autoexpand,feature@raidz_expansion "$p" 2>/dev/null; echo; done; true'
run storage zfs list -o name,used,avail,recordsize,volblocksize,compression,sync
run_sh storage 'for p in $(zpool list -H -o name 2>/dev/null); do echo "== datasets $p =="; zfs list -r -H -o name,used,avail,recordsize,volblocksize,compression,sync "$p" 2>/dev/null; echo; done; true'
run_sh storage 'for p in $(zpool list -H -o name 2>/dev/null); do echo "== snapshots $p =="; zfs list -t snapshot -r -H -o name,used,refer,creation,origin "$p" 2>/dev/null; echo; done; true'
run_sh storage 'for p in $(zpool list -H -o name 2>/dev/null); do echo "== pool properties $p =="; zpool get all "$p" 2>/dev/null; echo; echo "== pool history $p =="; zpool history "$p" 2>/dev/null | tail -n 100; echo; done; true'
run storage zfs get -H encryption,encryptionroot,keylocation,keystatus
run_sh storage 'for p in $(zpool list -H -o name 2>/dev/null); do echo "== holds $p =="; zfs holds -r "$p" 2>/dev/null; echo; done; true'
run storage zfs list -o name,used,avail,refer,usedbysnapshots,usedbydataset,usedbychildren,usedbyrefreservation
run_sh storage 'zpool import 2>/dev/null || true'
run storage cat /etc/modprobe.d/zfs.conf
run storage cat /sys/module/zfs/parameters/zfs_arc_max
run storage cat /sys/module/zfs/parameters/zfs_arc_min
run storage cat /proc/spl/kstat/zfs/arcstats
if have zarcsummary; then run storage zarcsummary; fi
if have zarcstat; then run storage zarcstat; fi
run storage zpool iostat -v 1 5
run storage multipath -ll
if have iscsiadm; then run storage iscsiadm -m session; fi
run storage cat /etc/multipath.conf
run storage blkid
run_sh storage 'ls -l /dev/disk/by-id/ 2>/dev/null || true'
run storage ceph -s
run storage ceph osd df tree

# 4. Hardware, firmware, network adapters, SMART
run hardware lspci -nnk
run hardware dmidecode -t system
run hardware dmidecode -t memory
run hardware dmidecode -t bios
run hardware dmidecode -t processor
run_sh hardware 'dmidecode -t 9 2>/dev/null || true'
for tool in storcli64 perccli64 megacli sas2ircu; do
  if have "$tool"; then
    case "$tool" in
      storcli64|perccli64) run hardware "$tool" show ;;
      megacli) run hardware "$tool" -AdpAllInfo -aALL ;;
      sas2ircu) run_sh hardware 'for i in 0 1 2 3; do sas2ircu "$i" DISPLAY 2>/dev/null && break; done; true' ;;
    esac
  fi
done
if have lsusb; then run hardware lsusb; fi
if have ethtool; then
  run_sh hardware 'for d in /sys/class/net/*; do n=$(basename "$d"); [ -e "$d/device" ] || continue; echo "== $n =="; ethtool -i "$n" 2>/dev/null; ethtool "$n" 2>/dev/null | grep -E "Speed:|Duplex:|Link detected:|Auto-negotiation:|Supported link modes:"; echo; done; true'
fi
if have nvme; then run hardware nvme list; fi
run hardware smartctl --scan-open
run_sh smart 'lsblk -dpno NAME,TYPE 2>/dev/null | while read -r dev type; do [ "$type" = "disk" ] || continue; case "$dev" in /dev/sd*|/dev/nvme*|/dev/vd*|/dev/hd*) ;; *) continue ;; esac; echo "== $dev =="; timeout 30 smartctl -x "$dev"; echo "[exit $?]"; echo; done'
run_sh smart 'smartctl --scan-open 2>/dev/null | grep -i megaraid | while read -r dev dash dtype rest; do echo "== $dev -d $dtype (behind RAID controller) =="; timeout 30 smartctl -x -d "$dtype" "$dev"; echo "[exit $?]"; echo; done; true'
run hardware systemctl status smartd --no-pager -l
run_sh hardware 'cat /etc/smartd.conf 2>/dev/null || true'

# 5. Capacity, history, current utilization
run capacity free -h
run capacity swapon --show
run capacity cat /proc/pressure/cpu /proc/pressure/io /proc/pressure/memory
run capacity qm list
run capacity pct list
run capacity pvesh get /cluster/resources --output-format json
run capacity pvesh get "/nodes/$NODE/rrddata" --timeframe week --cf AVERAGE --output-format json
run capacity pvesh get "/nodes/$NODE/rrddata" --timeframe month --cf MAX --output-format json
if have vmstat; then run capacity vmstat 1 5; fi
if have iostat; then run capacity iostat -xz 1 5; fi

# 6. Guest configuration and snapshot inventory
run_sh guests 'for id in $(qm list 2>/dev/null | awk "NR>1{print \$1}"); do echo "== VM $id =="; qm config "$id" 2>/dev/null; echo; echo "-- snapshots --"; qm listsnapshot "$id" 2>/dev/null; echo; done; true'
run_sh guests 'for id in $(pct list 2>/dev/null | awk "NR>1{print \$1}"); do echo "== CT $id =="; pct config "$id" 2>/dev/null; echo; echo "-- snapshots --"; pct listsnapshot "$id" 2>/dev/null; echo; done; true'

# 7. Network configuration and timing
run network ip -br link
run network ip -br addr
run network ip -s link
run network ip link show
run network ip route
run network ip -6 route
run network cat /etc/network/interfaces
run_sh network 'for f in /etc/network/interfaces.d/*; do [ -f "$f" ] && { echo "== $f =="; cat "$f"; echo; }; done; true'
run network cat /etc/hosts
run network cat /etc/resolv.conf
run network timedatectl
if have chronyc; then
  run network chronyc tracking
  run network chronyc sources -v
fi

# 8. Backup configuration and scheduler state
run backup cat /etc/pve/jobs.cfg
run backup cat /etc/pve/vzdump.cron
run_sh backup 'pvesh get /cluster/backup --output-format json 2>/dev/null || true'
run_sh backup 'pvesh get /cluster/backup-info --output-format json 2>/dev/null || true'
run backup systemctl status pvescheduler --no-pager -l
run_sh backup 'journalctl -u pvescheduler -n 200 --no-pager 2>/dev/null || true'
if have proxmox-backup-client; then run backup proxmox-backup-client --version; fi

# 9. Security configuration, certificates, notifications
run security pve-firewall status
run security systemctl status proxmox-firewall --no-pager -l
run_sh security 'for f in /etc/pve/firewall/*.fw /etc/pve/nodes/$NODE/host.fw; do [ -f "$f" ] && { echo "== $f =="; cat "$f"; echo; }; done; true'
if have iptables-save; then run security iptables-save; fi
if have nft; then run security nft list ruleset; fi
run_sh security 'journalctl -u pve-firewall -u proxmox-firewall -n 200 --no-pager 2>/dev/null || true'
if have openssl; then
  run_sh security 'for f in /etc/pve/local/pve-ssl.pem /etc/pve/pve-root-ca.pem; do [ -f "$f" ] && { echo "== $f =="; openssl x509 -noout -subject -issuer -dates -in "$f"; echo; }; done; true'
fi
run security cat /etc/pve/notifications.cfg
run security ss -lntup

# 9b. Running/enabled services and scheduled-task inventory (names only)
run services systemctl list-units --type=service --state=running --no-pager
run services systemctl list-unit-files --type=service --state=enabled --no-pager
run_sh services 'ls -la /etc/cron.d /etc/cron.daily /etc/cron.hourly /etc/cron.weekly /etc/cron.monthly 2>/dev/null; ls -l /etc/crontab 2>/dev/null; systemctl list-timers --all --no-pager 2>/dev/null; true'

# 10. Recent errors and failed units
run errors journalctl -p err --since "30 days ago" --no-pager -n 500
run errors journalctl -k -p warning --since "30 days ago" --no-pager -n 500
run_sh errors 'dmesg -T 2>/dev/null | tail -n 300 || true'
run errors systemctl --failed --no-pager

tar czf "$OUT.tar.gz" -C /root "$(basename "$OUT")" && echo "Report: $OUT.tar.gz"
