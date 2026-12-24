# Proxmox VE ZFS Migration Plan Report

**Supporting documents:** INFRA-ARCH-PVE-ZFS-001, Architecture Feasibility Assessment, Revision 0.5; INFRA-MIG-PVE-ZFS-001, Proxmox VE and ZFS Migration Plan and UAT Programme, Revision 0.5; Proxmox VE Environment Baseline, Revision 0.2  
**Revision:** 0.1  
**Date:** 23 December 2026  
**Status:** Hypothetical first draft — planning only, not an execution authorization  
**Evidence basis:** Supplied environment baseline only; no live host audit; derived figures are labelled in the baseline  
**Scope:** Initial hypothetical migration plan for the four-host Proxmox VE environment to Alternative C (local ZFS), based on first observations.

---

## Revision history

| Revision | Date | Changes |
| --- | --- | --- |
| 0.1 | 23 Dec 2026 | Initial hypothetical migration plan drafted against the environment baseline and Documents 1 and 2. |

---

## 1. Purpose and status

This report converts the first observations in the Proxmox VE Environment Baseline into a hypothetical migration plan for the four-host Proxmox VE environment. It is checked against the architecture alternatives and hard requirements in the Architecture Feasibility Assessment (Document 1) and uses the phase structure of the Migration Plan and UAT Programme (Document 2).

This is a planning draft. It does not authorize production changes, migrations or host rebuilds. The Document 1 status remains **GO WITH CHANGES for continued assessment** and the production migration decision remains **NOT ENOUGH EVIDENCE**.

Execution commands and operational procedures belong in Document 3. UAT evidence belongs in Document 2.

## 2. Initial observations that shape the plan

- **Four-node shape supports Alternative C:** four identical Dell PowerEdge R550 hosts (12C/24T Xeon Silver 4310, 64 GB RAM) are a fit for a three-or-more-node local-ZFS design. Quorum would require three of four votes; cluster membership is not yet confirmed.
- **Storage is the primary constraint:** pve1 and pve2 have a 480 GB SSD ZFS mirror plus a hardware RAID10 4×HDD; pve3 and pve4 have hardware RAID10 4×HDD only and no SSD tier. Hardware RAID10 cannot sit under ZFS (Document 1 §4.2). Only the pve1/pve2 SSD mirrors are currently ZFS-capable as reported.
- **Capacity is uneven after derived allocation:** provisioned share is approximately 72% on pve4, 66% on pve3, 26% on pve1 and 5% on pve2, against approximately 9.76 TB total reported usable storage. pve4 carries VM 10's 1000 GB backup-server disk alongside production guests.
- **Backup is not independent:** the backup server (VM 10) runs on pve4 in the same host failure domain as production guests. No offsite copy or restore test is evidenced; requirement H4 is not met.
- **Network and firewall are single points:** a single TP-Link gigabit core switch is reported; the firewall/gateway and iDRAC/OOBM DHCP are on pve1 (VM 2); no redundant path, VLAN plan or 10 GbE network is reported.
- **Workload placement supports staged migration:** the three database guests sit on pve1 (VM 3), pve3 (VM 7) and pve4 (VM 8), one per host. The application primary and standby are on pve1 (VM 1) and pve2 (VM 4). LXC guests (VM 5, VM 9, VM 11) cannot live-migrate and require restart interruptions.
- **pve2 is the natural pilot and staging host:** it is lightly loaded (VM 4 only; 6 vCPU, 8 GB, 120 GB provisioned) and has approximately 2.68 TB reported usable storage.
- **Platform facts are still unknown:** PVE, kernel, OpenZFS and PBS versions, patch state, firmware, controller mode, disk models and health, and monitoring are not supplied.

## 3. Proposed target architecture (hypothetical Alternative C)

### 3.1 Compute and cluster

- A single four-node Proxmox VE cluster using local ZFS storage on each node, subject to confirmation of current cluster membership and quorum.
- Shared SAN/NAS (Alternative D) and Ceph (Alternative E) are not selected on current evidence: no shared storage exists, and no dedicated 10 GbE storage network or OSD plan is reported. Multiple independent clusters (Alternative F) are not indicated.
- HA is limited to eligible replication-backed guests and tested placement rules. Database availability remains at the database layer; strict anti-affinity rules must not be applied without testing failure placement.

### 3.2 Storage layout (to be validated)

The target layout assumes direct disk visibility to ZFS (HBA/IT or genuine pass-through) and that the hardware RAID10 arrays are either converted or replaced. This is not yet confirmed.

| Host group | Hypothetical ZFS layout | Notes |
| --- | --- | --- |
| pve1, pve2 | Retain 2×480 GB SSD mirror for VM storage where capacity and performance suit; prepare the 4×HDD as two 2-disk mirror vdevs (approx. same usable capacity as today) | Confirm controller mode and whether the SSD mirror is host boot or VM storage; confirm disk sizes before capacity commitment |
| pve3, pve4 | Convert controller to HBA/IT (or add direct-attach disks) and build ZFS mirror vdevs; add 2×SSD mirror if SSD VM storage is required | No ZFS layout or SSD tier exists today; adding SSDs is a scope/cost decision |

Hypothetical ZFS property baseline candidates (Document 1 §6.3, not universal settings):

- Mirrors preferred for VM workloads; ashift 12 for 4K-sector devices after confirming physical sectors.
- `compression=lz4`; `atime=off` where application requirements allow; `dedup=off`; safe default `sync`.
- `recordsize` and `volblocksize` tested per guest workload; 16K volblocksize is only an initial test value.
- No SLOG, L2ARC or special vdev in the first design iteration; evaluate only from measured workload evidence.
- Scheduled scrubs and pool health monitoring; local snapshots are short-term recovery only, not backups.

### 3.3 Availability, backup and network

- **Replication:** ZFS replication between hosts with a schedule derived from measured RPO; failures are monitored for last successful sync age. Replication does not replace backups.
- **Application replication:** retained for database guests; VM rollback is not a substitute for replica-set recovery.
- **Backup:** VM 10 (backup server) must be moved to an independent failure domain, or at minimum its datastore and an offsite copy must be independent of pve4. Encrypted backup key custody and restore testing are prerequisites.
- **Firewall/gateway:** VM 2 on pve1 is a single point for firewall, gateway and OOBM DHCP. Before pve1 is rebuilt, the firewall/gateway role must be relocated or made redundant, and OOBM/DHCP addressing made stable.
- **Cluster network:** confirm or add a second Corosync path on a separate physical path; explicitly configure migration and replication networks; measure Corosync latency against the < 5 ms requirement and test under backup/replication load. Upgrade beyond 1 GbE where measured replication or migration windows require it.

## 4. Hypothetical migration sequence

The sequence follows Document 2 Phase 0 to Phase 7. Each phase is gated: a failed gate stops the programme, and no production change occurs before approval.

| Phase | Hypothetical actions in this environment | Gate before proceeding |
| --- | --- | --- |
| 0: Discovery and baseline | Confirm cluster membership/quorum/Corosync; controller mode and disk models/sizes/health; PVE, OpenZFS and PBS versions and patch state; VM 8 disk layout; VM 11 placement; database topology and write concern; backup configuration; RPO/RTO and owners | Baseline verified and accepted; critical unknowns assigned |
| 1: Backup and recovery readiness | Establish an independent backup target and offsite copy; move or duplicate the backup role off pve4's failure domain; verify encryption key recovery and complete a representative restore test | Restore proven; backup independent of the host being changed |
| 2: ZFS storage preparation | Use pve2 as the first candidate after evacuating VM 4: confirm HBA/IT mode, build HDD ZFS mirror vdevs, validate the existing SSD mirror, test pool properties, scrubs and capacity; assess pve3/pve4 controller conversion and SSD requirement | Controller modes confirmed; ZFS pool layout validated on a pilot host |
| 3: Pilot guest migration | Migrate one low-risk guest to the pilot ZFS pool; test snapshot, backup, restore, replication, rollback and guest startup behavior | Pilot acceptance criteria met |
| 4: Migration waves | Migrate guests by wave with service-owner windows: low-risk and supporting guests first; application primary/standby under tested failover; database members one at a time using database-level failover; Windows and LXC guests with quiesce/restart tests; VM 10 last after relocation | Each wave accepted; no capacity or rollback gate breached |
| 5: Replication and availability | Configure ZFS replication and test actual RPO; validate HA rules and placement; test Corosync under backup/replication load; verify surviving-node capacity | UAT replication, quorum, placement and capacity evidence retained |
| 6: ZFS-root host rebuild assessment | Decide separately whether hosts require ZFS-root rebuild; confirm current boot device and root placement; do not combine with guest storage migration | Host rebuild design approved as a separate change |
| 7: Controlled host rebuild and cluster rejoin | Rebuild one host at a time: evacuate guests, preserve configuration, remove/rejoin the node as required, verify quorum and HA state before the next host | Each node accepted; no second node in rebuild concurrently |

### 4.1 Tentative host and guest order

- **Host rebuild order (hypothetical):** prepare pve2 first (lightest load) as the pilot/staging host; rebuild remaining nodes one at a time using pve2 as capacity buffer; keep pve1 until the firewall/gateway has been relocated or made redundant; keep pve4 until the backup server has been moved or protected.
- **Guest wave order (hypothetical, to be adjusted by service owners):**
  1. Unassigned low-risk guest (VM 11, once placed) and supporting containers with accepted restart interruption.
  2. Application standby and primary (VM 4, VM 1) under tested failover.
  3. Database members one at a time (VM 3, VM 7, VM 8) with database-level failover and member resync; never silently roll back a member to an old VM snapshot.
  4. Remaining application and media guests (VM 6, VM 5, VM 9); VM 10 after independent backup readiness.
- **Evacuation check:** pve2's derived spare capacity can be the first staging buffer (approximately 2.56 TB free and most RAM/CPU free), but guest storage placement and actual utilization are not yet captured; confirm before moving any guest.

## 5. Rollback approach

- Retain existing storage and verified backups until each wave is accepted. Every wave needs a known source state, a verified backup, an approved rollback path and an authoritative-write decision point.
- Converting a hardware RAID10 controller to HBA/IT mode is destructive to that array: in-place rollback to the old storage layout will not be possible. Restore from tested backups is the rollback path for host rebuilds.
- Do not reattach a stale disk copy after writes resume on the source. The host rebuild sequence must identify when the source becomes read-only or is no longer authoritative.
- LXC migration is restart-based; record the service interruption and application acceptance per guest.

## 6. UAT focus for this baseline

UAT must use representative hardware, storage and workloads (Document 2 §15.1). The 2-node UAT cluster previously audited does not match this four-host hardware and storage profile; confirm whether it is acceptable as representative or provision an equivalent target environment.

Priority evidence for this environment:

- UAT-01, UAT-04, UAT-05: storage baseline, scrub impact and degraded-pool performance under database workload.
- UAT-02, UAT-03: disk failure, replacement and resilver on the chosen ZFS mirror layout.
- UAT-07, UAT-08: replication completion and actual RPO; interruption and retry behavior.
- UAT-09 through UAT-15: quorum, fencing, QDevice-equivalent failure cases as applicable, Corosync under load, surviving-node capacity and HA placement.
- UAT-16, UAT-17, UAT-18: migration with local disks; replication-assisted migration; LXC restart migration.
- UAT-19, UAT-20: PBS restore and offsite/key recovery.
- UAT-21, UAT-22: database failover and backup/restore.
- UAT-27, UAT-28, UAT-29, UAT-30: guest identity restore behavior, firewall validation, backup during maintenance and rollback rehearsal.

## 7. Decisions and gates before execution

1. **Storage controller mode:** confirm whether pve1–pve4 controllers can provide HBA/IT or pass-through; if not, ZFS cannot use the hardware RAID10 HDD capacity.
2. **SSD requirement:** decide whether pve3 and pve4 receive SSD mirrors for VM storage or whether HDD-only ZFS is tested and accepted.
3. **Capacity and backup placement:** move VM 10's backup role out of pve4's failure domain, add offsite capacity and confirm restored capacity for snapshots, replication and rebalancing.
4. **Network readiness:** confirm switch, VLAN/MTU and path design; provide a second Corosync path; explicitly configure and test migration/replication networks.
5. **Firewall/gateway handling:** relocate or make redundant VM 2 before changing pve1, and make iDRAC/OOBM addressing stable.
6. **Cluster and platform confirmation:** confirm cluster topology/quorum, PVE/OpenZFS/PBS releases, patch state, firmware, disk health and ECC/PLP attributes.
7. **Workload targets:** capture MongoDB write concern/topology, application standby behavior, RPO/RTO, performance targets, maintenance windows and owners; resolve VM 8 disk layout and VM 11 placement.
8. **Representative UAT:** confirm the UAT environment meets the representative-hardware requirement before scheduling UAT evidence.

## 8. Status and recommendation

**Initial position:** proceed with the Alternative C assessment under **GO WITH CHANGES**. The four-node hardware shape, CPU and memory headroom, and separated workload placement make a local-ZFS migration worthy of further evaluation. The hardware RAID/ZFS incompatibility, SSD asymmetry, pve4 capacity and backup co-location, single network path, firewall placement and missing platform evidence are the conditions that must be resolved before a migration plan can be approved.

**Production migration remains NOT ENOUGH EVIDENCE.** This report is a first hypothetical planning draft; it does not authorize host rebuilds, storage reconfiguration, or production changes.
