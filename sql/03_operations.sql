-- Field operations: rows by site through groups, and the production day rule in one place.
-- Written against the Databricks documentation in December 2026. Run it in a development catalog first.
-- The production day rule runs in production on Snowflake today. This is its Databricks form.

CREATE TABLE IF NOT EXISTS prod.operations.machine_hour (
  ts            TIMESTAMP,     -- local time at the site
  site          STRING,
  machine_id    STRING,
  contractor    STRING,
  tons_wet      DOUBLE,
  moisture_pct  DOUBLE,
  downtime_min  INT
);

CREATE OR REPLACE FUNCTION prod.governance.filter_by_site(p_site STRING) RETURNS BOOLEAN
RETURN is_account_group_member('operations-managers')
    OR is_account_group_member('operations-maintenance')
    OR (p_site = 'north' AND is_account_group_member('operations-supervisors-north'))
    OR (p_site = 'river' AND is_account_group_member('operations-supervisors-river'))
    OR (p_site = 'ridge' AND is_account_group_member('operations-supervisors-ridge'));

ALTER TABLE prod.operations.machine_hour SET ROW FILTER prod.governance.filter_by_site ON (site);

-- The production day runs 06:00 to 06:00, and a night shift belongs to the day it started.
-- The rule lives here. No dashboard and no agent applies its own calendar.
CREATE OR REPLACE VIEW prod.operations.production AS
SELECT
  site,
  machine_id,
  CAST(ts - INTERVAL 6 HOURS AS DATE)                                            AS production_day,
  CASE WHEN hour(ts) >= 6 AND hour(ts) < 18 THEN 'day' ELSE 'night' END          AS shift,
  tons_wet * (1 - moisture_pct / 100.0)                                          AS dry_tons,
  (60 - downtime_min) / 60.0                                                     AS running_hours
FROM prod.operations.machine_hour;

-- Supervisors read the view, not the base table. The site filter on the base table still applies to them.
GRANT USE CATALOG ON CATALOG prod TO `operations-supervisors-north`;
GRANT USE SCHEMA ON SCHEMA prod.operations TO `operations-supervisors-north`;
GRANT SELECT ON TABLE prod.operations.production TO `operations-supervisors-north`;
-- Repeat the three grants for the river and ridge supervisor groups.
