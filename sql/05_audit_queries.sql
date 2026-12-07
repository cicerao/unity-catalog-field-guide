-- The reviews from chapter 5, as queries over system tables.
-- Column names follow the documented schemas as of December 2026. Check them in your workspace before scheduling.
-- I ran this kind of access and cost review in production from system tables. The queries are a rewrite.

-- 1. Who changed access to the sensitive schemas in the last 30 days.
SELECT event_time, user_identity.email AS changed_by, action_name, request_params
FROM system.access.audit
WHERE service_name = 'unityCatalog'
  AND action_name = 'updatePermissions'
  AND event_date >= current_date() - INTERVAL 30 DAYS
ORDER BY event_time DESC;

-- 2. Who actually read people data in the last 90 days. Compare with who has access.
SELECT user_identity.email AS reader, count(*) AS reads, max(event_time) AS last_read
FROM system.access.audit
WHERE service_name = 'unityCatalog'
  AND action_name = 'getTable'
  AND request_params['full_name_arg'] LIKE 'prod.people.%'
  AND event_date >= current_date() - INTERVAL 90 DAYS
GROUP BY user_identity.email
ORDER BY reads DESC;

-- 3. What reads a table, before changing it.
SELECT DISTINCT target_table_full_name, entity_type, created_by
FROM system.access.table_lineage
WHERE source_table_full_name = 'prod.operations.machine_hour'
  AND event_date >= current_date() - INTERVAL 90 DAYS;

-- 4. Cost by tag for the last month, at list price. The untagged line should be close to zero.
SELECT coalesce(u.custom_tags['cost_center'], 'untagged') AS cost_center,
       round(sum(u.usage_quantity * p.pricing.default), 2) AS list_cost
FROM system.billing.usage u
JOIN system.billing.list_prices p
  ON u.sku_name = p.sku_name
 AND u.usage_start_time >= p.price_start_time
 AND (p.price_end_time IS NULL OR u.usage_start_time < p.price_end_time)
WHERE u.usage_date >= date_trunc('month', current_date() - INTERVAL 1 MONTH)
  AND u.usage_date <  date_trunc('month', current_date())
GROUP BY 1
ORDER BY list_cost DESC;

-- 5. Warehouses that spend hours running outside working hours.
SELECT warehouse_id, date(event_time) AS day, count(*) AS events_outside_hours
FROM system.compute.warehouse_events
WHERE event_type IN ('RUNNING', 'SCALED_UP')
  AND (hour(event_time) < 6 OR hour(event_time) >= 20)
  AND event_time >= current_date() - INTERVAL 30 DAYS
GROUP BY warehouse_id, date(event_time)
ORDER BY events_outside_hours DESC;

-- 6. Model usage through Unity Gateway is in system.ai_gateway.usage: requests, tokens, latency, and routing.
--    Check its columns in your workspace before writing the query. The table is in public preview.
