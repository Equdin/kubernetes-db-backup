# Architecture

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
    G["Local GUI - 127.0.0.1:8080"] --> C
    R --> F[Downloaded SQL Backup]
    F --> T[psql Restoration]
    T -->|Restore into restoredb| D
```
