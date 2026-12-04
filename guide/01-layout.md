# 1. Layout

Where things live decides who can be given access to them. Get this wrong and every later grant is a workaround.

## The model in one paragraph

One metastore per region, shared by every workspace in that region. Inside it, catalogs are the unit of isolation. Inside a catalog, schemas organize by domain and layer. Tables, views, volumes, functions, and models live in schemas. Privileges flow downward: a grant on a catalog reaches every schema and table under it, now and in the future.

That last part is the one people forget. A grant on a catalog is a grant on tables that do not exist yet.

## The layout I use

```
prod                      catalog, bound to the production workspace
  people                  schema, owned by the people data stewards
  finance                 schema, owned by the finance data stewards
  operations              schema, owned by the operations data stewards
  governance              schema for filter and mask functions and the mapping tables they read
dev                       same schemas, bound to the development workspace
test                      same schemas
sandbox                   one schema per team, where people may create
```

Environment is the catalog. Domain is the schema. Three reasons:

1. Isolation between environments is the one that must never leak, and the catalog is the strongest boundary. A catalog can be bound to specific workspaces, so production data cannot be read from the development workspace at all, whatever the grants say.
2. Storage follows the catalog. Each catalog gets its own managed storage location, so production data sits in its own bucket.
3. The same code runs in every environment with one variable changed.

When a domain needs stronger isolation than a schema gives, for legal or contractual reasons, it gets its own catalog: `prod_people`. I do that for one or two domains, never for all of them. Twenty domains times three environments is sixty catalogs, and nobody reviews sixty catalogs.

Medallion layers (bronze, silver, gold) are a detail inside the domain. I name schemas `operations_bronze`, `operations_silver`, `operations`. The unsuffixed schema is the one people are meant to read. Most readers never get `USE SCHEMA` on the others.

## Do

- Give every production catalog and schema an owner that is a group. The creator of an object owns it by default, and people leave.
- Use managed tables for anything new. External tables are for a migration you have not finished, for formats the platform does not manage, or for a recovery requirement managed tables do not meet.
- Use volumes for files. A volume is a governed path, with grants like a table.
- Keep the filter and mask functions in one schema, `governance`, owned by the platform team. A function that decides who sees salaries should not be editable by the owner of one table.
- Bind the production catalog to the production workspace.
- Create a `sandbox` catalog where people can create freely. If they cannot experiment there, they will experiment in production.

## Avoid

- One catalog for everything, with environment as a prefix on the table name. You lose workspace binding and separate storage, and one wrong grant crosses environments.
- A catalog per team by default. Catalogs are cheap to create and expensive to govern.
- Granting `READ FILES` on an external location to end users. Path access bypasses table level rules. Give them a volume.
- External tables that another engine also writes to. Two writers and one catalog means the catalog is sometimes wrong.
- Storage that is reachable from outside Unity Catalog. If someone can read the bucket directly, the grants are decoration.
- Leaving the Hive metastore in place "for now". Every table left there is outside lineage, audit, and policy.

## The decision that is hard to undo

Catalog names end up in every query, dashboard, job, and agent instruction. Renaming one later is a migration. Spend an hour on the names with the people who will type them.

## Sources

- [Unity Catalog best practices](https://docs.databricks.com/aws/en/data-governance/unity-catalog/best-practices)
- [Best practices for data and AI governance](https://docs.databricks.com/aws/en/lakehouse-architecture/data-governance/best-practices)
