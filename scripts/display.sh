#!/bin/bash

set -euo pipefail

if [[ "$(kubectl config current-context)" != "minikube" ]]; then
    echo "ERROR: Kubernetes context must be minikube."
    exit 1
fi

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
kubectl exec -n db-backup deployment/postgres -- \
    psql -v ON_ERROR_STOP=1 -U admin -d restoredb \
    -c "SELECT * FROM students ORDER BY id;"

echo
echo "========== DATA VERIFICATION ========"

TEMP_DIR=$(mktemp -d)
trap 'rm -rf "$TEMP_DIR"' EXIT

kubectl exec -n db-backup deployment/postgres -- \
    psql -v ON_ERROR_STOP=1 -U admin -d projectdb \
    -At -c "SELECT * FROM students ORDER BY id;" \
    > "$TEMP_DIR/original.txt"

kubectl exec -n db-backup deployment/postgres -- \
    psql -v ON_ERROR_STOP=1 -U admin -d restoredb \
    -At -c "SELECT * FROM students ORDER BY id;" \
    > "$TEMP_DIR/restored.txt"

if [[ -s "$TEMP_DIR/original.txt" ]] && \
   [[ -s "$TEMP_DIR/restored.txt" ]] && \
   diff "$TEMP_DIR/original.txt" "$TEMP_DIR/restored.txt"; then

    echo "DATABASE RESTORATION VERIFICATION PASSED"

else
    echo "DATABASE RESTORATION VERIFICATION FAILED"
    exit 1
fi

echo "======================================"
echo " ALL PROJECT CHECKS COMPLETED"
echo "======================================"
