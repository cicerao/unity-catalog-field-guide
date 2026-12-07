# Unity Catalog field guide

How I set up and run Unity Catalog on Databricks, and how the same governance carries into GenAI and Databricks Apps. What to do, what to avoid, and why, with examples from three business domains: people (HR), finance, and field operations.

This is a guide and a set of SQL scripts. It was written in December 2026 and every product claim was checked against the Databricks documentation on that date. Databricks renames things often, so the last section maps the names I use to the ones you may know.

## Who this is for

An architect or lead engineer who has to answer three questions in the same week:

1. How do we organize catalogs so that twenty departments can share one platform without seeing each other's data?
2. Someone wants an assistant on top of the HR tables. What exactly stops it from showing a salary to the wrong person?
3. Should this be a Databricks App?

The documentation answers each feature well. It does not tell you which decision to make first, or which default will hurt in a year. That is what this guide is for.

## The short version

Seven positions I hold. Each one has a chapter behind it.

1. **The catalog is the unit of isolation, and the domain is the unit of ownership.** Environments get catalogs. Domains get schemas, an owner group, and a steward.
2. **Grant to groups that come from the identity provider. Never to a person.** A grant to a person is a grant nobody remembers in a year.
3. **Row and column rules belong in the catalog, once.** A rule written into a report has to be remembered by every future report, app, and agent.
4. **Every GenAI feature is a new reader of your data, and each one enforces access differently.** A Genie Agent runs with the permissions of the person asking. A search index does not apply your row filters. You have to know which is which before the first demo.
5. **The definition comes before the agent.** If two departments mean different things by headcount, the agent will give one of them the wrong number with great confidence.
6. **An app should run as the user whenever the data has per user rules.** An app that runs as its own service principal shows every user the same rows.
7. **Audit is a query you run on a schedule.** Access that is never reviewed only grows.

## Where these positions come from

I built and ran one data platform for six years, for an industrial group with 5,000 employees and six sites in three countries. By the end it had more than 300 daily users in 20 departments and read from more than 50 source systems. It ran on more than one engine. Databricks with Unity Catalog was one of them, next to Snowflake, so I have applied the same access design in both.

Five habits from those years shape every chapter.

I ship something small first and let governance grow with use. My first delivery on that platform was forest inventory, four weeks after I started. The operations manager and his supervisor dropped their spreadsheet and ran the operation from it. A catalog design that nobody uses protects nothing, so a domain enters the catalog when it has an owner and a first use.

I settle the definition before I build the assistant. On the HR assistant, operations counted everyone on the shift schedule and HR counted from the time clock. The time clock won, because payroll pays against it. That assistant, on Snowflake, went on to answer more than 200 questions a week over 2,000 documents, in under a minute. The same questions used to take three to four days.

I make trust something a user can check. The finance marts on Databricks were reconciled against the ERP on every run. When I moved more than 30 jobs to Databricks, the old and the new ran in parallel with reconciliation until the cutover. Pipeline expectations caught duplicated tax amounts and wrong tax rates on invoice items.

I treat cost and access as things to review, with queries, on a schedule. One review of warehouses on Snowflake cut their cost by 70 percent. Chapter 5 has the Databricks version of those queries.

I count a platform as delivered when people use it without me. None of the 20 departments reported to me, and all of them adopted it. Each department head put a name on their own numbers, and I measured each delivery against the manual process it replaced: stockouts down 17 percent, and a 10 percent revenue uplift and a 15 percent cost reduction supported by what ran on the platform.

## Chapters

| | Chapter | The question it answers |
|---|---|---|
| 1 | [Layout](guide/01-layout.md) | Catalogs, schemas, environments, storage, and where a domain lives |
| 2 | [Access](guide/02-access.md) | Groups, grants, ownership, row filters, column masks, and tag based policies |
| 3 | [GenAI on governed data](guide/03-genai.md) | Genie Agents, AI Search, agent tools, the gateway, evaluation, and where access rules stop applying |
| 4 | [Databricks Apps](guide/04-apps.md) | When an app is the right answer, and the two ways it can authenticate |
| 5 | [Operations](guide/05-operations.md) | Audit, lineage, cost, and the access review |
| 6 | [Three domains](guide/06-three-domains.md) | The same rules applied to people, finance, and field operations |

The scripts in [`sql/`](sql/) implement what the chapters describe.

## What I have run and what I have studied

A guide like this is only useful if you know which parts come from production and which come from the documentation.

| Topic | Where it comes from |
|---|---|
| Catalog and schema layout, account groups, grants, ownership | Production. I set up the groups and grants on the platform I ran |
| Volumes, cluster policies, Lakehouse Federation to an on premises SQL Server | Production |
| System tables for access and cost audit | Production |
| Pipelines with expectations, bundles for promotion between environments | Production |
| Genie on three domains: production, HR, and forestry | Production |
| Row filters and column masks | Production, on Unity Catalog and on Snowflake |
| Tag based policies (ABAC) | Studied and written from the documentation. Not run by me in production |
| Databricks Apps | Evaluated for a real use case. We chose another path, and chapter 4 says why and when I would choose differently |
| AI Search and Model Serving | Used on a forestry management system, to answer questions about the system and to support analysis |
| Unity Gateway, MLflow evaluation of agents | Studied. My evaluation sets are in my other repositories |

## What ran in production

The designs in these scripts ran in production on platforms I built. The scripts themselves are a rewrite with invented names, checked against the December 2026 documentation. None of them is a copy of company code, so adapt them to your account and run them in a development catalog first.

| Script | What ran in production | What is written from the documentation |
|---|---|---|
| `00_layout_and_grants.sql` | Groups, grants to groups, ownership by domain, volumes | |
| `01_people.sql` | Row filters and column masks on people data | |
| `02_finance.sql` | Finance marts reconciled against the ERP on every run | The entity and open period filter, on an invented ledger |
| `03_operations.sql` | The production day and shift rule, which I run on Snowflake today | Its Databricks form and the filter by site |
| `04_abac_policies.sql` | | All of it. Tag based policies are the part I have studied and not run |
| `05_audit_queries.sql` | Access and cost review from system tables | The gateway usage note |

## Names that changed

If you learned Databricks before 2026, some of these will be new. The interfaces often keep the old name.

| Name today | Name you may know |
|---|---|
| Genie Agents | Genie spaces |
| Databricks AI Search | Vector Search |
| Unity Gateway | AI Gateway, Mosaic AI Gateway |
| Lakeflow pipeline | Delta Live Tables, DLT |
| Lakeflow Jobs | Workflows, Jobs |
| Declarative Automation Bundles | Databricks Asset Bundles |
| OpenSharing | Delta Sharing |
| Data profiling | Lakehouse Monitoring |
| Standard access mode | Shared access mode |
| Dedicated access mode | Single user access mode |

Source: [Renamed and deprecated Databricks product names](https://docs.databricks.com/aws/en/resources/product-name-changes).

## About me

Cicero Meschke, Orlando, FL. [linkedin.com/in/cicerovm](https://www.linkedin.com/in/cicerovm). The platform behind these opinions is described in [platform-case-study](https://github.com/cicerao/platform-case-study).

## License

MIT
