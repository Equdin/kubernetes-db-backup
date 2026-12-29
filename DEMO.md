# Demo guide

Run everything from the project folder. For a quick demo without
resetting, skip step 2.

## 1. One-time setup

Check that the Secret file exists. It is not in Git, so create it after
a fresh clone and replace `CHANGE_ME` with a password:

``` bash
ls kubernetes/postgres-secret.yaml ||
  cp kubernetes/postgres-secret.example.yaml kubernetes/postgres-secret.yaml
nano kubernetes/postgres-secret.yaml
```

## 2. Reset all data

**This permanently deletes the database and every backup in the
cluster.** To keep a copy of the backups, run this first:

``` bash
mkdir -p ~/db-backup-copies
kubectl cp db-backup/backup-reader:/backups ~/db-backup-copies
```

Then delete the project's namespace. The second command must print
`minikube`:

``` bash
minikube start
kubectl config current-context
kubectl delete namespace db-backup
```

To rebuild the whole cluster as well (slower, rarely needed), use
`minikube delete` instead. This also removes anything else in that
cluster, such as other exercises.

## 3. Start a new one

``` bash
scripts/start.sh
```

This starts Minikube and runs Ansible, which creates the database with
five sample students, takes a first backup and schedules one every two
minutes. It ends with `PROJECT STARTED SUCCESSFULLY`.

To show idempotency, run Ansible again and point out `changed=0`:

``` bash
ansible-playbook -i ansible/inventory.ini ansible/playbook.yml
```

## 4. Data loss and recovery

``` bash
scripts/demo.sh
```

Press ENTER to move through the stages: show the data, insert two
students, back up, delete them, then recover them into a separate
database. It ends with `DATA RECOVERY TEST PASSED`.

## 5. Backup, restore and compare

``` bash
scripts/backup.sh       # fresh backup now
scripts/restore.sh      # load the newest backup into restoredb
scripts/display.sh      # show everything and compare both databases
```

`display.sh` prints `DATABASE RESTORATION VERIFICATION PASSED` when the
two databases match. If you change `projectdb` afterwards, it lists the
differences instead.

## 6. GUI

``` bash
python3 gui/server.py
```

Open http://127.0.0.1:8080 and show, in this order:

1.  **Add a student**, for example `MCA-006`.
2.  **Duplicate rejected:** add `mca-006` again, with a different name.
3.  **Back up now**, then **Delete** that student.
4.  **Restore** the backup with `gui-backup` in its name. The student is
    back in `restoredb`, while the live database is untouched. Do not
    just pick the top file: a scheduled backup may have run after the
    delete, and it would not contain the student.
5.  **Run the demonstration** to show ROLLBACK before and after COMMIT.

Stop the GUI with Ctrl+C.

## 7. Teardown

``` bash
scripts/teardown.sh
```

This suspends the schedule, waits for running backups and stops
Minikube. The database and backups are kept. Run `scripts/start.sh` to
continue later with the same data; it also resumes the schedule.

## Likely questions

-   **What if a commit is rolled back?** ROLLBACK works only before
    COMMIT. After COMMIT, recover from a backup.
-   **How are duplicates prevented?** By a unique index on `roll_no` in
    PostgreSQL, so every client is covered, not only the GUI.
-   **How much data can be lost?** Changes made since the last backup, up
    to about two minutes here.
-   **Is this safe against disk failure?** No. The backups are on the
    same machine as the database. A real system would copy them
    elsewhere.
-   **Why restore into `restoredb`?** To check a backup without risking
    the live data.

## If something goes wrong

-   **`kubectl context is ... but the Minikube profile is ...`:** run the
    command that the message prints.
-   **`PostgreSQL Secret file is missing`:** see step 1.
-   **The GUI port is in use:** `python3 gui/server.py 8090`, then open
    that port.
-   **A Pod is not ready:** `kubectl get pods -n db-backup`, then
    `kubectl describe pod <pod-name> -n db-backup`.
