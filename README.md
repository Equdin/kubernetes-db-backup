# Project 22: Kubernetes Database Backup Automation

![Docker](https://img.shields.io/badge/Docker-Containerization-2496ED?logo=docker&logoColor=white)
![Kubernetes](https://img.shields.io/badge/Kubernetes-Orchestration-326CE5?logo=kubernetes&logoColor=white)
![PostgreSQL](https://img.shields.io/badge/PostgreSQL-16-4169E1?logo=postgresql&logoColor=white)
![Ansible](https://img.shields.io/badge/Ansible-Automation-EE0000?logo=ansible&logoColor=white)
![Ubuntu](https://img.shields.io/badge/Ubuntu-24.04-E95420?logo=ubuntu&logoColor=white)
![Status](https://img.shields.io/badge/Project-Completed-success)

## Project Overview

This project implements an automated PostgreSQL database backup
and restoration system using Docker, Kubernetes, and Ansible.

PostgreSQL runs inside a Kubernetes cluster managed by Minikube.
Database backups are generated using Kubernetes Jobs and scheduled
automatically using Kubernetes CronJobs.

A dedicated Persistent Volume Claim stores SQL backup files,
allowing backups to remain available after pod recreation.

Ansible automates the configuration, deployment, and verification
of the Kubernetes infrastructure.

## Project Objectives

- Deploy a containerized PostgreSQL database.
- Manage database infrastructure using Kubernetes.
- Perform on-demand database backups using Kubernetes Jobs.
- Schedule automatic backups using Kubernetes CronJobs.
- Store database backups using persistent storage.
- Automate infrastructure configuration using Ansible.
- Verify backup persistence and database restoration.
- Demonstrate Ansible idempotency.

## System Architecture

```mermaid
flowchart TD
    A[Ubuntu 24.04 Host]
    B[Ansible Playbook]
    C[kubectl]

    A --> B
    B --> C

    subgraph K8S["Minikube Kubernetes Cluster"]
        subgraph NS["Namespace: db-backup"]
            S[PostgreSQL Secret]
            D[PostgreSQL 16 Deployment]
            DB[(Database PVC - 2Gi)]
            SV[PostgreSQL Service - Port 5432]
            J[Manual Backup Job]
            CJ[CronJob - Every 2 Minutes]
            AJ[Scheduled Backup Jobs]
            P[pg_dump]
            BV[(Backup PVC - 5Gi)]
            R[Backup Reader Pod]

            S --> D
            S --> J
            S --> AJ
            D --> DB
            SV --> D
            J --> SV
            CJ --> AJ
            AJ --> SV
            J --> P
            AJ --> P
            P --> BV
            BV -->|Read-only| R
        end
    end

    C --> NS
    R --> F[Downloaded SQL Backup]
    F --> T[psql Restoration]
    T -->|Restore into restoredb| D
```

## Technology Stack

| Technology | Version | Purpose |
|---|---|---|
| Ubuntu | 24.04 | Host operating system |
| Docker | 29.8.2 | Container infrastructure |
| Minikube | 1.39.0 | Local Kubernetes cluster |
| Kubernetes | 1.37.0 | Container orchestration |
| kubectl | 1.37.2 | Kubernetes management |
| PostgreSQL | 16 | Relational database |
| Ansible Core | 2.16.3 | Infrastructure automation |
| Python | 3.12.3 | Ansible execution environment |
| Git | 2.43.0 | Version control |
| pg_dump | 16 | Logical database backup |
| psql | 16 | Database restoration |

## Project Directory Structure

```text
kubernetes-db-backup/
├── ansible/
│   ├── inventory.ini
│   └── playbook.yml
├── docs/
│   └── architecture.mmd
├── kubernetes/
│   ├── namespace.yaml
│   ├── postgres-secret.example.yaml
│   ├── postgres-pvc.yaml
│   ├── postgres-deployment.yaml
│   ├── postgres-service.yaml
│   ├── backup-pvc.yaml
│   ├── backup-job.yaml
│   ├── backup-cronjob.yaml
│   └── backup-reader.yaml
├── screenshots/
├── .gitignore
└── README.md
```

The actual PostgreSQL Secret and generated SQL backup files
are excluded from version control.

## Prerequisites

Install the following tools before running the project:

- Docker
- Minikube
- kubectl
- Ansible
- Python 3
- Git

Verify the installations:

```bash
docker --version
minikube version
kubectl version --client
ansible --version
python3 --version
git --version
```

## Start the Kubernetes Cluster

```bash
minikube start --driver=docker
minikube status
kubectl get nodes
kubectl get storageclass
```

Ensure the Kubernetes node is Ready and a default
StorageClass is available.

## Configure Database Credentials

For a new installation, create the local Secret file:

```bash
cp kubernetes/postgres-secret.example.yaml \
   kubernetes/postgres-secret.yaml

chmod 600 kubernetes/postgres-secret.yaml

nano kubernetes/postgres-secret.yaml
```

Replace CHANGE_ME with a strong database password.

Do not overwrite an existing Secret file or change the
password of an initialized database without coordinating
the corresponding PostgreSQL password change.

## Automated Deployment Using Ansible

Test Ansible connectivity:

```bash
ansible -i ansible/inventory.ini local -m ping
```

Validate the playbook:

```bash
ansible-playbook -i ansible/inventory.ini \
ansible/playbook.yml --syntax-check
```

Deploy the infrastructure:

```bash
ansible-playbook -i ansible/inventory.ini \
ansible/playbook.yml
```

The playbook performs the following operations:

1. Verifies Kubernetes connectivity.
2. Configures the database namespace.
3. Configures the PostgreSQL Secret.
4. Creates database persistent storage.
5. Deploys PostgreSQL.
6. Configures the PostgreSQL Service.
7. Creates backup persistent storage.
8. Configures the manual backup Job.
9. Configures and enables the backup CronJob.
10. Configures the backup reader pod.
11. Verifies Kubernetes resources and backup files.

## Kubernetes Resources

| Resource | Name | Configuration |
|---|---|---|
| Namespace | db-backup | Isolated environment |
| Secret | postgres-secret | Database credentials |
| Deployment | postgres | PostgreSQL 16, 1 replica |
| Service | postgres-service | ClusterIP, port 5432 |
| PVC | postgres-pvc | 2Gi database storage |
| PVC | backup-pvc | 5Gi backup storage |
| Job | postgres-backup-job | Manual backup |
| CronJob | postgres-backup-cronjob | Every 2 minutes |
| Pod | backup-reader | Read-only backup access |

Verify the infrastructure:

```bash
kubectl get all,pvc -n db-backup
```

## Sample Database

The project uses a PostgreSQL database named projectdb
with a sample students table.

Connect to PostgreSQL:

```bash
kubectl exec -it -n db-backup deployment/postgres \
-- psql -U admin -d projectdb
```

For a new database, create sample records:

```sql
CREATE TABLE students (
    id SERIAL PRIMARY KEY,
    name VARCHAR(100),
    course VARCHAR(100)
);

INSERT INTO students (name, course) VALUES
('Student 1', 'DevOps'),
('Student 2', 'Kubernetes'),
('Student 3', 'Cloud Computing'),
('Student 4', 'Docker'),
('Student 5', 'Ansible');

SELECT * FROM students ORDER BY id;
```

Exit PostgreSQL using:

```text
\q
```

The sample names above are generic examples. The original
implementation was tested with five student records.

## Manual Database Backup

The manual backup Job uses pg_dump to generate
a logical SQL backup of projectdb.

Verify the original backup Job:

```bash
kubectl get jobs -n db-backup
kubectl logs job/postgres-backup-job -n db-backup
```

To generate a fresh backup using the CronJob template:

```bash
TEST_JOB=manual-backup-$(date +%s)

kubectl create job "$TEST_JOB" \
--from=cronjob/postgres-backup-cronjob \
-n db-backup

kubectl wait --for=condition=complete \
job/"$TEST_JOB" -n db-backup --timeout=120s

kubectl logs job/"$TEST_JOB" -n db-backup
```

## Automatic Database Backup

The Kubernetes CronJob is configured with:

| Parameter | Value |
|---|---|
| Schedule | */2 * * * * |
| Time zone | Asia/Kolkata |
| Frequency | Every 2 minutes |
| Concurrency policy | Forbid |
| Successful Job history | 3 |
| Failed Job history | 2 |
| Backup format | SQL |
| Backup location | /backups |

The two-minute interval is intended for demonstration.

Verify scheduled backups:

```bash
kubectl get cronjobs -n db-backup
kubectl get jobs -n db-backup
```

Automatic backup files are generated using unique
timestamps and pod names.

The backup process writes to a temporary file before
renaming it to the final SQL filename after pg_dump succeeds.

Automatic backup files older than the configured
retention threshold are removed using the find command.

## Persistent Backup Storage

The project uses two separate Persistent Volume Claims.

| PVC | Capacity | Purpose |
|---|---|---|
| postgres-pvc | 2Gi | PostgreSQL database files |
| backup-pvc | 5Gi | SQL backup files |

Verify persistent storage:

```bash
kubectl get pvc -n db-backup
kubectl get pv
```

List available backup files:

```bash
kubectl exec -n db-backup backup-reader \
-- ls -lh /backups
```

The backup reader pod mounts the backup volume
with read-only access.

## Backup Persistence Testing

Backup persistence was verified by:

1. Temporarily suspending automatic backups.
2. Generating SHA-256 checksums of stored backup files.
3. Deleting only the backup reader pod.
4. Recreating the backup reader pod.
5. Generating new checksums.
6. Comparing the before and after checksums.

Test result:

```text
Backup persistence test PASSED
```

The backup files remained unchanged after pod recreation.

## Database Restoration

Select the latest automatic backup:

```bash
BACKUP_FILE=$(kubectl exec -n db-backup backup-reader \
-- sh -c 'ls -1t /backups/auto-*.sql | head -n 1')

echo "$BACKUP_FILE"
```

Download the backup:

```bash
kubectl cp "db-backup/backup-reader:$BACKUP_FILE" \
./database-backup.sql

chmod 600 database-backup.sql
```

Create a separate restoration database if it does not
already exist:

```bash
kubectl exec -n db-backup deployment/postgres \
-- psql -U admin -d postgres \
-c "CREATE DATABASE restoredb;"
```

Restore into the empty restoration database:

```bash
kubectl exec -i -n db-backup deployment/postgres \
-- psql -v ON_ERROR_STOP=1 --single-transaction \
-U admin -d restoredb -f - < database-backup.sql
```

Verify restored records:

```bash
kubectl exec -n db-backup deployment/postgres \
-- psql -U admin -d restoredb \
-c "SELECT * FROM students ORDER BY id;"
```

The original database remains unaffected by restoration
into the separate restoredb database.

Do not repeat the restore into an already populated
restoredb without preparing a separate empty target.

## Database Restoration Verification

Compare the original and restored records:

```bash
kubectl exec -n db-backup deployment/postgres \
-- psql -v ON_ERROR_STOP=1 -U admin -d projectdb \
-At -c "SELECT * FROM students ORDER BY id;" \
> /tmp/original-data.txt

kubectl exec -n db-backup deployment/postgres \
-- psql -v ON_ERROR_STOP=1 -U admin -d restoredb \
-At -c "SELECT * FROM students ORDER BY id;" \
> /tmp/restored-data.txt

test -s /tmp/original-data.txt && \
test -s /tmp/restored-data.txt && \
diff /tmp/original-data.txt /tmp/restored-data.txt && \
echo "Database restoration test PASSED"
```

Actual test result:

```text
Database restoration test PASSED
```

## Ansible Idempotency

The Ansible playbook uses configuration difference checks
for the PostgreSQL Secret and backup reader pod to avoid
unnecessary resource updates.

Execute the playbook repeatedly:

```bash
ansible-playbook -i ansible/inventory.ini \
ansible/playbook.yml
```

Verified play recap:

```text
localhost : ok=19 changed=0 unreachable=0 failed=0
            skipped=2 rescued=0 ignored=0
```

The two skipped tasks indicate that the corresponding
resources do not require configuration changes.

The idempotency test was successful.

## Testing and Validation Results

| Test | Result |
|---|---|
| Docker installation and verification | PASSED |
| Kubernetes cluster verification | PASSED |
| PostgreSQL deployment | PASSED |
| Manual backup execution | PASSED |
| Automatic backup execution | PASSED |
| Persistent volume configuration | PASSED |
| Backup persistence checksum comparison | PASSED |
| Database restoration | PASSED |
| Original vs restored records comparison | PASSED |
| Ansible connectivity | PASSED |
| Ansible infrastructure automation | PASSED |
| Ansible idempotency | PASSED |
| Fresh backup Job execution | PASSED |
| Final integration test | PASSED |

Final integration result:

```text
FINAL INTEGRATION TEST PASSED
```

## Implementation Screenshots

### Environment Setup

- [Software versions](screenshots/01-software-versions.png)
- [Docker verification](screenshots/02-docker-verification.png)
- [Kubernetes cluster](screenshots/03-kubernetes-cluster.png)
- [Project directory structure](screenshots/04-project-directory-structure.png)

### Kubernetes and Database Deployment

- [PostgreSQL infrastructure](screenshots/05-08-postgresql-infrastructure.png)
- [Manual backup and CronJob](screenshots/09-13-manual-backup-and-cronjob.png)
- [Automatic backup verification](screenshots/14-17-automatic-backup-verification.png)
- [Complete Kubernetes infrastructure](screenshots/18-complete-kubernetes-infrastructure.png)

### Backup Persistence

- [Backup before pod deletion](screenshots/19-backup-before-pod-deletion.png)
- [Backup reader pod recreation](screenshots/20-backup-reader-pod-recreation.png)
- [Backup persistence checksum test](screenshots/21-backup-persistence-checksum-test.png)

### Database Restoration

- [Backup file download](screenshots/22-backup-file-download.png)
- [Database restoration execution](screenshots/23-database-restoration-execution.png)
- [Restored database records](screenshots/24-restored-database-records.png)
- [Original vs restored data comparison](screenshots/25-original-vs-restored-data-comparison.png)

### Ansible Automation

- [Ansible inventory connectivity](screenshots/26-ansible-inventory-connectivity.png)
- [Ansible playbook execution](screenshots/27-ansible-playbook-execution.png)
- [Ansible play recap](screenshots/28-ansible-play-recap.png)
- [Ansible idempotency test](screenshots/29-ansible-idempotency-test.png)

### Final Integration

- [Final Kubernetes infrastructure](screenshots/30-final-kubernetes-infrastructure.png)
- [Final backup Job test](screenshots/32-final-backup-job-test.png)
- [Final integration test](screenshots/33-final-integration-test.png)

## Key Results

### Ansible Idempotency

![Ansible Idempotency](screenshots/29-ansible-idempotency-test.png)

### Backup Persistence

![Backup Persistence](screenshots/21-backup-persistence-checksum-test.png)

### Final Integration Test

![Final Integration](screenshots/33-final-integration-test.png)

## Security Considerations

- Database credentials are managed using Kubernetes Secrets.
- Actual Secret files are excluded from version control.
- Generated database backup files are excluded from Git.
- Ansible uses no_log for sensitive Secret operations.
- The PostgreSQL Service uses internal ClusterIP networking.
- The backup reader pod uses read-only volume access.
- Docker's unauthenticated TCP endpoint was disabled.
- A placeholder Secret template is provided for reproducibility.

Kubernetes Secrets are not encrypted merely because
their values are Base64 encoded.

Production deployments should implement stronger
access controls, encryption and external secret management.

## Project Limitations

- The implementation uses a local single-node Minikube cluster.
- The two-minute backup schedule is intended for demonstration.
- Local persistent volumes are not off-site disaster recovery.
- Backup persistence was tested against pod recreation,
  not complete cluster deletion.
- Database restoration was tested within the same
  PostgreSQL instance.
- Ansible idempotency was verified against existing infrastructure.
- Deployment on a completely fresh cluster was not independently tested.
- Production monitoring and alerting are not implemented.

## Future Enhancements

- Store backups in Amazon S3 or compatible object storage.
- Implement encrypted database backups.
- Configure production backup schedules.
- Implement Prometheus and Grafana monitoring.
- Add backup failure notifications.
- Implement cross-cluster disaster recovery.
- Integrate automated backup verification.
- Implement CI/CD pipelines.
- Integrate external secret management.
- Implement PostgreSQL point-in-time recovery.

## Conclusion

The Kubernetes Database Backup Automation project
successfully demonstrates containerized database deployment,
automated backup scheduling, persistent storage, database
restoration, and infrastructure automation.

All original technical project requirements were implemented.

Backup persistence, database restoration, Ansible idempotency,
and final integration tests were completed successfully.

The project provides a practical demonstration of DevOps,
Kubernetes, database management, and infrastructure automation.

---

**Project Status:** Technical Implementation Completed
