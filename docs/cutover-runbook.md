# Cutover and rollback runbook

Status: **draft for rehearsal; not executed**. Baseline: offline migration to Azure SQL Database. This procedure becomes executable only when the selected tool, commands, owners, timings and evidence locations below are filled in from the actual source inventory.

## Rehearsal inputs

| Input | Required value |
|---|---|
| Source SQL version, edition and database | Pending inventory |
| Source size and business data checks | Pending inventory |
| Migration tool/version and exact command file | Pending compatibility assessment |
| Maximum write outage | Pending business requirement / lab objective |
| Measured migration and source-recovery duration | Not measured |
| Rehearsal dataset | Synthetic; no customer data |
| Source and target application endpoints | Pending implementation |
| Writer inventory | Web application, invoice scheduler, integration jobs; confirm completeness |
| Decision owner | Project owner in lab; change/business authority in enterprise |
| Execution owners | Project owner in lab; application, database and network operators in enterprise |

Maintain a timestamped log. Record the chosen infrastructure revision, application build, database/schema revision and migration tool version so the rehearsal can be repeated.

## Entry gate

1. Confirm schema/feature compatibility and target capacity.
2. Complete a rehearsal on representative synthetic data and retain its results.
3. Prove backup readability through a restore and data check.
4. Verify target private DNS, connectivity, identity and monitoring.
5. List and test the stop/start procedure for every writer, including invoice jobs and integrations.
6. Establish an application maintenance mode and test that it rejects business writes.
7. Reserve enough of the maintenance window to restore source service if migration validation fails.
8. Assign the write-enable decision owner. Define error/latency thresholds before execution.

The deadline to abandon migration must be earlier than the outage limit by the measured source-recovery time plus an agreed contingency. Do not invent a duration before rehearsal.

## Execution sequence

| Step | Action | Evidence / gate |
|---|---|---|
| 1 | Enter maintenance mode; stop source web writes, invoice scheduler and integration writers | Stop log and writer inventory checked |
| 2 | Drain transactions and fence source business-write identities | No in-flight business writes; rejected-write test |
| 3 | Keep target business writers disabled; preserve source recovery point | Recovery point identifier and read-only validation |
| 4 | Execute the selected offline schema/data migration | Tool log, duration and error report |
| 5 | Compare schema, key row counts, business totals and representative records | Documented reconciliation, no unexplained discrepancy |
| 6 | Validate target permissions, authentication, read paths and integrations | Smoke-test results; notifications suppressed |
| 7 | Assess elapsed time and all go/no-go criteria | Decision owner records proceed or source rollback |
| 8 | Route users to the target while maintenance mode remains active | Target health and routing confirmed |
| 9 | Explicitly enable target writes; keep source fenced | Timestamp marks the end of simple source rollback |
| 10 | Execute a uniquely identified order/invoice test and enable the target scheduler once | Transaction identifiers and duplicate-prevention check |
| 11 | Monitor business correctness, errors, latency and batch execution | Hypercare log and assigned owner |

Any committed target write, including a smoke-test transaction, must be accounted for when determining whether the simple rollback path still applies.

## Path A — Before target business writes

1. Stop/fence the target and verify that no authoritative business write occurred there.
2. Validate the unchanged source database and application.
3. Restore source routing, then remove the source write fence and start its scheduler once.
4. Verify order creation, read-back and invoice scheduling on the source.
5. Record the failed migration reason and keep target evidence for diagnosis.

Pass condition: service restored within the agreed outage window, source remains authoritative, and no duplicate job is active.

## Path B — After target business writes

The default is to preserve the target as authoritative and attempt recovery forward. There is no assumed reverse replication or automatic conflict resolution.

1. Enter maintenance mode; stop all source and target business writers.
2. Preserve target logs and a recoverable copy before any reconciliation.
3. Identify the authoritative records changed since write enablement using a previously validated change-capture/audit mechanism. If no complete mechanism exists, stop: a safe return to the source has not been established.
4. If a return is required, rehearse the approved reconciliation against an isolated source copy. Resolve identifiers, dependencies, deletions and duplicate invoices.
5. Compare row-level changes and business totals; obtain database and business-owner acceptance.
6. Only then promote the reconciled source, change routing and restart one set of writers.

Path B is an escalation procedure, not a tested reconciliation implementation. Until it is implemented and rehearsed, advertise rollback only **before target writes**. DNS reversal is not a database recovery mechanism.

## Required evidence and exit

- Before/after dataset checks and migration logs.
- Measured write outage, separated from total rehearsal duration.
- Path A rollback rehearsal and observed recovery duration.
- A deliberate post-write failure showing that operators preserve target data and block unsafe source reopening.
- Known limitations of Path B, including any untested reconciliation capability.
- Hypercare exit criteria, recovery ownership and source retention/decommission decision.

Do not decommission the source or describe RTO/RPO as achieved until the relevant recovery test has passed. A small synthetic migration establishes only the behavior and timings of that lab.
