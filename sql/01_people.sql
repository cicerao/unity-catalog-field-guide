-- People (HR): a mask on personal columns and a row rule by manager.
-- Table level version. sql/04_abac_policies.sql shows the tag based version of the masks.
-- Written against the Databricks documentation in December 2026. Run it in a development catalog first.
-- Row filters and column masks on people data ran in production on platforms I built. The script is a rewrite with invented names.

CREATE TABLE IF NOT EXISTS prod.people.employee (
  employee_id   BIGINT,
  full_name     STRING,
  tax_id        STRING,
  cost_center   STRING,
  manager_email STRING,
  monthly_salary DECIMAL(12, 2),
  hire_date     DATE
);

-- Who manages whom, flattened: one row per manager and each person below them, at any depth.
-- Rebuilt daily from the HR system by the pipeline. Kept small on purpose.
CREATE TABLE IF NOT EXISTS prod.governance.manager_reports (
  manager_email STRING,
  employee_id   BIGINT
);

-- Tax identifier: payroll sees it, everyone else sees the last three characters.
CREATE OR REPLACE FUNCTION prod.governance.mask_tax_id(tax_id STRING) RETURNS STRING
RETURN CASE WHEN is_account_group_member('people-payroll') THEN tax_id
            ELSE concat('***', right(tax_id, 3)) END;

-- Salary: payroll and HR analysts see it. Everyone else gets no value.
CREATE OR REPLACE FUNCTION prod.governance.mask_salary(salary DECIMAL(12, 2)) RETURNS DECIMAL(12, 2)
RETURN CASE WHEN is_account_group_member('people-payroll') OR is_account_group_member('people-analysts') THEN salary
            ELSE NULL END;

-- Rows: HR and payroll see everyone. A manager sees the people below them. A person sees their own row.
-- This is the one filter where a mapping table is justified. Test it on the largest table before shipping.
CREATE OR REPLACE FUNCTION prod.governance.filter_by_manager(emp_id BIGINT) RETURNS BOOLEAN
RETURN is_account_group_member('people-payroll')
    OR is_account_group_member('people-analysts')
    OR EXISTS (SELECT 1 FROM prod.governance.manager_reports r
               WHERE r.manager_email = current_user() AND r.employee_id = emp_id);

ALTER TABLE prod.people.employee ALTER COLUMN tax_id SET MASK prod.governance.mask_tax_id;
ALTER TABLE prod.people.employee ALTER COLUMN monthly_salary SET MASK prod.governance.mask_salary;
ALTER TABLE prod.people.employee SET ROW FILTER prod.governance.filter_by_manager ON (employee_id);

-- What most people read: headcount with a minimum group size, so a team of one does not reveal a person.
CREATE OR REPLACE VIEW prod.people.headcount_by_cost_center AS
SELECT cost_center, count(*) AS headcount
FROM prod.people.employee
GROUP BY cost_center
HAVING count(*) >= 5;
