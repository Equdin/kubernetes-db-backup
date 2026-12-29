#!/bin/bash

set -euo pipefail

source "$(dirname "$0")/common.sh"
require_context

echo "======================================"
echo " DATABASE BACKUP PROJECT DASHBOARD"
echo "======================================"

echo
echo "========== KUBERNETES NODE =========="
kubectl get nodes

echo
echo "========== RUNNING PODS ============="
kubectl get pods -n db-backup

echo
echo "========== ORIGINAL DATABASE ========"
kubectl exec -n db-backup deployment/postgres -- \
    psql -v ON_ERROR_STOP=1 -U admin -d projectdb \
    -c "SELECT * FROM students ORDER BY id;"

echo
echo "========== BACKUP JOBS =============="
kubectl get jobs -n db-backup

echo
echo "========== AUTOMATIC BACKUP ========="
kubectl get cronjobs -n db-backup

echo
echo "========== PERSISTENT STORAGE ======="
kubectl get pvc -n db-backup

echo
echo "========== LATEST BACKUP FILES ======="
kubectl exec -n db-backup backup-reader -- \
    sh -c 'ls -lht /backups | head -n 16'

echo
echo "========== RESTORED DATABASE ========"

HAS_RESTORE=$(kubectl exec -n db-backup deployment/postgres -- \
    psql -v ON_ERROR_STOP=1 -U admin -d postgres \
    -At -c "SELECT count(*) FROM pg_database WHERE datname = 'restoredb';")

if [[ "$HAS_RESTORE" == "0" ]]; then
    echo "restoredb does not exist yet. Create it with: scripts/restore.sh"
else
    kubectl exec -n db-backup deployment/postgres -- \
        psql -v ON_ERROR_STOP=1 -U admin -d restoredb \
        -c "SELECT * FROM students ORDER BY id;"

    echo
    echo "========== DATA VERIFICATION ========"

    ORIGINAL=$(kubectl exec -n db-backup deployment/postgres -- \
        psql -v ON_ERROR_STOP=1 -U admin -d projectdb \
        -At -c "SELECT * FROM students ORDER BY id;")

    RESTORED=$(kubectl exec -n db-backup deployment/postgres -- \
        psql -v ON_ERROR_STOP=1 -U admin -d restoredb \
        -At -c "SELECT * FROM students ORDER BY id;")

    if [[ "$ORIGINAL" == "$RESTORED" ]]; then
        echo "DATABASE RESTORATION VERIFICATION PASSED"
    else
        echo "DATA DIFFERS (< projectdb, > restoredb):"
        diff <(echo "$ORIGINAL") <(echo "$RESTORED") || true
        echo "This is expected if projectdb changed after the restored backup was taken."
        echo "To compare again: scripts/backup.sh, then scripts/restore.sh"
    fi
fi

echo "======================================"
echo " ALL PROJECT CHECKS COMPLETED"
echo "======================================"
