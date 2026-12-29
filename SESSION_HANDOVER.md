# Project 22 --- Session Handover

This is the quick restart guide for the team after exams or a long
break. Use `README.md` for the fuller explanation and `DEMO.md` to run
the demo step by step.

## Project summary

Kubernetes Database Backup Automation deploys PostgreSQL 16 in Minikube,
creates manual backups with a Kubernetes Job, schedules backups with a
CronJob, stores SQL dumps on a PersistentVolumeClaim, and tests
restoration into a separate database. Ansible applies and verifies the
Kubernetes configuration.

Repository: https://github.com/habeeb18y/kubernetes-db-backup Local
folder: `~/kubernetes-db-backup` Namespace: `db-backup`

## Recorded environment

-   Ubuntu 24.04
-   Docker 29.8.2
-   Minikube 1.39.0 (Docker driver)
-   Kubernetes node v1.37.0; kubectl v1.37.2
-   PostgreSQL image `postgres:16`
-   Ansible Core 2.16.3

Check versions again after the break; these are historical.

## Changes after the demo (29 December 2026)

The evaluators asked for a GUI, an answer on rolled-back commits, and
duplicate prevention. Done:

-   GUI in `gui/`, run locally with `python3 gui/server.py`.
-   Unique `roll_no` for students, enforced by PostgreSQL. `MCA-001` to
    `MCA-005` are sample values.
-   Rollback demonstration in the GUI and `database/rollback_demo.sql`.
-   Ansible now creates the `students` table, so a new cluster works
    without manual SQL. On an older database it adds `roll_no` to the
    existing rows; take a backup before that first run.
-   New `scripts/restore.sh`, and fixes to the other scripts.

Tested on a new cluster on a second laptop with Docker 29.10.2, kubectl
v1.37.4, Minikube 1.39.0 and Ansible Core 2.16.3. The scripts follow the
active Minikube profile, `minikube` by default.

## Important resource names

  Item                Name / value
  ------------------- -------------------------------------------
  Namespace           `db-backup`
  Deployment          `postgres`
  Service             `postgres-service`, port 5432
  Main database       `projectdb`
  Table               `students` (unique `roll_no`)
  Recovery database   `restoredb`
  Database PVC        `postgres-pvc`, 2 Gi
  Backup PVC          `backup-pvc`, 5 Gi
  Backup directory    `/backups`
  Manual backup       Job manifest `kubernetes/backup-job.yaml`
  Scheduled backup    `postgres-backup-cronjob`
  Reader Pod          `backup-reader`
  Schedule recorded   `*/2 * * * *`, Asia/Kolkata
  Ansible playbook    `ansible/playbook.yml`
  GUI                 `python3 gui/server.py`, port 8080
  Ansible inventory   `ansible/inventory.ini`

## First commands after returning

Start by inspecting, not deleting:

``` bash
cd ~/kubernetes-db-backup
sudo systemctl start docker
minikube status
```

If Minikube is stopped:

``` bash
minikube start --driver=docker
kubectl config use-context minikube
kubectl get nodes
```

Inspect existing resources:

``` bash
kubectl get namespace db-backup
kubectl get all,pvc -n db-backup
kubectl get cronjobs,jobs -n db-backup
```

If resources exist, preserve and reuse them.

## Check database and backups

``` bash
kubectl rollout status deployment/postgres -n db-backup --timeout=120s
kubectl exec -n db-backup deployment/postgres -- psql -U admin -d projectdb -c "SELECT * FROM students ORDER BY id;"
kubectl exec -n db-backup backup-reader -- ls -lh /backups
kubectl get pvc -n db-backup
```

## Re-run Ansible if required

The real Secret file is ignored by Git. Check it exists:

``` bash
test -f kubernetes/postgres-secret.yaml && echo "Secret exists"
```

If absent, copy the example and enter the correct local password:

``` bash
cp kubernetes/postgres-secret.example.yaml kubernetes/postgres-secret.yaml
nano kubernetes/postgres-secret.yaml
chmod 600 kubernetes/postgres-secret.yaml
```

Then:

``` bash
ansible-playbook -i ansible/inventory.ini ansible/playbook.yml
```

Never commit the real Secret.

## Create a fresh backup

``` bash
JOB="after-exam-backup-$(date +%s)"
kubectl create job "$JOB" --from=cronjob/postgres-backup-cronjob -n db-backup
kubectl wait --for=condition=complete "job/$JOB" -n db-backup --timeout=180s
kubectl logs "job/$JOB" -n db-backup
kubectl exec -n db-backup backup-reader -- ls -lht /backups | head
```

## Schedule controls

``` bash
# Check
kubectl get cronjobs -n db-backup

# Suspend
kubectl patch cronjob postgres-backup-cronjob -n db-backup -p '{"spec":{"suspend":true}}'

# Resume
kubectl patch cronjob postgres-backup-cronjob -n db-backup -p '{"spec":{"suspend":false}}'

# Example: every five minutes
kubectl patch cronjob postgres-backup-cronjob -n db-backup -p '{"spec":{"schedule":"*/5 * * * *"}}'
```

For a permanent schedule change, also edit
`kubernetes/backup-cronjob.yaml`; Ansible can reapply the manifest and
reset a live-only patch.

## Restore safety

A previous test restored a dump into `restoredb` and confirmed that
ordered rows matched `projectdb`. For another test, choose a known-good
dump and restore into a separate empty database. Do not overwrite
`projectdb` during a presentation. The target database must exist before
`psql -d <database> -f <dump>`.

## Completed work recorded

-   Docker and Minikube setup succeeded.
-   PostgreSQL deployed and sample student rows queried.
-   Manual Job completed and wrote a `manual-*.sql` dump.
-   CronJob generated repeated `auto-*.sql` dumps every two minutes.
-   Backup PVC retained files after reader Pod recreation; checksum test
    passed.
-   Restoration into `restoredb` succeeded; original and restored rows
    matched.
-   Final integration check printed `FINAL INTEGRATION TEST PASSED`.
-   Ansible ran without failures; a later run reported `changed=0`.
-   23 screenshots were saved in `screenshots/`; four of the GUI were
    added after the demo.
-   GitHub push of the original project succeeded. Use `git log` for the
    current state.

These are prior-session results, not a live status check.

## Helper scripts

-   `scripts/start.sh`: start Minikube and run Ansible.
-   `scripts/backup.sh`: take a fresh backup and enable the schedule.
-   `scripts/restore.sh [file]`: rebuild `restoredb` from a dump.
-   `scripts/display.sh`: show the state and compare the databases.
-   `scripts/demo.sh`: insert, back up, delete and recover demo rows. It
    removes its own recovery database at the end.
-   `scripts/teardown.sh`: suspend backups and stop Minikube.

`scripts/common.sh` is shared by the others and is not run directly.
Test the scripts against the current cluster before the viva.

## Team contribution split (suggested)

1.  Member 1: Docker, PostgreSQL, database setup and connectivity.
2.  Member 2: Minikube, Kubernetes Deployment/Service, Job, CronJob and
    PVCs.
3.  Member 3: Ansible, backup persistence test, restore verification,
    documentation and GitHub. All three should understand the complete
    flow. Adjust this split to match actual contributions.

## Common mistakes to avoid

-   `minikube stop` stops the cluster but preserves its configuration
    and local data.
-   `minikube delete` can remove the local cluster and its local
    persistent data.
-   Do not delete `postgres-pvc`, `backup-pvc` or namespace `db-backup`
    if data must be retained.
-   Suspending a CronJob stops future scheduled runs; it does not delete
    existing dumps.
-   A PVC protects against Pod recreation, not host/disk failure.
-   A backup is not proven until a restore test succeeds.

## Safe shutdown

``` bash
kubectl patch cronjob postgres-backup-cronjob -n db-backup -p '{"spec":{"suspend":true}}'
minikube stop
```

## One-minute concept refresher

-   Docker: container runtime.
-   Minikube: local Kubernetes cluster.
-   Deployment: keeps PostgreSQL Pod running.
-   Service: stable access to PostgreSQL.
-   Secret: stores database credentials.
-   Job: one-time backup task.
-   CronJob: scheduled backup task.
-   `pg_dump`: creates a PostgreSQL logical SQL dump.
-   PVC: persistent storage claim.
-   `backup-reader`: read-only access to dump files.
-   `psql`: SQL client used to restore a plain SQL dump.
-   Ansible: automates configuration and verification.
-   Idempotency: repeat runs do not make unnecessary changes.
