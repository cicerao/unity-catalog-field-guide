# 6. Three domains

The same five mechanisms, applied to three parts of a company. The rules differ because the risk differs. The scripts are in [`sql/`](../sql/).

## People (HR)

**What is at stake.** Salaries, tax identifiers, addresses, absence records. A mistake here is personal, and people remember it.

**Who reads.** Payroll sees everything. HR analysts see everything except tax identifiers. A manager sees their own reports. Everyone else sees headcount and nothing below it.

**How I set it up.**

- `prod.people` is owned by `people-stewards`. Almost nobody has `SELECT` on the base tables.
- Personal columns carry a governed tag, `pii`, with values such as `tax_id`, `salary`, and `address`. One policy per tag value masks them across the schema, with payroll and the pipeline identity exempt.
- The row rule is "a manager sees their reports". It reads a small mapping table of manager to employee, kept in `prod.governance` and rebuilt daily from the HR system. This is the one place where I accept a mapping table inside a filter, and I test it on the largest table before shipping. On the platform I ran, that table was a position history of more than 600 million rows.
- Most people get aggregated views: headcount by cost center and month, with a minimum group size so that a team of one does not reveal a salary.

**GenAI here.**

- A Genie Agent for HR analysts over the aggregated views, with headcount defined in a metric view. The definition has to be settled before the agent exists. When I built an HR assistant, operations counted everyone on the shift schedule and HR counted from the time clock. The time clock won, because payroll pays against it, and that sentence went into the semantic definition.
- Documents (policies, agreements) go to AI Search in two indexes: one for all employees and one for HR only. The index does not apply row filters, so the split is in the source and in the grants.
- No agent tool returns a row about a named person unless it runs as the user asking.

**What to avoid.** An assistant with access to base tables "because it is only for HR". The HR team has interns too.

## Finance

**What is at stake.** Numbers that are reported outside the company, and numbers that are not final yet.

**Who reads.** Controllers see every entity. A cost center owner sees their cost centers. During the close, only the closing team sees the open period.

**How I set it up.**

- `prod.finance` is owned by `finance-stewards`. The ledger tables carry `entity` and `cost_center` on every row.
- The row rule is group membership, which is cheap: members of `finance-controllers` see everything, and members of `finance-entity-br` see entity `BR`. No mapping table.
- The open period is a second condition in the same filter function. One filter per table, with both rules inside it, because two different filters on one table for one user is an error.
- Every gold table is reconciled against the ERP on every run, and the reconciliation result is a table that finance can read. Trust in finance data comes from that table, and from nothing else.
- Managed tables only, and `MODIFY` only for the pipeline's service principal. Nobody corrects a number by hand in the warehouse.

**GenAI here.**

- A Genie Agent is useful for "why did this cost center move", with the comparison logic in a function so that the arithmetic is SQL and not the model's.
- The benchmark for that agent includes last month's closed numbers. If a change to an instruction moves a closed number, the change does not ship.
- I keep generative features away from anything that posts or adjusts. An agent may prepare a journal entry as a request. A person approves it.

**What to avoid.** Letting an assistant answer from the open period for a general audience. A number that changes tomorrow, quoted today, is the fastest way to lose finance as a user.

## Field operations

**What is at stake.** Less confidentiality, more volume and more consequences. A wrong number sends a crew or a mechanic to the wrong place.

**Who reads.** A site supervisor sees their site. Operations managers see all sites. Maintenance sees machine data for every site. Contractors see their own machines and nothing else.

**How I set it up.**

- `prod.operations` holds production, machine telemetry, and inventory. Files from the field, such as tablet exports and machine logs, land in a volume, with grants like a table.
- The row rule is by site, through groups: `operations-supervisors-north` sees `north`.
- The business rules that matter are about time. A production day runs from 06:00 to 06:00, and a night shift belongs to the day it started. That rule is in the gold table and in a metric view, so that no dashboard and no agent applies its own calendar.
- Pipelines carry expectations on the data: ranges, required fields, and a quarantine for rows that fail.

**GenAI here.**

- A Genie Agent per audience: one for supervisors over production, one for maintenance over machine data. Two small agents, each with its own benchmark.
- An app for the control room, running as the user, so the supervisor of one site sees one site without any filter written in the app.
- Agent actions, such as asking for a maintenance window, create a request that a person approves.

**What to avoid.** Treating operational data as low risk and skipping the rules. The contractor who can see every site's production can estimate your costs.

## What the three have in common

- The steward of the domain owns the schema and the definitions.
- The rule is in the catalog, and every reader inherits it: notebook, dashboard, Genie Agent, app.
- Each GenAI feature was checked against the question from chapter 3: whose permissions did it use?
- There is an evaluation set, and it contains cases where the right answer is nothing.
