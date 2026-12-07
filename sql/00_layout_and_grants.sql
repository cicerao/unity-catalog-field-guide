-- Layout and grants for one environment. Run as a platform engineer with CREATE CATALOG.
-- Written against the Databricks documentation in December 2026. Run it in a development metastore first.
-- The groups are account level groups synchronized from the identity provider. Create them there, not in a workspace.
-- This design ran in production on a platform I built. The script is a rewrite with invented names.

CREATE CATALOG IF NOT EXISTS prod COMMENT 'Production. Bound to the production workspace.';
ALTER CATALOG prod OWNER TO `platform-engineers`;

-- Everyone may see that data exists and ask for it. BROWSE shows no data.
GRANT BROWSE ON CATALOG prod TO `account users`;

CREATE SCHEMA IF NOT EXISTS prod.governance COMMENT 'Filter and mask functions and the mapping tables they read. Owned by the platform team.';
CREATE SCHEMA IF NOT EXISTS prod.people     COMMENT 'People data. Steward: people-stewards.';
CREATE SCHEMA IF NOT EXISTS prod.finance    COMMENT 'Finance data. Steward: finance-stewards.';
CREATE SCHEMA IF NOT EXISTS prod.operations COMMENT 'Field operations data. Steward: operations-stewards.';

-- The steward group of each domain owns its schema and decides who gets in.
ALTER SCHEMA prod.people     OWNER TO `people-stewards`;
ALTER SCHEMA prod.finance    OWNER TO `finance-stewards`;
ALTER SCHEMA prod.operations OWNER TO `operations-stewards`;
ALTER SCHEMA prod.governance OWNER TO `platform-engineers`;

-- Readers. USE CATALOG and USE SCHEMA are prerequisites, and SELECT at the schema level flows down to new tables.
-- One principal per GRANT statement.
GRANT USE CATALOG ON CATALOG prod TO `people-analysts`;
GRANT USE CATALOG ON CATALOG prod TO `finance-controllers`;
GRANT USE CATALOG ON CATALOG prod TO `operations-managers`;
GRANT USE SCHEMA, SELECT ON SCHEMA prod.people     TO `people-analysts`;
GRANT USE SCHEMA, SELECT ON SCHEMA prod.finance    TO `finance-controllers`;
GRANT USE SCHEMA, SELECT ON SCHEMA prod.operations TO `operations-managers`;

-- Readers get no grants on prod.governance. Before going live, query a protected table as a reader with no
-- access to this schema and confirm that the filter and the mask resolve for them.

-- Only the pipeline writes. No person holds MODIFY on production.
GRANT USE CATALOG ON CATALOG prod TO `etl-service-principal`;
GRANT USE SCHEMA, SELECT, MODIFY, CREATE TABLE ON SCHEMA prod.people     TO `etl-service-principal`;
GRANT USE SCHEMA, SELECT, MODIFY, CREATE TABLE ON SCHEMA prod.finance    TO `etl-service-principal`;
GRANT USE SCHEMA, SELECT, MODIFY, CREATE TABLE ON SCHEMA prod.operations TO `etl-service-principal`;

-- Files from the field are governed like tables.
CREATE VOLUME IF NOT EXISTS prod.operations.field_files COMMENT 'Tablet exports and machine logs.';
GRANT READ VOLUME ON VOLUME prod.operations.field_files TO `operations-managers`;
