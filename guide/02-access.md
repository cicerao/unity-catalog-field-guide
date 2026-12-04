# 2. Access

Three layers, in the order I set them up: who a person is, what they may open, and which rows and columns they may see inside it.

## Who a person is

Identities come from the identity provider, at the account level. Groups are defined there too. Databricks only receives them.

I use three kinds of group, and I keep them apart:

- **Role groups** say what someone does: `people-analysts`, `finance-controllers`, `operations-supervisors-north`. Grants on data go to these.
- **Steward groups** own a domain: `people-stewards`. They hold ownership or `MANAGE` on the schema and decide who gets in.
- **Platform groups** run the platform: `platform-engineers`. They own the catalogs and the `governance` schema.

Jobs and pipelines run as service principals. A person never has `MODIFY` on a production table.

## What they may open

To read a table a principal needs three things: `USE CATALOG` on the catalog, `USE SCHEMA` on the schema, and `SELECT` on the table. I grant at the schema level and let it flow down.

```sql
GRANT USE CATALOG ON CATALOG prod TO `people-analysts`;
GRANT USE SCHEMA, SELECT ON SCHEMA prod.people TO `people-analysts`;
```

`BROWSE` is the grant I give widely. It lets everyone see that a table exists, with its description, and request access to it. It shows no data. Discovery without exposure is what stops people from keeping private copies.

## Do

- Grant to groups. Always. A grant to one person is a decision nobody will find again.
- Grant `BROWSE` on catalogs to all account users, and configure where access requests go.
- Give ownership of each schema to its steward group, and let that group grant access. The platform team should not be the queue for every request.
- Reserve `MODIFY` on production tables for service principals.
- Be sparing with `ALL PRIVILEGES` and with `MANAGE`. Whoever has `MANAGE` can hand the object to anyone.
- Write grants as code, in the same repository as the pipelines, promoted like any other change.

## Avoid

- Granting on the catalog because it is quicker. You have just granted on every table anyone creates there next year.
- Groups created inside a workspace. They do not exist at the account level and cannot hold Unity Catalog grants.
- A metastore admin group with twenty members. Metastore admin is optional. Most days nobody should hold it.
- Fixing an urgent request with a direct grant and meaning to clean it up later.

## Which rows and columns

Two mechanisms do the same job at different scales. I have run the first in production, on Unity Catalog and on Snowflake. The second I know from the documentation.

**Table level filters and masks.** A SQL function attached to one table or one column.

```sql
CREATE FUNCTION prod.governance.mask_tax_id(tax_id STRING) RETURNS STRING
RETURN CASE WHEN is_account_group_member('people-payroll') THEN tax_id
            ELSE concat('***', right(tax_id, 3)) END;

ALTER TABLE prod.people.employee ALTER COLUMN tax_id SET MASK prod.governance.mask_tax_id;
```

**Tag based policies (ABAC).** You tag columns with a governed tag such as `pii = tax_id`, and one policy on the catalog or schema masks every column that carries the tag, in every table, including tables created later.

```sql
CREATE POLICY mask_tax_ids
ON CATALOG prod
COLUMN MASK prod.governance.mask_tax_id_plain
TO `account users` EXCEPT `people-payroll`, `etl-service-principal`
FOR TABLES
MATCH COLUMNS has_tag_value('pii', 'tax_id') AS c
ON COLUMN c;
```

How I choose:

| | Table level | Tag based policy |
|---|---|---|
| Good for | A handful of tables with a rule of their own | The same rule across many tables |
| Who controls it | The table owner | Whoever has `MANAGE` on the catalog or schema. A table owner cannot override it |
| New tables | Someone has to remember | Covered as soon as the column is tagged |
| Maturity | Established | Core is available. Policies on views and at the metastore level are in beta as of December 2026 |

For a platform with more than a few sensitive tables, the policy is the better design, because it does not depend on memory. Start with table level rules if you need something working this week, and plan the move.

## The rules that bite

These are in the documentation, and each one has surprised someone in production.

- **One filter per table per user.** If two different row filters resolve for the same person on the same table, the query fails. Design the taxonomy so that cannot happen.
- **The identity that refreshes a materialized view is the identity the rule sees.** If the pipeline's service principal is subject to a mask, the materialized view stores masked data forever. Exempt the pipeline identity in the policy, and then protect the materialized view with its own rule.
- **Exempt identities see everything.** Every name in an `EXCEPT` clause is a person or job with unfiltered access. Keep that list short and review it.
- **Old runtimes cannot read protected tables.** Tag based policies need Databricks Runtime 16.4 or serverless. A cluster on an older runtime gets no access. Find those clusters before you turn the policy on.
- **Clones and time travel are restricted** on tables with these rules.
- **A search index does not inherit the rule.** Chapter 3 is about that.

## Performance

A row filter runs on every query against the table. Keep the function simple: a `CASE` on group membership is cheap. A subquery against a mapping table on every row is not. When the rule truly needs a mapping, such as "a manager sees their reports", keep the mapping table small, and test the filter on the largest table before you ship it.

Use SQL functions. The documentation recommends them over Python functions in a filter or mask.

## Sources

- [Unity Catalog best practices](https://docs.databricks.com/aws/en/data-governance/unity-catalog/best-practices)
- [Row filters and column masks](https://docs.databricks.com/aws/en/data-governance/unity-catalog/filters-and-masks/)
- [Attribute based access control](https://docs.databricks.com/aws/en/data-governance/unity-catalog/abac/)
- [Create and manage row filter and column mask policies](https://docs.databricks.com/aws/en/data-governance/unity-catalog/abac/policies)
