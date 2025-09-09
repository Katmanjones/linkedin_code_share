WITH all_tables AS 
(
  SELECT
    table_catalog,
    table_schema,
    table_name,
    CONCAT(table_catalog, '.', table_schema, '.', table_name) AS table_id
  FROM
    `region-europe`.INFORMATION_SCHEMA.TABLES
),
used_tables AS 
(
SELECT 
  DISTINCT
  CONCAT(rt.project_id, '.', rt.dataset_id, '.', rt.table_id) AS table_id,  
  CASE WHEN CONCAT(destination_table.project_id, '.', destination_table.dataset_id, '.', destination_table. table_id) NOT LIKE '%anon%'
        THEN CONCAT(destination_table.project_id, '.', destination_table.dataset_id, '.', destination_table. table_id)
        ELSE NULL
        END AS destination_table_id,
  (SELECT value FROM UNNEST(labels) WHERE key = 'looker_studio_report_id') AS looker_studio_report_id,
  COUNT(isp.job_id) AS no_of_jobs,  
  MAX(creation_time) as latest_date

FROM `region-europe`.INFORMATION_SCHEMA.JOBS_BY_PROJECT isp,
  UNNEST(referenced_tables) rt

WHERE state = "DONE"
  AND creation_time >= TIMESTAMP_SUB(CURRENT_TIMESTAMP(), INTERVAL 30 DAY)
GROUP BY ALL
)
SELECT
  a.table_id,
  SUM(u.no_of_jobs) AS no_of_jobs,
  MAX(u.latest_date) AS latest_date,
  ARRAY_AGG(DISTINCT destination_table_id IGNORE NULLS ORDER BY destination_table_id) AS used_to_create_tables,
  ARRAY_AGG(DISTINCT looker_studio_report_id IGNORE NULLS ORDER BY looker_studio_report_id) AS called_by_looker_studio
FROM
  all_tables a
LEFT JOIN used_tables u ON a.table_id = u.table_id
WHERE u.table_id IS NOT NULL
GROUP BY 1
ORDER BY 1;
