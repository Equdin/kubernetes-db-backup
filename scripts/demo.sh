#!/bin/bash

set -euo pipefail

source "$(dirname "$0")/common.sh"
require_context

NS="db-backup"
RUN_ID=$(date +%s)
JOB="recovery-demo-$RUN_ID"
RESTORE_DB="recovery_demo_$RUN_ID"
STUDENT1="Demo-A-$RUN_ID"
STUDENT2="Demo-B-$RUN_ID"
ROLL1="DEMO-A-$RUN_ID"
ROLL2="DEMO-B-$RUN_ID"

sql() {
    kubectl -n "$NS" exec deployment/postgres -- \
        psql -v ON_ERROR_STOP=1 -U admin -d "$1" -c "$2"
}

pause() {
    echo
    read -r -p "Press ENTER to continue..."
}

TEMP_DIR=$(mktemp -d)

cleanup() {
    rm -rf "$TEMP_DIR"
    # Only the recovery database created by this run.
    sql postgres "DROP DATABASE IF EXISTS $RESTORE_DB;" > /dev/null 2>&1 || \
        echo "WARNING: could not remove $RESTORE_DB"
}
trap cleanup EXIT

echo "========== ORIGINAL DATABASE =========="

sql projectdb "SELECT * FROM students ORDER BY id;"

pause

echo "========== INSERTING NEW RECORDS ======"

sql projectdb "INSERT INTO students (roll_no, name, course)
VALUES ('$ROLL1', '$STUDENT1', 'Cyber Security'),
       ('$ROLL2', '$STUDENT2', 'Artificial Intelligence');"

sql projectdb "SELECT * FROM students ORDER BY id;"

pause

echo "========== CREATING FRESH BACKUP ======"

kubectl create job "$JOB" \
    --from=cronjob/postgres-backup-cronjob \
    -n "$NS"

kubectl wait --for=condition=complete \
    job/"$JOB" -n "$NS" --timeout=180s

kubectl logs job/"$JOB" -n "$NS"

BACKUP_FILE=$(kubectl exec -n "$NS" backup-reader -- \
    find /backups -name "auto-*-${JOB}-*.sql" -type f)

if [[ -z "$BACKUP_FILE" ]]; then
    echo "ERROR: Backup file not found."
    exit 1
fi

kubectl cp "$NS/backup-reader:$BACKUP_FILE" \
    "$TEMP_DIR/backup.sql"

test -s "$TEMP_DIR/backup.sql"

echo "Backup secured: $BACKUP_FILE"

pause

echo "========== SIMULATING DATA LOSS ======="

sql projectdb "DELETE FROM students
WHERE name IN ('$STUDENT1', '$STUDENT2');"

sql projectdb "SELECT * FROM students ORDER BY id;"

pause

echo "========== RESTORING DATABASE ========="

sql postgres "CREATE DATABASE $RESTORE_DB;"

kubectl exec -i -n "$NS" deployment/postgres -- \
    psql -v ON_ERROR_STOP=1 --single-transaction \
    -U admin -d "$RESTORE_DB" -f - \
    < "$TEMP_DIR/backup.sql"

echo "========== RECOVERED DATABASE ========="

sql "$RESTORE_DB" "SELECT * FROM students ORDER BY id;"

RECOVERED=$(kubectl exec -n "$NS" deployment/postgres -- \
    psql -v ON_ERROR_STOP=1 -U admin -d "$RESTORE_DB" \
    -At -c "SELECT COUNT(*) FROM students
    WHERE name IN ('$STUDENT1', '$STUDENT2');")

if [[ "$RECOVERED" == "2" ]]; then
    echo "======================================"
    echo " DATA RECOVERY TEST PASSED"
    echo " Both deleted records were recovered."
    echo " Recovery database (removed on exit): $RESTORE_DB"
    echo "======================================"
else
    echo "DATA RECOVERY TEST FAILED"
    exit 1
fi
