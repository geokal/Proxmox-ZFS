# Proxmox VE ZFS Cross-Check Report

**Document ID:** INFRA-REV-PVE-ZFS-001  
**Document title:** Proxmox VE ZFS Cross-Check Report  
**Programme:** Proxmox VE + ZFS Production Migration  
**Revision:** 0.1  
**Date:** 28 December 2026  
**Status:** Review report only — no changes to the assessed documents were made  
**Scope:** Cross-check of the committed project documents and `pve-host-audit-v2.sh` against the installed project skills (`.agents/skills/`) and official Proxmox VE / Proxmox Backup Server / OpenZFS sources.

---

## 0. What was checked

**Repository root:** `C:\Users\bigbu\source\repos\Proxmox-ZFS\`

**Documents reviewed**

- `Architecture Feasibility Assessment.md` (2,286 lines, Rev 0.5)
- `Proxmox VE and ZFS Migration Plan and UAT Programme.md` (1,281 lines, Rev 0.5)
- `Proxmox VE Environment Baseline.md` (124 lines, Rev 0.2)
- `Proxmox VE ZFS Evaluation Observations.md` (95 lines, Rev 0.1)
- `Proxmox VE ZFS Migration Gates Review.md` (69 lines, Rev 0.1)
- `Proxmox VE ZFS Migration Plan Report.md` (134 lines, Rev 0.1)
- `pve-host-audit-v2.sh` (199 lines)

**Knowledge sources used for cross-checking (read 2026-12-28)**

- Project skills in `C:\Users\bigbu\source\repos\Proxmox-ZFS\.agents\skills\`, primarily:
  - `proxmox\SKILL.md`, `proxmox\references\{architecture,best-practices,diagnostics,encryption,pqc-security}.md`
  - `devops-proxmox\references\{storage-model,backup-pbs,ha-crs,upgrade-migration,safe-change-protocol}.md`
  - `devops-storage-backup\references\{zfs-pools-datasets,zfs-snapshots-replication,zfs-destructive-ops,capacity-smart-monitoring}.md`, `templates\zfs-snapshot-policy.md`, `templates\zfs-snapshot-replicate.sh`
- Official sources fetched directly:
  - Proxmox VE 9.3.1 Storage docs: `https://pve.proxmox.com/pve-docs/chapter-pvesm.html` (version 9.3.1, Wed Nov 25 2026)
  - Proxmox VE 9.3.1 Storage Replication: `https://pve.proxmox.com/pve-docs/chapter-pvesr.html`
  - Proxmox VE 9.3.1 Cluster Manager: `https://pve.proxmox.com/pve-docs/chapter-pvecm.html`
  - Proxmox VE 9.3.1 High Availability: `https://pve.proxmox.com/pve-docs/chapter-ha-manager.html`
  - Proxmox VE wiki *ZFS on Linux*: `https://pve.proxmox.com/wiki/ZFS_on_Linux` (last edited 25 Nov 2026)
  - Proxmox Backup Server docs: `https://pbs.proxmox.com/docs/` (4.2.16-3, 21 Dec 2026)
  - OpenZFS `zpool-features(7)`: `https://openzfs.github.io/openzfs-docs/man/master/7/zpool-features.7.html`
  - OpenZFS GitHub PRs #17712 (`zarcstat`/`zarcsummary` rename), #14876 (`special_small_blocks` for zvols), #17505 (special vdevs as ZIL)

**No files were modified by the review itself.** At the time of the review, `git status --short` showed only `?? .agents/`.

---

## 1. Executive result

The documents are unusually well-researched: almost every Proxmox version, timing, quorum, ARC, replication and OpenZFS claim checked against the official 9.3.1 documentation and the installed skills is **correct**. However, the review found:

- **9 concrete inconsistencies or document/script defects**, including two with direct operational impact (capacity percentage method; missing per-guest firewall evidence in the audit script) and two internal contradictions (VM 8 disk layout; GitLab missing from the baseline).
- **14 gaps** where the documents (especially Document 2's Phase 2, 6 and 7 checklists) omit ZFS-specific controls the installed skills identify as critical: GRUB/`zpool upgrade`, `proxmox-boot-tool`, ARC min/max verification, swap on ZFS, native ZFS encryption status, ZED/scrub/SMART alert thresholds, kernel pin check, join overwrites `/etc/pve`, and missing UAT negative tests.
- **24 edge cases** worth adding to the runbook/UAT.
- **A list of best practices already correctly captured** (verified, with sources).

---

## 2. Inconsistencies and defects (with exact locations and fixes)

### INC-01 — Wrong cross-reference: "Document 1 §4.2" should be §4.3 (Low)

**Locations (four occurrences):**

- `Proxmox VE Environment Baseline.md:41` — "The architecture baseline states that ZFS on hardware RAID is not supported (Document 1 §4.2)."
- `Proxmox VE Environment Baseline.md:100` — "Hardware RAID10 on the HDD sets cannot be treated as a supported ZFS target under Document 1 §4.2."
- `Proxmox VE ZFS Evaluation Observations.md:33` — "ZFS on hardware RAID is not supported (Document 1 §4.2)"
- `Proxmox VE ZFS Migration Plan Report.md:31` — "Hardware RAID10 cannot sit under ZFS (Document 1 §4.2)."

**Evidence:** In `Architecture Feasibility Assessment.md`, §4.2 is "Security and patch baseline" (line 276). The ZFS baseline is **§4.3** at line 305, and the statement is at line 320: "ZFS on top of hardware RAID is not a supported design."

**Impact:** A reader following the reference lands on the CVE/advisory section, not the ZFS hardware rule. Low technical impact, but it breaks the cross-document traceability the programme relies on.

**Fix:** Change all four to `Document 1 §4.3`.

---

### INC-02 — VM 8 disk layout contradicts itself (Medium)

**Location:**

- `Proxmox VE Environment Baseline.md:64`: `| VM 8 | VM | pve4 | Ubuntu 22.04 LTS | 4 cores (host) | 4 GB (balloon=0) | 500 GB |`
- `Proxmox VE Environment Baseline.md:73`: "VM 8 is listed with a single 500 GB disk, whereas VM 3 and VM 7 list 60 GB EXT4 plus 500 GB XFS."
- `Proxmox VE Environment Baseline.md:123`: "VM 8 disk layout (**60 GB EXT4 volume**), VM 11 placement, unspecified CPU types and ballooning, firewall/gateway release and HA."

**Evidence:** Line 64 and line 73 say one 500 GB disk. Line 123 says 60 GB EXT4 volume (the layout of VM 3/VM 7). `Proxmox VE ZFS Migration Plan Report.md:78` and `:127` also list "VM 8 disk layout" as unresolved.

**Impact:** Affects capacity/per-guest storage planning, snapshot space estimates, and the "database guests" placement analysis.

**Fix:** Replace line 123 with: `VM 8 disk layout (single 500 GB disk per the table; filesystem/partitioning not supplied)`.

---

### INC-03 — GitLab is a core workload in Documents 1/2 but absent from the Baseline (Medium)

**Location:**

- `Proxmox VE Environment Baseline.md:27` lists the service context: "MongoDB replica set / cluster, Command Platform services (primary and standby), media services, a firewall/gateway, a Proxmox Backup Server, and supporting mapping and TURN services." GitLab is not mentioned anywhere in the baseline (grep for `GitLab` → 0 hits).
- `Architecture Feasibility Assessment.md:107` ("MongoDB, GitLab, web applications"), `:116` ("GitLab." under included workloads), `:1042`–`:1065` (§10.2 GitLab), `:1625` (UAT-23 GitLab backup and restore).
- `Proxmox VE and ZFS Migration Plan and UAT Programme.md:285`–`:293` (§6.5 GitLab dependencies), `:883` (UAT-23).
- `Proxmox VE ZFS Migration Gates Review.md:31` explicitly notes: "GitLab is not evidenced in the baseline".

**Also:** "Command Platform" appears only in the baseline (line 27) and is never mentioned in Documents 1 or 2, so workload names are not aligned between documents.

**Impact:** One documented workload (GitLab) has no guest mapping in the baseline, so it is unknown which of VM 1–VM 11 hosts it, what its storage dependencies are, or whether the derived per-host capacity table includes it. UAT-23 and §10.2 cannot be executed against a defined guest.

**Fix:** Either add GitLab to the baseline service context and guest table (guest ID, host, disk, OS, backup dependency), or explicitly remove GitLab and UAT-23 from Documents 1/2. Reconcile "Command Platform" naming across all documents.

---

### INC-04 — Wrong expansion of "CRS" (Low, terminology)

**Location:** `Architecture Feasibility Assessment.md:949`:

> "Proxmox VE 9.2 added the CRS (**Controlled Rebalance of Services**) automatic rebalancer, disabled by default (threshold 30%, hold 3 rounds, margin 10%)."

**Evidence:** Official HA Manager 9.3.1 documentation defines **CRS = Cluster Resource Scheduler**: "The Cluster Resource Scheduler (CRS) is responsible for selecting new node placements for HA resources and keeping HA resources on their allowed nodes."

**What is correct in the same bullet:** PVE 9.2 added the automatic load balancer/rebalancer (default `ha-auto-rebalance` off), with imbalance threshold default 30%, improvement margin 10%, hold duration 3 rounds; PVE 9.3 added negative node-affinity rules, HA maintenance mode in the GUI and memory-aware load balancing. Verified against the official HA docs and 9.3 release notes.

**Fix:** Replace `CRS (Controlled Rebalance of Services)` with `CRS (Cluster Resource Scheduler)`.

---

### INC-05 — VM 10 "Ubuntu 22.04 LTS / PBS" conflicts with the PBS 4.2 baseline (Medium)

**Location:**

- `Proxmox VE Environment Baseline.md:66`: `VM 10 | VM | pve4 | Ubuntu 22.04 LTS / PBS | ...`
- `Proxmox VE Environment Baseline.md:74`: "PBS is normally Debian-based, so the actual release and guest OS must be confirmed."

**Evidence:**

- `devops-proxmox/references/install-repositories.md:22` records PBS **4.2** as Debian **13.4**, kernel 7.0, ZFS 2.4.1 (released 2026-04-29).
- Official PBS documentation (`https://pbs.proxmox.com/docs/`, version 4.2.16-3) says the installer includes "Complete operating system (Debian Linux, 64-bit)" and its package repositories are `trixie`.
- PBS docs also state installing PBS directly on the hypervisor is "not recommended" and that a separate physical server is safer.

**Impact:** Backup design, encryption key handling, restore tests (UAT-19/UAT-20) and S3/retention assumptions depend on the actual PBS version. If VM 10 really runs Ubuntu 22.04 it is either an older/unsupported PBS, mislabelled, or PBS is elsewhere.

**Fix:** Confirm with `proxmox-backup-manager versions` on VM 10 and record the actual OS/version. If it is PBS 4.2, expect Debian 13 (Trixie). Add this to Document 2 §6.2 and Phase 1 exit criteria.

---

### INC-06 — Capacity percentages use raw reported capacity, and the 80% threshold is looser than skill guidance (High/Medium)

**Location:**

- `Proxmox VE Environment Baseline.md:80`–`:89`: derived provisioned shares — pve1 ≈ 26%, pve2 ≈ 5%, pve3 ≈ 66%, pve4 ≈ 72%, total ≈ 40% — calculated against "Reported usable capacity" (480 GB SSD mirror + ≈ 2.2 TB RAID10 = ≈ 2.68 TB; ≈ 2.2 TB on pve3/pve4; total ≈ 9.76 TB).
- `Proxmox VE Environment Baseline.md:34`: "Aggregate capacity looks sufficient initially, but per-host balance is uneven".
- `Architecture Feasibility Assessment.md:682`: "A practical planning threshold is to begin capacity review before a pool approaches 80% utilization."
- `Architecture Feasibility Assessment.md:1779`, `Proxmox VE and ZFS Migration Plan and UAT Programme.md:463` and `:1004`: "Proposed review threshold: 80%".

**Evidence:**

- `devops-storage-backup/references/capacity-smart-monitoring.md:18` sets ZFS pool capacity **warn 75% / critical 85%**; `devops-storage-backup/SKILL.md` "DON'T" includes "Fill a pool or Ceph cluster above 80-85 percent".
- Official Proxmox VE storage docs warn: "If a storage runs full, all guests using volumes on that storage receive IO errors. This can cause file system inconsistencies and may corrupt your data."
- ZFS consumes space beyond guest provisioned bytes (pool slop, metadata, compression/parity effects, snapshots, replication snapshots). The baseline's shares are provisioned disk / raw reported usable, not ZFS-usable space after overhead and snapshots.

**Impact:** pve4 at ≈72% raw is just below the 75% warning threshold; with ZFS overhead and snapshot/replication growth it is likely at or above 75% in practice. The statement "Aggregate capacity looks sufficient initially" and the 80% trigger could lead to an optimistic capacity decision. The baseline also does not account for the PBS datastore being on VM 10's disk inside pve4.

**Fix:**

1. Add a note to `Proxmox VE Environment Baseline.md` §5 that the shares are **raw provisioned vs. reported usable** and exclude ZFS overhead.
2. Adopt dual thresholds: **75% warning**, **85% critical**, with 80% as review trigger.
3. Recompute per-host shares against post-ZFS usable capacity and with snapshot/replication growth; add a "failure-state capacity" column including HA failover.

---

### INC-07 — Citing `forum.proxmox.com` conflicts with the installed skill's source policy (Low)

**Location:**

- `Architecture Feasibility Assessment.md:296` references `https://forum.proxmox.com/forums/security-advisories.26/`
- `Architecture Feasibility Assessment.md:2198` reference entry "Proxmox VE security advisories (forum)"

**Evidence:** `proxmox/SKILL.md` (`## Official Vendor Sources`) says: "Cite and fetch only these domains for Proxmox VE; anything else needs owner vetting (**forum.proxmox.com is a forum: never cite**)." Allowed domains are `pve.proxmox.com`, `pbs.proxmox.com`, `pdm.proxmox.com`, `www.proxmox.com`, `www.debian.org`.

**Impact:** Source-quality/policy inconsistency, not a technical error. Proxmox does publish advisories there; the citation style conflicts with the project's own skill rule.

**Fix:** Cite the PSA advisory IDs and official Proxmox pages (or label the forum as a vendor announcement, not independent documentation). Prefer `https://pve.proxmox.com/wiki/Security_Reporting` plus PSA identifiers.

---

### INC-08 — Audit script misses per-guest firewall files and `proxmox-firewall` status, although the docs require them (Medium)

**Location:**

- `pve-host-audit-v2.sh:183`: `run_sh security 'for f in /etc/pve/firewall/cluster.fw /etc/pve/nodes/$NODE/host.fw; do ...'`
- `pve-host-audit-v2.sh:182`: only `pve-firewall status`; no `proxmox-firewall` status.
- `Architecture Feasibility Assessment.md:1207`–`:1215` requires exporting and reviewing all existing firewall rules, security-group references, ICMP rules, and testing IPv4/IPv6; `:1224` gives `systemctl status proxmox-firewall && nft list ruleset`.
- `Proxmox VE ZFS Evaluation Observations.md:57` says the script captures "firewall configs" (implying complete coverage).

**Evidence:** Proxmox stores cluster-wide firewall rules/security groups in `/etc/pve/firewall/cluster.fw`, host rules in `/etc/pve/nodes/<node>/host.fw`, and **per-guest rules in `/etc/pve/firewall/<vmid>.fw`**. The script captures only the first two.

**Impact:** The 9.3 firewall validation requirement (previously ignored rules now taking effect; security groups >18 chars rejected; per-guest rules may start filtering traffic) cannot be fully reviewed from the audit output.

**Fix:** In `pve-host-audit-v2.sh` replace line 183 with a loop over `/etc/pve/firewall/*.fw` (plus `/etc/pve/nodes/$NODE/host.fw`) and add:

```bash
run security systemctl status proxmox-firewall --no-pager -l
```

---

### INC-09 — Disk serial anomalies are not tracked as a Phase 0 exit criterion (Medium)

**Location:**

- `Proxmox VE Environment Baseline.md:43`: "The supplied disk serial lists include a missing HDD entry on pve1 and two serials duplicated between pve1 and pve2. These asset-level details are omitted here but must be reconciled before migration planning."
- `Proxmox VE and ZFS Migration Plan and UAT Programme.md:197`–`:214` (§6.2 inventory) and `:324`–`:334` (§6.7 exit criteria) do not mention serial reconciliation or `/dev/disk/by-id` mapping.
- `Proxmox VE ZFS Migration Gates Review.md:49`: "No free-bay or spare-disk evidence is supplied."

**Evidence:** `devops-storage-backup/references/zfs-pools-datasets.md:33` and `:76` insist on stable `/dev/disk/by-id/...` names ("Using `/dev/sdX` names → names change at reboot" is a listed common mistake).

**Impact:** If serial lists are wrong or duplicated across hosts, by-id selection, disk replacement, SMART-to-bay mapping and inventory evidence may be wrong.

**Fix:** Add to Document 2 Phase 0 §6.2 and §6.7: "Reconcile disk serials across pve1–pve4; record `/dev/disk/by-id`, serial, WWN, model, size, interface, bay; no duplicates or missing entries." Add `lsblk -o NAME,SERIAL,WWN,MODEL,SIZE,TRAN` to the audit script.

---

## 3. Gaps (missing ZFS-specific controls and content)

### GAP-01 — ZFS-root boot chain is not addressed in Phase 6/7 (High)

**Where:**

- `Proxmox VE and ZFS Migration Plan and UAT Programme.md:653`–`:729` (Phase 6: ZFS-root host rebuild assessment)
- `Proxmox VE and ZFS Migration Plan and UAT Programme.md:730`–`:806` (Phase 7: controlled host rebuild and cluster rejoin)

**Missing content (all documented by Proxmox / skills):**

- ZFS-root bootloader choice (`proxmox-boot-tool` — systemd-boot or GRUB on ESP), `proxmox-boot-tool status`; installing ZFS root creates `rpool`, `rpool/ROOT/pve-1`, `rpool/data` and `rpool/swap` (Proxmox wiki *Installation as Root File System*).
- **`zpool upgrade` danger:** Proxmox wiki *ZFS Pool Features* warns: "Do **not** upgrade your rpool if your system is still booted with GRUB, as this will render your system unbootable." The documents mention `zpool upgrade` only in `Architecture Feasibility Assessment.md:605` in the RAIDZ-expansion context; there are **0 mentions of GRUB** across all documents.
- Replacing a failed bootable ZFS disk: `sgdisk <healthy> -R <new>`, `sgdisk -G <new>`, `zpool replace -f ...`, then `proxmox-boot-tool format <new ESP>`, `proxmox-boot-tool init <new ESP> [grub]`, or `grub-install <new disk>` (Proxmox wiki *Changing a failed bootable device*).
- ARC changes on a ZFS-root host require `update-initramfs -u -k all` and reboot (Proxmox wiki *Limit ZFS Memory Usage*); Document 1 §7 (line 705) has this but Document 2 Phase 6/7 does not reference it.
- Swap on `rpool/swap` caveat (see GAP-03).

**Impact:** Host-rebuild phases could produce an unbootable node or a failed boot-disk replacement, because §19 runbook requirements do not enumerate these steps.

**Fix:** Add the above to Document 2 §12.2 prerequisites, §19 runbook requirements items 15-17, and UAT-40/UAT-41. Add acceptance: "`proxmox-boot-tool status` shows all ESPs in sync; kernel/initrd present on every ESP."

---

### GAP-02 — Phase 2 storage design omits concrete ZFS pool/property settings already treated as baseline in Document 1/Report (Medium)

**Where:** `Proxmox VE and ZFS Migration Plan and UAT Programme.md:407`–`:429` (§8.2 Storage design). It lists generic items ("Mirror or RAIDZ selection", "ZFS record size", "Compression policy", "SLOG requirements", "Special vdev requirements", "ARC memory requirements") but not:

- `ashift=12` (Document 1 §6.3 line 639 mentions it; Document 2 §8.2 does not).
- `/dev/disk/by-id/...` stable disk identifiers as a creation requirement.
- `zpool create -n` preview before creation.
- `volblocksize` default 8 KiB, creation-only (`zfs-pools-datasets.md:46`–`:48`; wiki *RAID level considerations*), `recordsize` for datasets.
- `sparse` (ZFS thin provisioning) as the `zfspool` storage option and its over-provisioning risk.
- `mountpoint` option default `/<pool>` (`chapter-pvesm.html`, zfspool configuration).
- `compression=lz4`, `atime=off`, `dedup=off`, `sync=standard` (Report §3.2 lines 56-62 has them; Document 2's authoritative Phase 2 checklist should include or cross-reference them).
- Special vdev: adding it **cannot be undone** (Proxmox wiki *ZFS Special Device*); losing it loses the pool.
- Nested-virtualization caveat: if a Proxmox test host is itself a VM, do not use virtio for its disks; use IDE or SCSI (Proxmox wiki *Hardware*).

**Fix:** Copy the concrete property list into Document 2 §8.2 and add acceptance: "record `zpool get ashift,...`, `zfs get compression,recordsize,volblocksize,sync` for every pool/dataset before migration."

---

### GAP-03 — Swap on ZFS and ARC lifecycle details are missing from Document 2 (Medium)

**Where:** `Proxmox VE and ZFS Migration Plan and UAT Programme.md:423` only says "ARC memory requirements"; no swap requirement appears anywhere (grep for `swappiness` = 0, `rpool` = 0 across all documents).

**Evidence:**

- Proxmox wiki *SWAP on ZFS*: swap on a zvol "may generate some troubles, like blocking the server or generating a high IO load, often seen when starting a Backup to an external Storage"; prefer a swap partition on a physical disk and lower swappiness, "A good value for servers is `# sysctl -w vm.swappiness=10`", persisted in `/etc/sysctl.d/99-swappiness.conf`.
- Proxmox wiki *Limit ZFS Memory Usage*: `zfs_arc_min` defaults to 1/32 of RAM; if `zfs_arc_max <= zfs_arc_min`, `zfs_arc_max` is ignored unless `zfs_arc_min` is lowered; `update-initramfs -u -k all` on ZFS-root hosts; reboot required; verify `/sys/module/zfs/parameters/zfs_arc_max`, `zfs_arc_min`, `/proc/spl/kstat/zfs/arcstats`.
- `proxmox/references/best-practices.md:24`–`:28`: ARC cap guidance with the 64 GB host / 48 GB VM example (≈12 GB ARC), plus the 10% installer default.

**Fix:** Add to Document 2 Phase 2/6:

- "Record `zfs_arc_max`, `zfs_arc_min` per host; if setting max ≤ default min (2 GiB on a 64 GB host), lower min first; run `update-initramfs -u -k all` and reboot; record effective `/sys` values after reboot."
- "Decide swap policy: prefer a physical-disk swap partition over `rpool/swap`; if zvol swap is used, record the risk and set `vm.swappiness=10`; add a backup-during-swap test."

---

### GAP-04 — Native ZFS encryption status and key implications are missing (Medium)

**Where:** `Architecture Feasibility Assessment.md:1324`–`:1359` (§12.3) covers **PBS client-side encryption** thoroughly (`/etc/pve/priv/storage/<STORAGE_ID>.enc`, master pubkey `.master.pem`, paperkey, fingerprint, dedup break between keys). It does not state:

- Proxmox wiki *Encrypted ZFS Datasets*: native ZFS encryption in Proxmox VE is **experimental**; known issues include replication with encrypted datasets (Proxmox Bugzilla #2350) and checksum errors when using snapshots or ZVOLs (OpenZFS issue #11688); no support for booting from encrypted pools with GRUB and only limited auto-unlock support; manual `zfs load-key` recommended.
- Proxmox storage docs: for migration/storage replication of encrypted datasets in Proxmox VE, data is sent **without the encryption properties**, and the encryption state is determined by the target; all involved storages on all nodes must be encrypted.
- `proxmox/references/encryption.md:7`: Proxmox VE does not encrypt VM disks by default; use storage-layer encryption or in-guest encryption.

**Fix:** Add a decision line to Document 2 §8.2: "ZFS native encryption: use / avoid; if used, all nodes' storages encrypted; test replication, snapshots and restore; not a substitute for PBS encryption." Add to the risk table (`Architecture Feasibility Assessment.md:1960`–`:1987`).

---

### GAP-05 — Monitoring lists areas but lacks concrete ZFS thresholds and ZED configuration (Medium)

**Where:**

- `Architecture Feasibility Assessment.md:1785`–`:1805`
- `Proxmox VE and ZFS Migration Plan and UAT Programme.md:1025`–`:1048`
- Only numeric threshold in the docs: "Proposed review threshold: 80%" (`Architecture Feasibility Assessment.md:1779`, `Proxmox VE and ZFS Migration Plan and UAT Programme.md:1004`).

**Evidence:** `devops-storage-backup/references/capacity-smart-monitoring.md:14`–`:45` gives concrete signals and thresholds:

| Signal | Source | Warn | Critical |
|---|---|---|---|
| ZFS pool capacity | `zpool list -H -o name,cap,health` | 75% | 85% |
| ZFS health / errors | `zpool status -x`, READ/WRITE/CKSUM counters | any non-zero counter | DEGRADED / FAULTED |
| Last scrub age and result | `zpool status` | older than 45 days | errors found |
| Backup freshness | newest successful snapshot per system | older than RPO | older than 2× RPO |
| Restore-test age | evidence log | older than 90 days | older than 180 days |
| SMART | `smartctl` | pending/reallocated sectors rising | self-test or overall health failed |

Also missing:

- ZED email configuration: `/etc/zfs/zed.d/zed.rc`, `ZED_EMAIL_ADDR` (default `root`) — Proxmox wiki *Configure E-Mail Notification*; `zfs-zed` is installed by default in Proxmox VE.
- SMART self-test cadence: weekly short test, monthly long test via `smartd` (skill capacity doc line 41).
- Alert on absence of success ("dead-man switch"), not only on job errors (skill line 28).
- Proxmox notifications and matchers configured/tested (Document 1 §16 line 1842 mentions it, but no concrete check).

**Fix:** Import the thresholds table into Document 2 §16 and Document 1 §16, add ZED check and `smartd` schedule, and make UAT-24 specifically test each signal.

---

### GAP-06 — UAT programme lacks several ZFS-specific negative tests (Medium)

**Where:** `Proxmox VE and ZFS Migration Plan and UAT Programme.md:857`–`:915` (UAT-01..UAT-46) and `Architecture Feasibility Assessment.md:1601`–`:1632` (UAT-01..UAT-30).

**Currently covered well:** UAT-01 baseline performance, UAT-02 single disk failure, UAT-03 replacement/resilver, UAT-04 scrub under workload, UAT-05 degraded pool under DB workload, UAT-06 snapshot/rollback, UAT-07/08 replication and interruption, UAT-09–UAT-15 HA/quorum/fencing/Corosync/survivor capacity/affinity, UAT-16–UAT-18 migration, UAT-19/20 PBS restore/offsite/key recovery, UAT-24 monitoring fault injection, UAT-27–UAT-30 identity/firewall/backup/rollback, UAT-31–UAT-46 disk migration, auxiliary volumes, ZFS-root install/boot, rebuild/rejoin, full recovery.

**Missing explicit tests:**

- Pool capacity at 75% / 85% triggers an alert, and what happens at 100% (pool-full guest I/O error behavior on a test pool).
- `zfs_arc_max`/`zfs_arc_min` effective values after reboot, and ARC pressure during HA failover.
- ZED event email/notification delivery.
- ZFS-root boot with `zpool upgrade` vs GRUB (lab only) and `proxmox-boot-tool` ESP rebuild (UAT-41 covers boot-device failure generically).
- Kernel pin after CVE fix: verify `uname -r` is the fixed kernel after reboot (`proxmox-boot-tool kernel list`).
- Swap-on-ZFS behavior during a backup (if `rpool/swap` is kept).
- Special vdev / SLOG / L2ARC failure behavior if any is adopted later.
- Native ZFS encryption snapshot/replication/restore if adopted.
- Disk serial/by-id mapping and reconciliation.
- Nested PVE VM virtio-disk caveat if UAT runs nested.
- Rejoin overwriting `/etc/pve` and storage node restrictions.
- PBS datastore on ZFS metadata/special-device sizing if PBS uses HDDs.

**Fix:** Add tests as new IDs (UAT-47+) rather than renumbering UAT-01..46 (Document 2 line 1282 explicitly requires preserving UAT-01..UAT-30 and new tests using new identifiers).

---

### GAP-07 — `pve-host-audit-v2.sh` coverage gaps beyond INC-08 (Medium)

**File:** `C:\Users\bigbu\source\repos\Proxmox-ZFS\pve-host-audit-v2.sh` (syntax check: `bash -n` → OK).

**What the script already captures (good):** `pveversion -v`, `pve8to9 --full`, `proxmox-boot-tool status`, `pvecm status/nodes`, `corosync.conf`, token/consensus runtime values, `ha-manager status/config`, `pvesr status/list`, `datacenter.cfg`, watchdog units/modules, `storage.cfg`, `pvesm status/list`, `lsblk`, `findmnt`, `df`, `pvs/vgs/lvs`, `zfs version`, `zpool status -v/-x`, `zpool list -v`, per-pool `ashift,health,autotrim,autoexpand,feature@raidz_expansion`, `zfs list` with `recordsize,volblocksize,compression,sync`, snapshots, `/etc/modprobe.d/zfs.conf`, `zfs_arc_max/min`, `arcstats`, `zarcsummary`/`zarcstat`, `zpool iostat`, multipath/iSCSI, `blkid`, by-id listing, `ceph -s`, `ceph osd df tree`, `lspci -nnk`, dmidecode, smartctl `-x`, guest configs/snapshots, network config, jobs/backups, partial firewall, certificates, listening ports, errors.

**Missing ZFS-relevant fields:**

- `zpool history` (audit of recent pool changes).
- `zpool get all` / full feature list (script only gets `feature@raidz_expansion`; misses `feature@encryption`, `zpool upgrade` compliance, etc.).
- `zfs get encryption,encryptionroot,keylocation,keystatus` and `zfs holds` (encrypted datasets, held snapshots).
- `zfs list -o space` (space accounting) and snapshot `origin`/clone dependencies (Observations line 49 notes "full clone dependencies" are not captured; line 107 lists snapshots without `origin`).
- `proxmox-boot-tool kernel list` (pinned kernel check; `proxmox-boot-tool status` is present but does not show pin status).
- Controller/RAID tools and firmware/mode: `storcli64`, `perccli64`, `megacli`, `sas2ircu`, `dmidecode -t raid` (Observations line 48 acknowledges this gap; Document 2 §6.2 still requires controllers and operating modes).
- `smartctl -d megaraid,N` / RAID controller SMART access; the current loop (line 135) only scans `/dev/sd*|/dev/nvme*|/dev/vd*|/dev/hd*`, and wraps all SMART `-x` calls in a single `timeout 60` shell (a host with many disks may be truncated).
- `/etc/pve/firewall/*.fw` and `systemctl status proxmox-firewall` (INC-08).
- `systemctl list-units --type=service --state=running`, enabled units, `/etc/cron*` or custom services (Observations line 48 notes custom services/cron missing).
- `lsblk -o NAME,SERIAL,WWN,MODEL,SIZE,TRAN,PHY-SEC,LOG-SEC` (serial/WWN reconciliation; INC-09).
- `zpool import` (unimported pools) — optional.
- ECC memory type / DIMM population: `dmidecode -t memory` is captured in full output (good).

**Impact:** The script is an inventory aid, and the Observations document already says it is not a readiness evidence source. Still, Document 2 §6.2/§14 requires these fields; the script can close most of the gap cheaply (all read-only).

**Fix:** Add the missing read-only commands to the script (keeping `umask 077` and avoiding secrets), or add a companion "manual discovery checklist" with exact commands. In particular, replace line 183 and add a `proxmox-boot-tool kernel list` line.

---

### GAP-08 — Rejoin step does not warn that joining a cluster overwrites `/etc/pve` and needs storage re-registration (Medium)

**Where:** `Proxmox VE and ZFS Migration Plan and UAT Programme.md:760`–`:777` (§13.3 step 12: "Rejoin the rebuilt node to the cluster using the supported procedure"), `:783`–`:798` (rejoin acceptance).

**Evidence:** Proxmox VE 9.3.1 Cluster Manager docs, *Adding Nodes to the Cluster*: "All existing configuration in `/etc/pve` is overwritten when joining a cluster. In particular, a joining node cannot hold any guests, since guest IDs could otherwise conflict, and the node will inherit the cluster's storage configuration. To join a node with existing guest... create a backup of each guest (using vzdump) and restore it under a different ID after joining. If the node's storage layout differs, you will need to re-add the node's storages, and adapt each storage's node restriction to reflect on which nodes the storage is actually available."

**Impact:** A rebuilt node with local ZFS storage may lose node-specific storage definitions or have incorrect `nodes` restrictions after join; if a guest is left on it, join fails or conflicts.

**Fix:** Add to §13.2 preconditions and §13.3: "Node holds no guests at join; all local storage entries / node restrictions are re-applied after join; `/etc/pve` backup is reference only."

---

### GAP-09 — Kernel pin after CVE fix is not checked (Low/Medium)

**Where:** `Architecture Feasibility Assessment.md:295` correctly requires install fixed kernel, reboot, verify `uname -r`. It does not mention that Proxmox can pin an older kernel via `proxmox-boot-tool kernel pin`, so the node can boot the old (vulnerable) kernel after installing the fixed package.

**Evidence:** `proxmox-boot-tool kernel list` / `proxmox-boot-tool kernel unpin` / `proxmox-boot-tool refresh` are the documented mechanisms (verified via search result referencing Proxmox's `proxmox-boot-tool` behavior; not fetched from a primary page in this session).

**Fix:** Add to the patch baseline: "Check `proxmox-boot-tool kernel list`; remove any pin to a vulnerable kernel before reboot."

---

### GAP-10 — Nested Proxmox VE caveat for test/UAT environments is absent (Low)

**Where:** no mention of "nested" or "virtio" in the documents (grep `virtio` → 0 hits across `*.md`).

**Evidence:** Proxmox wiki *Hardware*: "If you are experimenting with an installation of Proxmox VE inside a VM (Nested Virtualization), don't use virtio for disks of that VM, as those are not supported by ZFS. Use IDE or SCSI instead (also works with the virtio SCSI controller type)."

**Fix:** Add a note to Document 2 §15.1 (representative UAT) and §8.2.

---

### GAP-11 — Alternative E (Ceph) evaluation lacks Ceph design constraints from the skills (Low/Medium)

**Where:** `Architecture Feasibility Assessment.md:502`–`:535` (Alternative E). It includes at least three nodes, dedicated high-throughput networking, 10 GbE practical baseline, OSD/monitor sizing, Ceph version notes, Tentacle/Umbrella status.

**Missing from the available `proxmox`/`devops-storage-backup` Ceph guidance:**

- Separate **Ceph public (client) network** and **Ceph cluster (OSD replication) network**, with dedicated NICs/VLANs; never share Ceph cluster network with Corosync or management (`proxmox/references/best-practices.md:38`–`:50`).
- Minimum of **3 nodes with 3 OSDs per node** for replication factor 3; `min_size=2` on pools; failure domain `host`.
- Use **NVMe for OSD WAL/DB** when data OSDs are HDDs.
- Capacity: do not run above **85%** (`nearfull` default 85%, `backfillfull` 90%, `full` 95% stop recovery and writes) — `capacity-smart-monitoring.md:22`.
- Ceph public + cluster networks 10–25 GbE, dedicated VLANs.

**Fix:** Add these constraints to §5.5 if Alternative E remains a candidate; otherwise mark Alternative E as not evaluated in detail pending the storage-network design.

---

### GAP-12 — PBS design lacks ZFS-on-PBS and PBS hardware best practices (Low/Medium)

**Where:** `Architecture Feasibility Assessment.md:1299`–`:1323` (§12.2) and `Proxmox VE and ZFS Migration Plan and UAT Programme.md:334`–`:399` (Phase 1).

**Missing:**

- `proxmox/references/best-practices.md:181`–`:184`: "Dedicate a separate host or VM for PBS (do not co-locate with production PVE); Use ZFS on PBS for deduplication efficiency; Enable client-side encryption for offsite replication; Set retention policies; Schedule verification jobs."
- Official PBS docs (4.2.16-3): PBS can be installed on ZFS root; installer creates pool `rpool` and **no swap space** by default; for HDD-backed PBS a metadata cache (e.g. a ZFS special device mirror) is highly recommended; installing PBS on PVE is "not recommended" versus a separate physical server.
- PBS key files and export are already well covered in Document 1 §12.3 (verified: `/etc/pve/priv/storage/<STORAGE_ID>.enc`, `/etc/pve/priv/storage/<STORAGE_ID>.master.pem`, paperkey; source: pve-docs `pve-storage-pbs.adoc` / `PBSPlugin.pm`).

**Fix:** Add to Phase 1: "Confirm PBS datastore storage type; if ZFS on HDDs, evaluate a mirrored metadata/special vdev; confirm datastore is not on the same host failure domain."

---

### GAP-13 — `/var/lib/vz` on the ZFS root pool is not mentioned in capacity planning (Low)

**Where:** `Proxmox VE Environment Baseline.md:80`–`:96` and `Architecture Feasibility Assessment.md:671`–`:684` (§6.5 capacity planning).

**Evidence:** Proxmox VE storage docs default config: `dir: local` → `path /var/lib/vz`, content `iso,vztmpl,backup` (`chapter-pvesm.html`). On a ZFS-root installation, `/var/lib/vz` lives in `rpool/ROOT/pve-1` unless moved. ISOs, templates, snippets and directory-storage backups therefore consume the ZFS root pool. This is an inference from documented defaults; verify on the host (`pvesm path local`, `zfs list`).

**Fix:** Add to capacity planning: "Record `local` directory storage usage and its pool; do not store backups/templates on the boot/root pool; prefer PBS or a separate pool/storage."

---

### GAP-14 — Corosync latency design target: documents use the 5 ms vendor minimum only (Low)

**Where:** `Architecture Feasibility Assessment.md:1778` (`Corosync latency | Required: below 5 ms (Proxmox requirement)`), `Proxmox VE and ZFS Migration Plan and UAT Programme.md:1003` (same).

**Evidence:**

- Official Cluster Manager docs (9.3.1): "The Proxmox VE cluster stack requires a reliable network with latencies under 5 milliseconds (LAN performance) between all nodes to operate stably. While on setups with a small node count a network with higher latencies may work, this is not guaranteed and gets rather unlikely with more than three nodes and latencies above around 10 ms."
- Installed skill `proxmox/references/architecture.md:208`: "Dedicated cluster network recommended (**<1 ms RTT**)."

**Fix:** Keep `<5 ms` as the hard fail threshold, add `<1 ms` as the design target, and alert at threshold crossings under load.

---

## 4. Edge cases to add to the runbook/UAT

1. **`zpool upgrade` on a GRUB-booted ZFS-root host can make it unbootable** (Proxmox wiki *ZFS Pool Features*). Check `proxmox-boot-tool status` / bootloader before upgrading. Documents have 1 mention of `zpool upgrade` only in the RAIDZ expansion section.
2. **`zfs_arc_max <= zfs_arc_min` silently ignores `zfs_arc_max`**; `zfs_arc_min` defaults to 1/32 of RAM (2 GiB on a 64 GB host). If you want ARC below 2 GiB, lower `zfs_arc_min` too (Proxmox wiki).
3. **ARC cannot be set back to 0 at runtime** and lowering it does not shrink it immediately without memory pressure (`zfs-pools-datasets.md:55`).
4. **Swap on a zvol can block the host or cause high I/O during backups**; prefer a physical swap partition and `vm.swappiness=10` (Proxmox wiki *SWAP on ZFS*).
5. **RAIDZ2 zvol parity overhead:** with `ashift=12` (4 KiB) and default 8 KiB zvol blocks, 8K data + 4K + 4K parity = 16K written per 8K block (Proxmox wiki *Size, Space usage and Redundancy*). Check `zfs get volsize,refreservation,used <pool>/vm-<vmid>-disk-X`.
6. **`volblocksize` and `recordsize` can only be changed for new data / at creation** — set before creating the zvol/dataset.
7. **Adding a special vdev cannot be undone**, and losing it loses the whole pool; its redundancy must match the pool (Proxmox wiki *ZFS Special Device*). If `special_small_blocks >= recordsize`, all data goes to the special device.
8. **Native ZFS encryption in Proxmox is experimental** (replication bug #2350, snapshot/zvol checksum issue #11688); GRUB cannot boot from encrypted pools. Also, replication of encrypted datasets in PVE sends data without encryption properties and the target storage determines encryption state — all nodes' storages must be encrypted.
9. **`zfs receive -F` rolls back the target and can destroy datasets/snapshots missing on the sender** (`zfs-destructive-ops.md`); use `zfs receive -n -v -F` first. Incremental receive requires the target's newest snapshot to equal the stream source. Mixing raw (`-w`) and non-raw receives on one encrypted dataset causes `IV set guid mismatch`.
10. **Snapshots on the same pool are not backups**; a full pool causes I/O errors for all guests. Monitor at 75%/85%, not just 80%.
11. **SMART for disks behind hardware RAID controllers needs `-d megaraid,N`/`-d cciss,N` etc.**; `smartctl --scan-open` may show nothing for hidden disks (`capacity-smart-monitoring.md` / `smartctl(8)`).
12. **PVE 9.3 guest identity:** restoring another guest's backup over an existing guest with `--force` alone is refused; need `--allow-identity-mismatch 1` (target keeps its uid). `--unique 1` gives a new uid and new MAC addresses. Backups from <9.3 have no uid and are not refused; restoring a 9.3+ backup on an older node ignores `meta` (unsupported). Verified against `qmrestore(1)` and `vzdump` 9.3.1.
13. **`pct restore -` (stdin) over a container that already has a uid always requires `allow-identity-mismatch`** because the backup cannot be inspected beforehand (Proxmox 9.3 docs).
14. **HA self-fencing is watchdog-only**: a node with active HA services that loses quorum cannot reset its watchdog and reboots after ~60 s; no IPMI/PDU power fencing. An active CRM with idle LRM does not self-fence; after 15 minutes without services the CRM closes the watchdog (Proxmox HA Manager docs).
15. **QDevice combined failure:** losing QDevice while both nodes are healthy may be tolerated, but one node failure plus QDevice loss can remove quorum from the survivor (Document 1 §9.5 covers this).
16. **Replication error retry is 30 minutes** and the target must have the same storage ID and free space; replication min interval 1 minute, max 1 week, default 15 minutes (Proxmox pvesr 9.3.1).
17. **Joining a cluster overwrites `/etc/pve` on the joining node and the node cannot hold guests**; storage definitions and `nodes` restrictions may need re-adding (pvecm 9.3.1).
18. **Kernel pin after CVE fix** can cause the node to reboot into an old vulnerable kernel.
19. **Nested PVE:** do not use virtio disks for the Proxmox VM itself; use IDE/SCSI for ZFS.
20. **`qm migrate --online --with-local-disks` still depends on CPU compatibility**; `host` CPU type requires identical CPUs across nodes (`host` is used by VM 1, 3, 7, 8 in the baseline; the four hosts are currently identical R550/Xeon 4310, but future replacement/different nodes could break live migration).
21. **`zpool scrub` and resilver cannot run at the same time** (`zfs-snapshots-replication.md:57`).
22. **`pvesm remove <id>` deletes config only; `pvesm free <volid>` deletes the volume and its data; destroying a guest destroys every volume it owns** (`devops-proxmox/references/storage-model.md:73`–`:83`).
23. **PBS encryption key loss = unrecoverable backups**; different keys prevent deduplication between backups; keys live in `/etc/pve/priv/storage/<id>.enc` and are deleted with the storage.
24. **`zpool remove` only works on pools without raidz/draid vdevs and needs equal ashift; it has a RAM cost for the relocation mapping table** (`zfs-pools-datasets.md:65`).

---

## 5. Best practices already correctly captured (verified)

| Claim in documents | Verification |
|---|---|
| PVE 9.3 (2026-11-25): Debian 13.8, kernel 7.0 default / 7.3 opt-in, QEMU 11.1, LXC 7.0, ZFS 2.4, Ceph Tentacle 20.2.5, Umbrella 21.2 tech preview; PVE 8 EOL Aug 2026 | Verified against `proxmox` skill version table and Proxmox 9.3 docs footer |
| PBS 4.2.x current; PBS 4.2.15 on 2026-12-01; docs 4.2.16-3 dated 2026-12-21 | Verified via PBS docs site and git tag search results |
| CVE-2026-99362 (PSA-2026-00103-1) fixed in `proxmox-kernel-7.0.14-30-pve` and `proxmox-kernel-7.3.3-1-pve`; must reboot and verify | Verified via search results quoting Proxmox advisory |
| PSA-2026-00130-1 qemu-server fixed in 9.2.25 | Verified via search results |
| OpenZFS 2.4.5 released 2026-12-03; scrub after upgrade from 2.4.0–2.4.4 | Matches `devops-storage-backup` skill version notes (`zfs-pools-datasets.md:12`) and project doc; release page not re-fetched in this session |
| PBS 4.2 supports S3-compatible object storage | Verified in `devops-storage-backup/references/object-storage-s3.md:42` |
| PBS does not support S3 Object Lock / versioning for datastores (Bugzilla #6780) | Confirmed by Proxmox staff statements via search snippets; Bugzilla page itself blocked by bot protection in automated fetch |
| ARC installer default 10% RAM capped 16 GiB since PVE 8.1; pre-8.1 ZFS defaults 62.5% (ZFS 2.3.0+) or 50%; minimum 64 MiB; min defaults 1/32 RAM; max ≤ min is ignored unless min lowered; `update-initramfs -u -k all` + reboot for ZFS-root | Verified against Proxmox wiki *Limit ZFS Memory Usage* (fetched 2026-12-28) and `proxmox` skill |
| Memory planning rules ~1 GB/TB used storage (system requirements) and 2 GiB base + 1 GiB/TiB (wiki) | Verified via Proxmox wiki and search results |
| OpenZFS 2.4 renamed `arcstat`/`arc_summary` to `zarcstat`/`zarcsummary` | Verified by OpenZFS PR #17712 and 2.4.0 release notes |
| OpenZFS 2.4.0 added special vdev as ZIL (#17505) and `special_small_blocks` support for zvols (#14876) | Verified via GitHub API PR metadata (merged 2025-07-19 and 2025-05-24 respectively) |
| `feature@raidz_expansion` is the correct feature property name | Verified in OpenZFS `zpool-features(7)`: short name `raidz_expansion`, GUID `org.openzfs:raidz_expansion` |
| RAIDZ expansion available from PVE 9 / ZFS 2.3.3; requires feature; scrub after expansion; fault tolerance does not increase | Verified against Proxmox wiki note "This feature only works starting with Proxmox VE 9 (ZFS 2.3.3)" and `zfs-pools-datasets` / wiki |
| ZFS usable space: mirror of N disks = one disk, survives N−1; RAIDZ1 (N−1)·X survives 1; RAIDZ2 (N−2)·X survives 2; RAIDZ3 (N−3)·X survives 3; weakest top-level vdev rule; 3–9 devices per raidz | Verified against `zfs-pools-datasets.md:14`–`:28` and `zpoolconcepts(7)` citations |
| Proxmox ZFS storage plugin `zfspool`: both file and block level, not shared, snapshots yes, clones yes; image formats raw VMs and subvol containers | Verified against Proxmox VE 9.3.1 `chapter-pvesm.html`, Table 8 |
| Default installer storage: `zfspool: local-zfs`, `pool rpool/data`, `sparse`, `content images,rootdir`; installer creates `rpool`, `rpool/ROOT/pve-1`, `rpool/data`, `rpool/swap` | Verified against `chapter-pvesm.html` and wiki *Installation as Root File System* |
| ZFS on root installer RAID options (RAID0/1/10/RAIDZ-1/2/3 minimum disks) | Verified against wiki |
| Proxmox recommends lz4 compression; compression enabled by default when creating a pool via Web UI or ISO installer; applies to new blocks only | Verified against wiki |
| ZFS must not sit on a hardware RAID controller with its own cache; use HBA or IT-mode controller | Verified against wiki *Hardware* and project skill |
| Dedicated cache/log devices should be enterprise SSDs; special vdev redundancy must match pool; special vdev cannot be undone | Verified against wiki |
| ZFS replication: min 1 min, max 1 week, default 15 min; error retry 30 min; uses migration network if configured, else management network; direction switches automatically on migrate to replication target; HA with replication allowed with possible data loss | Verified against `chapter-pvesr.html` (9.3.1) |
| `migration: secure,network=<CIDR>` and `replication: secure,network=<CIDR>` syntax | Verified against `chapter-pvesr.html` and `chapter-pvecm.html` |
| Corosync uses UDP 5405–5412, SSH TCP 22, QDevice TCP 5403; up to 8 Corosync links; dedicated 1 Gbit NIC generally sufficient | Verified against `chapter-pvecm.html` |
| Token formula `token = 3000 + (nodes − 2) × token_coefficient`, `consensus = 1.2 × token`, thresholds 30/40/45 s | Verified against `chapter-pvecm.html` (9.3.1) |
| HA typical detection/failover about 2 minutes → no more than 99.999% availability; watchdog timeout 60 s; no self-fence when CRM active/LRM idle; CRM closes watchdog after 15 min idle | Verified against `chapter-ha-manager.html` (9.3.1) |
| HA node-affinity default `strict 0`; resource-affinity rules strict by default; CRS default mode `basic`; load balancer threshold 30%, improvement 10%, hold 3 rounds; requires static/dynamic mode | Verified against `chapter-ha-manager.html` |
| PVE 9.3 added negative node affinity, HA maintenance mode in GUI, memory-aware HA load balancing | Verified via Proxmox 9.3 release notes summaries |
| Guest identity since 9.3 in `meta` (`uid`, `rtime`); restore over different guest requires `allow-identity-mismatch`; `--unique 1` new MAC and no uid adoption; `qmrestore <archive> <vmid> --force 1 --allow-identity-mismatch 1` | Verified against `qmrestore(1)` and `chapter-vzdump.html` |
| PVE 9.3 firewall validation changes (ICMP rules, security group names > 18 chars, invalid rules skipped, previously ignored rules now apply); nftables backend opt-in via `nftables: 1` in `host.fw` | Verified against `devops-proxmox/references/firewall.md` and `upgrade-migration.md` |
| PBS key file `/etc/pve/priv/storage/<id>.enc`; master pubkey `<id>.master.pem`; `paperkey ... --output-format text`; different keys prevent dedup | Verified against Proxmox storage/PBS docs and `PBSPlugin.pm` search result |
| `qmrestore`/`vzdump` guest identity behavior, `pct restore` stdin exception | Verified via Proxmox 9.3 qmrestore/vzdump docs |
| Storage replication official supported type table lists only ZFS (local) `zfspool`, stable yes, snapshots yes | Verified against `chapter-pvesr.html` |
| LXC containers cannot be live-migrated; `pct migrate <ctid> <target> --restart --timeout 180` | Verified against `proxmox` skill and general PVE docs |
| ZFS monitoring thresholds: 75% warn / 85% critical; non-zero error counters; scrub > 45 days warn; SMART checks | Verified against `capacity-smart-monitoring.md` |
| OpenZFS special/raidz/ashift/scrub/replication command references | Verified against skill reference files and OpenZFS man page index |

---

## 6. Prioritized fixes

### P1 — before using the baseline/plan for decisions

1. **INC-06**: add ZFS overhead-aware capacity and 75%/85% thresholds; recompute pve3/pve4/pve1/pve2.
2. **INC-02 / INC-03**: fix VM 8 line; add GitLab to baseline or remove from Documents 1/2 and UAT-23.
3. **INC-08 / GAP-07**: extend `pve-host-audit-v2.sh` for per-guest firewall files, `proxmox-firewall` status, `zpool history`, encryption/holds, kernel pin list, controller mode tools, serial/WWN, snapshot `origin`, and SMART behind RAID. Keep it read-only.
4. **GAP-01 / GAP-02 / GAP-03**: add ZFS-root boot (`proxmox-boot-tool`, GRUB/`zpool upgrade`), Phase 2 concrete properties (`ashift=12`, by-id, `zpool create -n`, `volblocksize`/`recordsize`, `sparse`, compression), ARC min/max verification, swap-on-ZFS policy, ZED, and scrub cadence to Document 2.
5. **GAP-06**: add UAT-47+ for pool-fill/alert, ARC after reboot, ZED delivery, GRUB/zpool-upgrade boot test, swap during backup, disk serial mapping, nested PVE, kernel pin, join overwrite behavior.

### P2 — document correctness and completeness

6. **INC-01**: replace `§4.2` with `§4.3` in the four places.
7. **INC-04**: fix `CRS` expansion.
8. **INC-05**: confirm VM 10 OS/PBS version and record it.
9. **INC-07**: adjust `forum.proxmox.com` citations to the project's official-source policy.
10. **GAP-04 / GAP-05**: add native ZFS encryption decision/limits and concrete monitoring thresholds/ZED/SMART schedules.
11. **GAP-08 / GAP-09 / GAP-10 / GAP-11 / GAP-12 / GAP-13 / GAP-14**: rejoin overwrite warning, kernel pin check, nested PVE note, Ceph design constraints, PBS-on-ZFS best practices, `/var/lib/vz` capacity note, Corosync <1 ms target.

---

## 7. Verification limits and notes

- No live Proxmox host was accessed; all conclusions are from the committed documents, the installed skills, and official documentation via web.
- `bugzilla.proxmox.com` blocked automated fetching (Anubis bot protection), so Bugzilla #6780 was confirmed only through Proxmox staff statements quoted in search results, not by opening the ticket directly.
- `pve-host-audit-v2.sh` was syntax-checked (`bash -n` → OK) but not executed against a Proxmox host.
- All commands and option names cited above are either directly from the installed skill reference files or the fetched Proxmox 9.3.1/OpenZFS docs; a few search-derived items (kernel pin behavior, Ceph advisory details) are marked accordingly.
- No files were edited by this review. Applying the fixes is a separate change.
