# Proxmox VE ZFS Migration Gates Review

**Supporting documents:** INFRA-ARCH-PVE-ZFS-001, Architecture Feasibility Assessment, Revision 0.5; INFRA-MIG-PVE-ZFS-001, Proxmox VE and ZFS Migration Plan and UAT Programme, Revision 0.5; Proxmox VE Environment Baseline, Revision 0.2; Proxmox VE ZFS Evaluation Observations, Revision 0.1  
**Revision:** 0.1  
**Date:** 23 December 2026  
**Status:** Draft for technical review — assessment only, not an execution authorization  
**Evidence basis:** Review of a received proposal against the supplied environment baseline; no live host audit was run  
**Scope:** Independent review of the proposed implementation gates (Gate 1 to Gate 4) and final architecture recommendation for the four-host Proxmox VE environment.

---

## Revision history

| Revision | Date | Changes |
| --- | --- | --- |
| 0.1 | 23 Dec 2026 | Initial review of the received implementation gates and final architecture recommendation. |

---

## 1. Purpose and assessment basis

This review checks the received proposal — its implementation gates (Gate 1 to Gate 4) and its final architecture recommendation — against the Proxmox VE Environment Baseline and Documents 1 and 2.

The proposal is technically sound overall: its sequencing, cautions about ZFS integrity, replication and HA testing, backup independence and rollback retention are consistent with the architecture and migration documents. The corrections below are environment-specific adaptations and a few precision fixes.

## 2. Assessment summary

| Proposal item | Verdict | Main qualification |
| --- | --- | --- |
| Gate 1: Establish the real baseline | Holds up; needs additional discovery fields | Missing cluster/quorum/HA/Corosync, controller mode (HBA/IT versus RAID), disk models/health/endurance, firmware and switch/network redundancy |
| Gate 2: Prove recovery before migration | Holds up; backup independence is not yet met | PBS (VM 10) is on pve4 in the same failure domain; an independent or offsite copy is a prerequisite. GitLab is not evidenced in the baseline |
| Gate 3: Pilot local ZFS | Holds up in principle; storage prerequisites are not met | ZFS mirror beside existing storage is available only on pve1/pve2 SSD today; pve3/pve4 have hardware RAID10 only. A pve1/pve2 pilot does not represent pve3/pve4 |
| Gate 4: Test replication and HA separately | Holds up; needs fencing, quorum and dual-writer checks | Verify watchdog/self-fencing, quorum state, target capacity and prevention of two writable copies; database failover stays at the application layer |
| Final architecture recommendation | Holds up with environment corrections | Use four nodes (at least three), not three; local mirrors require HBA/IT validation; independent backup and offsite storage are prerequisites; Ceph/shared storage requires a storage-network/OSD design |

## 3. What holds up

- **Gate 1:** Correct that an XFS/ext4 Proxmox host does not mean VM disks are stored on XFS or ext4; the actual backend (for example LVM-thin) must be identified before choosing a migration method.
- **Gate 2:** Correct that a successful backup job does not prove recoverability; representative workloads must be restored and application data verified. Restore time must be measured.
- **Gate 3:** The pilot test set is right — live storage migration, boot/shutdown, backup from ZFS, scrub, disk replacement and resilver, alert delivery and replication to another node.
- **Gate 3 integrity note:** Correct that ZFS checksums detect corruption only; automatic repair requires redundant copies such as mirrors or RAIDZ. Backups remain necessary because ZFS does not protect against deletion, ransomware, application corruption or total host loss.
- **Gate 4:** Correct to test replication without HA first, measure actual replication lag, interrupt the network, confirm job failure, recover from the latest replica, then enable HA for one pilot VM and measure failure detection, restart time, data loss and application recovery.
- **Final recommendation:** Local ZFS mirrors with independent PBS, scheduled replication and HA only after testing are consistent with Documents 1 and 2. Keeping old storage until each wave passes checks and completes a verified backup is correct. Redesigning toward Ceph or redundant shared storage rather than raising HA settings when replication lag is unacceptable is also correct.

## 4. Corrections for this environment

1. **Four nodes, not three.** "Use three Proxmox nodes" should read "at least three — the production baseline has four (pve1–pve4)". Four nodes give a 3-of-4 quorum; cluster membership and the quorum design must be confirmed. Do not reduce to three.
2. **Gate 1 is missing critical discovery fields.** Add cluster membership/quorum/Corosync/HA/watchdog state, **storage controller mode (HBA/IT versus RAID)**, disk models/health/endurance, firmware versions and switch/network redundancy. The baseline's controller mode is a gating fact for ZFS on pve3/pve4.
3. **"Mirrored ZFS pool beside existing storage" is not universally available here.** pve1/pve2 have a 480 GB SSD ZFS mirror but hardware RAID10 HDD; pve3/pve4 have hardware RAID10 only. No free-bay or spare-disk evidence is supplied. Controller conversion or added disks is a prerequisite. A pve1/pve2 pilot is not representative of the pve3/pve4 storage path, so those paths must be validated separately.
4. **Gate 2's independent backup target does not exist yet.** PBS (VM 10) runs on pve4, sharing the host, RAID10 and failure domain with production guests. Before migration or host rebuild, the backup role must move off pve4 or gain an independent offsite copy. Remove GitLab from the gate unless that workload is in scope; restore the actual database guests (VM 3, VM 7, VM 8) and a container instead.
5. **Do not test disk removal on production.** Gate 3's disk replacement and resilver test must use spare disks or a controlled pilot, not a production disk.
6. **Gate 4 needs fencing and quorum details.** Verify watchdog and self-fencing behavior, quorum state, target-node capacity and prevention of two writable copies. HA should be enabled only for eligible replicated guests. Keep database failover at the application layer; VM HA restart is not a database failover mechanism. For a four-node cluster, quorum is 3 of 4 votes; a QDevice is not needed for basic quorum, but the cluster design must still be confirmed.
7. **The final recommendation needs hardware and network caveats.** Local ZFS mirrors require HBA/IT or direct-disk validation (and SSD capacity on pve3/pve4 if SSD mirrors are required). "Ceph or shared storage" implies a 10 GbE/storage-network design and an OSD or shared-array design that the baseline does not currently contain; it is a storage/network upgrade decision, not a configuration change.

## 5. Adapted gate sequence for this baseline

- **Gate 1 — Verified baseline:** confirm cluster/quorum/Corosync/HA design, controller modes, disk models/sizes/health, PVE/OpenZFS/PBS versions and patch state, actual VM disk backends, all auxiliary volumes and snapshots, switch/network redundancy, UPS/monitoring and workload RPO/RTO.
- **Gate 2 — Independent recovery:** relocate or duplicate the backup server off pve4's failure domain, add offsite or offline protection and key escrow, and restore representative database and container workloads with measured restore time.
- **Gate 3 — Representative ZFS pilot:** validate the HBA/IT path, build and test a ZFS mirror on a representative host, test migration/scrub/resilver on spare disks/alert delivery/replication to a second ZFS-capable node, and separately validate pve3/pve4 once their storage path is ready.
- **Gate 4 — Replication then HA:** measure actual replication lag and failure recovery before enabling HA; test controlled node power-off, fencing, quorum, target capacity and application recovery; enable HA only for eligible replicated guests.
- **Adapted final recommendation:** use the existing four-node cluster with local ZFS mirrors after direct-disk and SSD/HDD validation, independent offsite PBS storage, scheduled replication and tested HA. If measured replication lag is unacceptable, treat Ceph or redundant shared storage as a storage/network design change, not as a tuning adjustment.

## 6. Status

**Assessment status:** GO WITH CHANGES for continued assessment.

**Production migration decision:** NOT ENOUGH EVIDENCE.

This review is a planning record only. It does not authorize storage changes, host rebuilds, HA configuration or production migration.
