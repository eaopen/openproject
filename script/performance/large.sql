-- SPDX-License-Identifier: GPL-3.0-only
BEGIN;
DO $$
BEGIN
  IF current_database() <> 'bench' OR (SELECT count(*) FROM work_packages) > 500
    OR NOT EXISTS (SELECT FROM work_packages WHERE subject = 'Final item 69') THEN
    RAISE EXCEPTION 'Expected a disposable benchmark fixture';
  END IF;
END $$;
UPDATE projects SET public = false;
INSERT INTO work_packages (id, project_id, type_id, subject, status_id, priority_id, author_id, created_at, updated_at)
SELECT n, CASE WHEN n % 2 = 0 THEN 1 ELSE 2 END, type_id,
       CASE WHEN n % 2 = 0 THEN 'Visible ' ELSE 'Restricted ' END || n,
       status_id, priority_id, author_id, now() - interval '90 days', now()
FROM work_packages CROSS JOIN generate_series(10000,21999) n WHERE subject = 'Final item 69';
INSERT INTO work_package_journals (id, project_id, type_id, subject, status_id, priority_id, author_id, ignore_non_working_days, schedule_manually)
SELECT id*10+v, project_id, type_id, subject || ' rev ' || v, status_id, priority_id, author_id, false, true
FROM work_packages CROSS JOIN generate_series(1,5) v WHERE id >= 10000;
INSERT INTO journals (journable_type,journable_id,user_id,notes,created_at,updated_at,version,data_type,data_id,validity_period)
SELECT 'WorkPackage', id/10, author_id, '', t, t, id%10, 'Journal::WorkPackageJournal', id,
       tstzrange(t, CASE WHEN id%10 < 5 THEN t+interval '1 day' END)
FROM work_package_journals CROSS JOIN LATERAL
 (SELECT now()- CASE WHEN id/10 < 10100 THEN interval '0 days' ELSE interval '60 days' END
         -(5-id%10)*interval '1 day' - (id/10)*interval '1 second' AS t) dates
WHERE id >= 100000;
SELECT setval(pg_get_serial_sequence('work_packages','id'),max(id)) FROM work_packages;
SELECT setval(pg_get_serial_sequence('work_package_journals','id'),max(id)) FROM work_package_journals;
COMMIT;
ANALYZE work_packages, journals, work_package_journals;
