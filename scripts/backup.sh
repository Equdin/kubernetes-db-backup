#!/bin/bash

set -euo pipefail

echo "======================================"
echo " DATABASE BACKUP EXECUTION"
echo "======================================"

if [[ "$(kubectl config current-context)" != "minikube" ]]; then
    echo "ERROR: Kubernetes context must be minikube."
    exit 1
fi

echo "[1/4] Creating a fresh backup Job..."

JOB_NAME="demo-backup-$(date +%s)"

kubectl create job "$JOB_NAME" \
    --from=cronjob/postgres-backup-cronjob \
    -n db-backup

echo "[2/4] Waiting for backup completion..."

kubectl wait --for=condition=complete \
    job/"$JOB_NAME" \
    -n db-backup --timeout=180s

echo "[3/4] Displaying backup logs..."

kubectl logs job/"$JOB_NAME" -n db-backup

echo "[4/4] Enabling automatic backups..."

kubectl patch cronjob postgres-backup-cronjob \
    -n db-backup -p '{"spec":{"suspend":false}}'

kubectl get cronjobs -n db-backup

echo "======================================"
echo " BACKUP COMPLETED SUCCESSFULLY"
echo " Automatic backup: Every 2 minutes"
echo "======================================"
