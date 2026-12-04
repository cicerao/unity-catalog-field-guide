# 5. Operations

Governance that nobody checks decays. Everything in this chapter is a query on a schedule, with a named person who reads the result.

## System tables

The `system` catalog holds the platform's own records. These are the ones I use:

| Table | What I use it for |
|---|---|
| `system.access.audit` | Who did what: grants, logins, reads of sensitive tables, changes to policies |
| `system.access.table_lineage` and `column_lineage` | What reads a table, and what breaks if it changes |
| `system.billing.usage` with `system.billing.list_prices` | Cost by workspace, job, warehouse, and tag |
| `system.query.history` | Slow and expensive queries on warehouses and serverless |
| `system.compute.warehouses` and `warehouse_events` | Warehouses that run with nobody using them |
| `system.lakeflow.job_run_timeline` | Job durations and failures over time |
| `system.ai_gateway.usage` | Model requests, tokens, and latency through Unity Gateway |

Access to system tables is itself a grant: `USE CATALOG` on `system`, plus `USE SCHEMA` and `SELECT` on the schemas a team needs. The finance team can have billing without having audit.

Most system tables keep 395 days. If an auditor may ask about last year, copy what you need into your own tables before the window closes.

## The four reviews

**Access, every quarter.** For each sensitive schema: which groups have access, who is in them, and who actually read the data in the last 90 days. A group that has had access for a year and never queried is a grant to remove. The steward of the domain signs the list.

**Exemptions, every quarter.** Every principal named in an `EXCEPT` clause of a policy sees unfiltered data. List them, and ask whether each one still needs to be there.

**Cost, every month.** Spend by tag, with the ten most expensive jobs and warehouses and their owners. On one platform I ran, this review found warehouses that had been running around the clock with no business reason, and the cost of those fell 70 percent after I went through them one by one. That was on Snowflake. The review is the same on any platform that bills by the hour.

**Lineage, before any change.** Before altering or dropping a gold table, read its downstream lineage. The people who own what you find get told before the change, not after.

## Do

- Require tags on jobs, warehouses, and clusters with a compute policy, so that every dollar has an owner.
- Alert on a short list of events: a grant on a sensitive schema, a change to a policy or mask function, a new member in a steward group, a new metastore admin.
- Keep grants, policies, and functions in the repository. The audit log tells you what changed. The repository tells you what it was supposed to be.
- Give stewards a dashboard of their own domain's access. People review what they can see.

## Avoid

- An audit log that is only opened during an incident.
- Cost reports with a large "untagged" line.
- Using lineage as documentation and never as a pre change check.
- Assuming a table is unused because nobody you know uses it. Query the lineage and the audit log.

## Sources

- [Monitor account activity with system tables](https://docs.databricks.com/aws/en/admin/system-tables/)
