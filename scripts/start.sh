#!/bin/bash

set -euo pipefail

cd "$(dirname "$0")/.."

echo "======================================"
echo " STARTING DATABASE BACKUP PROJECT"
echo "======================================"

echo "[1/5] Starting Docker..."
sudo systemctl start docker

echo "[2/5] Starting Minikube..."
minikube start --driver=docker

echo "[3/5] Checking Kubernetes cluster..."
kubectl config use-context minikube
kubectl get nodes

echo "[4/5] Running Ansible automation..."

if [[ ! -f kubernetes/postgres-secret.yaml ]]; then
    echo "ERROR: PostgreSQL Secret file is missing."
    exit 1
fi

ansible-playbook -i ansible/inventory.ini ansible/playbook.yml

echo "[5/5] Verifying infrastructure..."
kubectl get all,pvc -n db-backup

echo "======================================"
echo " PROJECT STARTED SUCCESSFULLY"
echo "======================================"
