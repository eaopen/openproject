-- SPDX-License-Identifier: GPL-3.0-only
-- Disposable large fixture only. Make the default list span multiple pages.
BEGIN;
DO $$
BEGIN
  IF current_database() <> 'bench' OR
     (SELECT count(*) FROM work_packages WHERE id BETWEEN 10000 AND 21999
        AND subject = (CASE WHEN id % 2 = 0 THEN 'Visible ' ELSE 'Restricted ' END || id)
        AND status_id = 12) <> 12000 OR
     NOT EXISTS (SELECT FROM statuses WHERE id = 1 AND name = 'New') THEN
    RAISE EXCEPTION 'Expected fresh synthetic bench data';
  END IF;
END $$;
UPDATE work_packages SET status_id = 1, updated_at = now() WHERE id BETWEEN 10000 AND 21999;
UPDATE work_package_journals SET status_id = 1 WHERE id BETWEEN 100001 AND 219995 AND id % 10 = 5;
COMMIT;
ANALYZE work_packages, work_package_journals;
