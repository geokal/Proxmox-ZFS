# Proxmox VE ZFS Evaluation Observations

**Supporting documents:** INFRA-ARCH-PVE-ZFS-001, Architecture Feasibility Assessment, Revision 0.5; INFRA-MIG-PVE-ZFS-001, Proxmox VE and ZFS Migration Plan and UAT Programme, Revision 0.5; Proxmox VE Environment Baseline, Revision 0.2; Proxmox VE ZFS Migration Plan Report, Revision 0.1  
**Revision:** 0.1  
**Date:** 23 December 2026  
**Status:** Draft for technical review — initial observations only  
**Evidence status:** Based on the supplied environment baseline; no production host audit was executed  
**Scope:** Initial feasibility observations and the coverage of pve-host-audit-v2.sh against Document 2.

---

## Revision history

| Revision | Date | Changes |
| --- | --- | --- |
| 0.1 | 23 Dec 2026 | Initial consolidated observations from the baseline evaluation and audit-script coverage review. |

---

## 1. Purpose and evidence basis

This document records the working observations from the initial evaluation of the four-host Proxmox VE environment and the coverage assessment of the `pve-host-audit-v2.sh` inventory script against the Migration Plan and UAT Programme (Document 2).

The production baseline is based on the supplied environment specification only. No live host audit was run on the four production hosts. The previously inspected two-node UAT cluster is a separate hardware and guest profile and is not used here as production baseline evidence.

## 2. Initial feasibility observations

The environment has a plausible shape for local ZFS migration, but the current evidence supports only a conditional feasibility position.

| Observation | Effect on evaluation |
| --- | --- |
| Four identical Dell PowerEdge R550 hosts (12C/24T, 64 GB RAM) | Fits Alternative C (three or more nodes with local ZFS); 4 nodes give a 3-of-4 quorum majority |
| pve1 and pve2 have a 2×480 GB SSD ZFS mirror plus hardware RAID10 4×HDD; pve3 and pve4 have hardware RAID10 4×HDD only | ZFS on hardware RAID is not supported (Document 1 §4.2); only the pve1/pve2 SSD mirrors are currently ZFS-capable. pve3/pve4 need controller HBA/IT or direct-disk changes and possibly SSD storage |
| Derived allocation: 50 vCPU, 70 GB RAM, 3862 GB provisioned against approximately 9.76 TB reported usable storage (approx. 40%) | Aggregate capacity looks sufficient initially, but per-host balance is uneven: pve4 approx. 72%, pve3 approx. 66%, pve1 approx. 26%, pve2 approx. 5% |
| VM 10 (backup server) is on pve4 alongside VM 8 and VM 9; its 1000 GB disk shares the host RAID10 | Backup failure domain is not independent; H4 is not met without relocation or an offsite copy, and restore evidence is absent |
| Firewall/gateway (VM 2) is only on pve1, with iDRAC/OOBM DHCP also dependent on it; a single 1 GbE core switch is reported | Firewall, gateway, management DHCP and cluster/network paths are single points; no HA, replication, redundant switch or 10 GbE path is evidenced |
| Database guests are one per host (VM 3 on pve1, VM 7 on pve3, VM 8 on pve4); application primary/standby are on pve1/pve2 | Workload placement supports staged application-level migration; LXC guests (VM 5, VM 9, VM 11) cannot live-migrate and require restart interruptions |
| Platform versions, patch state, controller modes, disk models/health and numeric targets are not supplied | Hard requirements H1–H12 and HA1–HA8 cannot be closed; production migration remains NOT ENOUGH EVIDENCE |

**Initial feasibility position:** proceed with the Alternative C assessment under **GO WITH CHANGES**. Conditions are controller/HBA validation, ZFS layout and SSD/capacity design, network redundancy, backup independence, firewall placement, platform baseline and representative UAT.

## 3. Coverage of pve-host-audit-v2.sh against Document 2

Excluding MongoDB, GitLab and frontend/backend workload validation from the scope does not change the conclusion: the script answers the inventory/current-state subset of Document 2, but not its validation, measurement, decision or approval requirements.

| Document 2 area | v2 script coverage | Main limitation |
| --- | --- | --- |
| §6.2 Proxmox inventory | Current-state capture for each host: versions, kernel, CPU/microcode, memory, disks/SMART, NICs, Corosync, boot config, repository/subscription, certificates, firewall files | No BMC/iDRAC access capture, controller firmware/RAID configuration, switch configuration, custom services/cron or spare boot devices |
| §6.3 Storage inventory | Static facts: storage config, pools/datasets, capacity, devices, SMART, multipath, snapshots | No storage performance under representative load, growth trend, full clone dependencies or aggregate per-node availability view |
| §6.4 VM/container inventory | Static configuration: VM/CT configs, disks, NICs, auxiliary volumes, snapshots, passthrough, replication and HA jobs, backup jobs | No service owner, downtime tolerance, recovery priority or business impact |
| §6.6 Baseline measurements | Node-level current and week/month RRD, `free`, pressure, short `iostat`/`zpool iostat`/`vmstat` samples | Not representative-load latency/IOPS/throughput, p95/p99 application latency, backup/restore/replication duration or Corosync latency/packet-loss tests |
| §7 Backup and recovery readiness | PVE-side backup jobs and scheduler state, PBS client version | No PBS server/datastore audit, verification/retention evidence, key escrow, independent credentials, offsite copy or restore tests |
| §8 ZFS storage preparation | Current pool and disk facts as input | Design approval, capacity/headroom approval, pool creation validation and scrub/resilver/device-failure UAT are not in an audit capture |
| §9–§10 Pilot and migration waves | Source and guest config inventory as input | Pilot acceptance, migration duration/interruption, rollback rehearsal, wave grouping, owners and windows are not answered |
| §11 Replication and HA validation | Current cluster, Corosync, HA and replication configuration | Actual RPO, failover/fencing/watchdog behavior, combined QDevice failures, survivor capacity and recovery time are not tested |
| §12–§13 ZFS-root and host rebuild | Current boot/config and firmware/BMC partial inputs | ZFS-root decision, spare/replacement host availability, node removal/rejoin, rejoin acceptance and configuration reconstruction are not answered |
| §14 Network, security and platform readiness | Host-side interfaces, routes, firewall configs, DNS/time, repositories, certificates and listening ports | Switch/VLAN/MTU/LACP configuration, measured network capacity/latency, firewall allow/deny traffic validation, BMC access and credential/key handling are absent |
| §15 UAT validation programme | Preconditions and baseline inputs only | None of UAT-01 through UAT-46 results, logs, measurements, pass/fail outcomes or reviewers can be produced by a read-only inventory script |
| §16 Monitoring and operational readiness | Some daemon/config presence | Authoritative monitoring system, alert routing/delivery, thresholds and fault-injection evidence are not captured |
| §17 Rollback, §20 gates and §21 handover | No | Procedures, rehearsals, approvals, owner acceptance and change records require separate evidence |
| §22 Open questions (D2-01–D2-20) | Current-state facts for D2-05, D2-06 and D2-15; partial inputs for D2-02, D2-03, D2-04, D2-07, D2-12 and D2-19 | Requirement and decision items — architecture choice, ZFS-root requirement, final topology, HA needs, targets, windows, key escrow, spare hosts, support level and authorization — are owner decisions, not script output |

### 3.1 What the script does answer

- Current host, cluster, storage, network-configuration and guest static inventory across nodes (when run on every node).
- Present-state inputs for quorum design, storage locality, passthrough dependencies and current subscription state.
- Baseline preconditions for later validation.

### 3.2 What it does not answer

- Decisions and approvals in Document 2 §22 and §20.
- Backup and restore proof (Document 2 §7): PBS datastore, retention, verification, keys, offsite copies and restore tests.
- Any measured performance, RPO/RTO, failover, fencing or surviving-node validation (§11, §15.5).
- UAT-01 through UAT-46 evidence.
- Monitoring/alert delivery, rollback rehearsal and handover acceptance.

**Conclusion:** the v2 audit script is an inventory aid, not a Document 2 readiness or acceptance evidence source. Document 2 remains open until decisions, measured validation and UAT records are produced separately.

## 4. Immediate implications

- Confirm whether the production hosts form one cluster and record its quorum, Corosync link and QDevice design.
- Confirm controller operating mode (HBA/IT versus RAID) on all four hosts, and per-disk models, sizes and health.
- Decide whether pve3/pve4 receive SSD storage and how the hardware RAID10 HDD arrays will be handled for ZFS.
- Make the backup role independent of pve4 and validate restore before any host rebuild.
- Relocate or make redundant the firewall/gateway role on pve1 and stabilize iDRAC/OOBM addressing before changing pve1.
- Agree numeric RPO/RTO and performance targets, owners and maintenance windows, then plan representative UAT evidence.
- Capture the remaining current-state inputs that the audit script cannot: BMC/OOBM access, controller firmware/config, switch configuration and monitoring system details.

## 5. Status

**Assessment status:** GO WITH CHANGES for continued assessment.

**Production migration decision:** NOT ENOUGH EVIDENCE.

No production architecture is approved. This document records observations only and does not authorize changes, migrations or host rebuilds.
