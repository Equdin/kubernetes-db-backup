-- Usage: psql -v roll=SOME-UNIQUE-ROLL-NO -f rollback_demo.sql
-- Leaves the table's rows as they were (the id sequence still advances).

\echo === CASE 1: ROLLBACK before COMMIT ===
BEGIN;
INSERT INTO students (roll_no, name, course) VALUES (:'roll', 'Rollback Demo', 'Testing');
SELECT count(*) AS visible_inside_transaction FROM students WHERE roll_no = :'roll';
ROLLBACK;
SELECT count(*) AS rows_after_rollback FROM students WHERE roll_no = :'roll';

\echo === CASE 2: ROLLBACK after COMMIT ===
BEGIN;
INSERT INTO students (roll_no, name, course) VALUES (:'roll', 'Rollback Demo', 'Testing');
COMMIT;
ROLLBACK;
SELECT count(*) AS rows_after_late_rollback FROM students WHERE roll_no = :'roll';

\echo === CLEAN UP: a committed row needs a new DELETE (or a restore) ===
DELETE FROM students WHERE roll_no = :'roll';
