-- Tag based policies (ABAC): one policy masks every column that carries a governed tag,
-- in every table of the catalog, including tables created later.
--
-- I have not run these in production. They follow the documented syntax as of December 2026.
-- Requirements: governed tags created at the account level, Databricks Runtime 16.4 or above or serverless,
-- and MANAGE on the catalog. A column must not have a table level mask and a policy at the same time.

-- 1. Tag the columns. The tag key and its allowed values are defined once, at the account level.
ALTER TABLE prod.people.employee ALTER COLUMN tax_id         SET TAGS ('pii' = 'tax_id');
ALTER TABLE prod.people.employee ALTER COLUMN monthly_salary SET TAGS ('pii' = 'salary');

-- 2. Mask functions with no group logic inside. The policy decides who it applies to.
CREATE OR REPLACE FUNCTION prod.governance.redact_text(value STRING) RETURNS STRING
RETURN concat('***', right(value, 3));

CREATE OR REPLACE FUNCTION prod.governance.redact_number(value DECIMAL(12, 2)) RETURNS DECIMAL(12, 2)
RETURN CAST(NULL AS DECIMAL(12, 2));

-- 3. One policy per tag value. Payroll is exempt. So is the pipeline identity: without that,
--    a materialized view refreshed by the pipeline would store the masked value permanently.
CREATE OR REPLACE POLICY mask_tax_id
ON CATALOG prod
COMMENT 'Tax identifiers show their last three characters to everyone except payroll.'
COLUMN MASK prod.governance.redact_text
TO `account users`
EXCEPT `people-payroll`, `etl-service-principal`
FOR TABLES
MATCH COLUMNS has_tag_value('pii', 'tax_id') AS c
ON COLUMN c;

CREATE OR REPLACE POLICY mask_salary
ON CATALOG prod
COMMENT 'Salaries are visible to payroll and HR analysts only.'
COLUMN MASK prod.governance.redact_number
TO `account users`
EXCEPT `people-payroll`, `people-analysts`, `etl-service-principal`
FOR TABLES
MATCH COLUMNS has_tag_value('pii', 'salary') AS c
ON COLUMN c;

-- 4. Review who is exempt, every quarter. Every principal in an EXCEPT clause sees unmasked data.
--    Policies are listed in Catalog Explorer on the Policies tab of the catalog, and through SHOW and DESCRIBE.
