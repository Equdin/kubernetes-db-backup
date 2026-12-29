# Project 22: Kubernetes Database Backup Automation

## Overview

This project deploys PostgreSQL 16 in a local Minikube Kubernetes
cluster, creates manual and scheduled SQL backups, stores dumps on
persistent storage, and verifies recovery by restoring a dump into a
separate database. Ansible applies and verifies the Kubernetes
configuration.

## Recorded environment

-   Ubuntu 24.04
-   Docker 29.8.2
-   Minikube 1.39.0 using the Docker driver
-   Kubernetes node v1.37.0; kubectl client v1.37.2
-   PostgreSQL image `postgres:16`
-   Ansible Core 2.16.3
-   Git/GitHub

These are versions recorded during implementation; check them again
before a new demo.

## Architecture and resources

-   Namespace: `db-backup`
-   PostgreSQL Deployment: `postgres` (one replica)
-   Service: `postgres-service`, port 5432
-   Main database: `projectdb`; table: `students`
-   Credentials: Kubernetes Secret `postgres-secret`
-   Database PVC: `postgres-pvc`, 2 Gi
-   Backup PVC: `backup-pvc`, 5 Gi, mounted at `/backups`
-   Manual backup: Kubernetes Job using `pg_dump`
-   Scheduled backup: CronJob `postgres-backup-cronjob`
-   Reader: Pod `backup-reader`, mounts backup PVC read-only
-   Recovery database used in tests: `restoredb`
-   Demonstration schedule: `*/2 * * * *` (every two minutes), timezone
    `Asia/Kolkata`

A PVC protects data from Pod recreation, not from loss of the host or
its disk. Local Minikube storage is not an off-site backup.

## How the workflow operates

1.  Docker runs Minikube's local node.
2.  Kubernetes runs PostgreSQL and its Service in `db-backup`.
3.  A Job runs `pg_dump` for a one-time backup.
4.  A CronJob creates backup Jobs on its schedule.
5.  SQL files are written to `backup-pvc`.
6.  `backup-reader` provides read-only access to the backup files.
7.  A selected dump is restored with `psql` into a separate database.
8.  Original and restored rows are compared.
9.  Ansible configures and verifies the resources.

## Repository layout

``` text
kubernetes-db-backup/
├── ansible/       # inventory.ini and playbook.yml
├── docs/          # architecture diagram
├── kubernetes/    # namespace, Secret template, PVCs, Deployment,
│                  # Service, Job, CronJob and reader manifests
├── screenshots/  # implementation and test evidence
├── scripts/       # helper scripts, if present and tested
├── .gitignore
└── README.md
```

## Resume the project after a break

Do not delete or recreate anything before checking the current state.

``` bash
cd ~/kubernetes-db-backup
sudo systemctl start docker
minikube status
```

If the existing Minikube profile is stopped:

``` bash
minikube start --driver=docker
kubectl config use-context minikube
kubectl get nodes
```

Check resources:

``` bash
kubectl get namespace db-backup
kubectl get all,pvc -n db-backup
kubectl get cronjobs,jobs -n db-backup
```

If the node is `Ready` and resources exist, continue with the existing
cluster.

## Re-apply infrastructure with Ansible

``` bash
ansible-playbook -i ansible/inventory.ini ansible/playbook.yml
```

A successful implementation run had no failures. A later idempotency run
reported `changed=0` and `failed=0`. Results can differ if configuration
or cluster state has changed.

## Common inspection commands

``` bash
kubectl get nodes
kubectl get all,pvc -n db-backup
kubectl get pods -n db-backup
kubectl get cronjobs -n db-backup
kubectl get jobs -n db-backup
kubectl get pvc -n db-backup
```

Show original records:

``` bash
kubectl exec -n db-backup deployment/postgres -- psql -U admin -d projectdb -c "SELECT * FROM students ORDER BY id;"
```

Show backup files:

``` bash
kubectl exec -n db-backup backup-reader -- ls -lh /backups
```

Show a manual Job's logs:

``` bash
kubectl logs job/postgres-backup-job -n db-backup
```

The original Job may no longer exist if resources were cleaned up.
Create a fresh Job if needed.

## Create a fresh backup immediately

This uses the existing CronJob template but runs it now:

``` bash
JOB="demo-backup-$(date +%s)"
kubectl create job "$JOB" --from=cronjob/postgres-backup-cronjob -n db-backup
kubectl wait --for=condition=complete "job/$JOB" -n db-backup --timeout=180s
kubectl logs "job/$JOB" -n db-backup
kubectl exec -n db-backup backup-reader -- ls -lht /backups | head
```

## Change the schedule

Live change (example: every five minutes):

``` bash
kubectl patch cronjob postgres-backup-cronjob -n db-backup -p '{"spec":{"schedule":"*/5 * * * *"}}'
```

Suspend/resume:

``` bash
kubectl patch cronjob postgres-backup-cronjob -n db-backup -p '{"spec":{"suspend":true}}'
kubectl patch cronjob postgres-backup-cronjob -n db-backup -p '{"spec":{"suspend":false}}'
```

For a lasting change, also edit `kubernetes/backup-cronjob.yaml`.
Ansible may reapply the YAML schedule.

## Restore and verify

A previous test restored a SQL dump into `restoredb` and confirmed that
ordered student records matched `projectdb`. To repeat safely: 1. Select
a known-good dump. 2. Copy it from `/backups` to the host with
`kubectl cp`. 3. Restore into a separate, empty recovery database. 4.
Compare ordered rows with the original. 5. Do not overwrite `projectdb`
during a demo unless that is intentional.

Plain SQL restore pattern (target database must already exist):

``` bash
psql -U admin -d restoredb -f /path/to/backup.sql
```

Or stream a local dump into the Pod:

``` bash
kubectl exec -i -n db-backup deployment/postgres -- psql -v ON_ERROR_STOP=1 -U admin -d restoredb < /path/to/backup.sql
```

## Recorded validation results

During implementation: - PostgreSQL Deployment reached 1/1 Ready. -
Manual backup Job completed and produced a `manual-*.sql` file. -
CronJob repeatedly completed and produced `auto-*.sql` files. - Backup
files remained available after deleting/recreating `backup-reader`;
checksum comparison passed. - A dump was restored into `restoredb`;
original and restored rows matched. - Final integration test printed
`FINAL INTEGRATION TEST PASSED`. - Ansible completed without failures; a
later run reported `changed=0`.

These are historical results. Re-run checks before claiming the current
machine is healthy.

## Security and Git

Never commit the real `kubernetes/postgres-secret.yaml`, SQL dumps,
passwords, tokens or `.env` files. The repository uses `.gitignore` for
the real Secret and SQL files. `postgres-secret.example.yaml` is only a
template; replace its placeholder locally.

``` bash
git status
git check-ignore -v kubernetes/postgres-secret.yaml database-backup.sql
git ls-files -- kubernetes/postgres-secret.yaml
```

The final command should print nothing.

GitHub repository: https://github.com/habeeb18y/kubernetes-db-backup

## Screenshots

The implementation session recorded 22 PNG screenshots in
`screenshots/`. Confirm filenames and README references against the
actual folder before presentation.

## Troubleshooting

Minikube stopped:

``` bash
minikube start --driver=docker
```

kubectl cannot connect:

``` bash
minikube status
kubectl config current-context
kubectl get nodes
```

Pod issue:

``` bash
kubectl get pods -n db-backup
kubectl describe pod <pod-name> -n db-backup
kubectl logs <pod-name> -n db-backup
```

Backup file missing:

``` bash
kubectl get pvc -n db-backup
kubectl get pods -n db-backup
kubectl exec -n db-backup backup-reader -- ls -lah /backups
```

## Safe shutdown

Suspend scheduled backups, then stop Minikube:

``` bash
kubectl patch cronjob postgres-backup-cronjob -n db-backup -p '{"spec":{"suspend":true}}'
minikube stop
```

Do not use `minikube delete`, delete the namespace, or delete PVCs if
you need to preserve the database and backups.
