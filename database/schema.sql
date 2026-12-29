-- Creates or upgrades the students table. Safe to run repeatedly.
-- Applied by ansible/playbook.yml with ON_ERROR_STOP and --single-transaction.
-- Prints SCHEMA_CHANGED only when something was actually changed.

SELECT to_regclass('public.students') IS NULL AS table_missing \gset

\if :table_missing
    CREATE TABLE students (
        id      SERIAL PRIMARY KEY,
        roll_no VARCHAR(20)  NOT NULL CHECK (btrim(roll_no) <> ''),
        name    VARCHAR(100) NOT NULL,
        course  VARCHAR(100) NOT NULL
    );
    INSERT INTO students (roll_no, name, course) VALUES
        ('MCA-001', 'Habeebulla', 'DevOps'),
        ('MCA-002', 'Rahul',      'Kubernetes'),
        ('MCA-003', 'Priya',      'Cloud Computing'),
        ('MCA-004', 'Kiran',      'Docker'),
        ('MCA-005', 'Anjali',     'Ansible');
    \echo SCHEMA_CHANGED: students table created with sample rows
\endif

-- Upgrade a table made before roll numbers existed. Existing rows get
-- placeholder numbers built from their id (MCA-001, MCA-002, ...).
SELECT NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema = 'public' AND table_name = 'students'
      AND column_name = 'roll_no'
) AS roll_no_missing \gset

\if :roll_no_missing
    ALTER TABLE students ADD COLUMN roll_no VARCHAR(20);
    UPDATE students
       SET roll_no = 'MCA-' || lpad(id::text, greatest(3, length(id::text)), '0');
    ALTER TABLE students
        ALTER COLUMN roll_no SET NOT NULL,
        ADD CONSTRAINT students_roll_no_check CHECK (btrim(roll_no) <> '');
    \echo SCHEMA_CHANGED: roll_no added to existing rows
\endif

-- The database itself rejects duplicates, ignoring case and outer spaces.
SELECT to_regclass('public.students_roll_no_unique') IS NULL AS index_missing \gset

\if :index_missing
    CREATE UNIQUE INDEX students_roll_no_unique
        ON students (upper(btrim(roll_no)));
    \echo SCHEMA_CHANGED: unique index created on roll_no
\endif
