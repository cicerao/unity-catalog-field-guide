-- Finance: rows by entity through group membership, and the open period for the closing team only.
-- One filter function holds both rules, because two different filters on one table for one user is an error.
-- Written against the Databricks documentation in December 2026. Run it in a development catalog first.
-- The reconciliation against the ERP ran in production. The ledger and its filter here are invented for the example.

CREATE TABLE IF NOT EXISTS prod.finance.ledger_entry (
  entry_id     BIGINT,
  entity       STRING,
  cost_center  STRING,
  account      STRING,
  period       STRING,       -- 'YYYY-MM'
  amount       DECIMAL(18, 2),
  posted_at    TIMESTAMP
);

-- The period that is still being closed. One row, updated by the closing team's job.
CREATE TABLE IF NOT EXISTS prod.governance.open_period (period STRING);

CREATE OR REPLACE FUNCTION prod.governance.filter_ledger(p_entity STRING, p_period STRING) RETURNS BOOLEAN
RETURN
  -- The open period is visible to the closing team only.
  (is_account_group_member('finance-closing-team')
     OR NOT EXISTS (SELECT 1 FROM prod.governance.open_period o WHERE o.period = p_period))
  AND
  -- Controllers see every entity. Entity groups see their own.
  (is_account_group_member('finance-controllers')
     OR (p_entity = 'BR' AND is_account_group_member('finance-entity-br'))
     OR (p_entity = 'US' AND is_account_group_member('finance-entity-us'))
     OR (p_entity = 'PY' AND is_account_group_member('finance-entity-py')));

ALTER TABLE prod.finance.ledger_entry SET ROW FILTER prod.governance.filter_ledger ON (entity, period);

-- The reconciliation against the ERP, written by the pipeline on every run. Finance reads this table.
CREATE TABLE IF NOT EXISTS prod.finance.reconciliation (
  run_at        TIMESTAMP,
  period        STRING,
  entity        STRING,
  erp_total     DECIMAL(18, 2),
  platform_total DECIMAL(18, 2),
  difference    DECIMAL(18, 2)
);

-- A tool for an agent: the comparison is SQL, so the model reports it and does not compute it.
CREATE OR REPLACE FUNCTION prod.finance.cost_center_change(center STRING, period_a STRING, period_b STRING)
RETURNS TABLE (account STRING, amount_a DECIMAL(18, 2), amount_b DECIMAL(18, 2), change DECIMAL(18, 2))
COMMENT 'Change in each account of one cost center between two closed periods, largest movement first.'
RETURN
  SELECT account,
         sum(CASE WHEN period = period_a THEN amount ELSE 0 END) AS amount_a,
         sum(CASE WHEN period = period_b THEN amount ELSE 0 END) AS amount_b,
         sum(CASE WHEN period = period_b THEN amount ELSE 0 END)
           - sum(CASE WHEN period = period_a THEN amount ELSE 0 END) AS change
  FROM prod.finance.ledger_entry
  WHERE cost_center = center AND period IN (period_a, period_b)
  GROUP BY account
  ORDER BY abs(change) DESC;
