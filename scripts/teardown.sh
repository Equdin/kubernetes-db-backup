#!/bin/bash

set -euo pipefail

echo "======================================"
echo " STOPPING DATABASE BACKUP PROJECT"
echo "======================================"

if [[ "$(kubectl config current-context)" != "minikube" ]]; then
    echo "ERROR: Kubernetes context must be minikube."
    exit 1
fi

echo "[1/4] Suspending automatic backups..."

kubectl patch cronjob postgres-backup-cronjob \
    -n db-backup -p '{"spec":{"suspend":true}}'

echo "[2/4] Waiting for active backup Jobs..."

for ((i=0; i<60; i++)); do

    ACTIVE=$(kubectl get jobs -n db-backup \
        -o jsonpath='{range .items[*]}{.status.active}{"\n"}{end}')

    if ! grep -q '[1-9]' <<< "$ACTIVE"; then
        break
    fi

    sleep 3
done

if grep -q '[1-9]' <<< "$ACTIVE"; then
    echo "ERROR: Backup Jobs are still active."
    echo "Minikube has not been stopped."
    exit 1
fi

echo "[3/4] Verifying CronJob status..."

kubectl get cronjobs -n db-backup

echo "[4/4] Stopping Minikube..."

minikube stop

echo "======================================"
echo " PROJECT STOPPED SUCCESSFULLY"
echo " Database and backup files preserved"
echo "======================================"
