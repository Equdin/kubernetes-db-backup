#!/usr/bin/env python3
"""Local GUI for the backup project. Standard library only.

Run:  python3 gui/server.py [port]     then open http://127.0.0.1:8080

It listens on this computer only and talks to the cluster through kubectl.
"""
import json
import re
import subprocess
import sys
import threading
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from urllib.parse import parse_qs, urlparse

ROOT = Path(__file__).resolve().parent.parent
PORT = int(sys.argv[1]) if len(sys.argv) > 1 else 8080
NS = "db-backup"
CRONJOB = "postgres-backup-cronjob"
BACKUP_NAME = re.compile(r"[A-Za-z0-9][A-Za-z0-9._-]*\.sql")
FIELDS = {"roll_no": 20, "name": 100, "course": 100}  # column sizes
slow_task = threading.Lock()  # one backup or restore at a time


class AppError(Exception):
    def __init__(self, status, message):
        super().__init__(message)
        self.status = status


def run(args, stdin="", timeout=30):
    try:
        done = subprocess.run(args, input=stdin, capture_output=True,
                              text=True, timeout=timeout)
    except subprocess.TimeoutExpired:
        raise AppError(504, "The cluster took too long to answer.")
    if done.returncode:
        raise AppError(502, (done.stderr or done.stdout).strip())
    return done.stdout


def kubectl(*args, **kwargs):
    return run(["kubectl", "-n", NS, *args], **kwargs)


def psql(sql, db="projectdb", **values):
    """Run SQL. Use :'name' in the SQL for values, so psql quotes them."""
    variables = [part for key, value in values.items()
                 for part in ("-v", f"{key}={value}")]
    return kubectl("exec", "-i", "deployment/postgres", "--",
                   "psql", "-X", "-q", "-At", "-v", "ON_ERROR_STOP=1",
                   "-U", "admin", "-d", db, *variables, "-f", "-", stdin=sql)


def list_students(db):
    if db not in ("projectdb", "restoredb"):
        raise AppError(400, "Unknown database.")
    try:
        rows = psql("SELECT coalesce(json_agg(s ORDER BY id), '[]') FROM students s;", db)
    except AppError as error:
        if 'database "restoredb" does not exist' in str(error):
            return None
        raise
    return json.loads(rows)


def add_student(data):
    values = {}
    for field, limit in FIELDS.items():
        value = data.get(field)
        value = value.strip() if isinstance(value, str) else ""
        if not value or len(value) > limit or not value.isprintable():
            raise AppError(400, f"{field} must be 1 to {limit} printable characters.")
        values[field] = value
    values["roll_no"] = values["roll_no"].upper()
    try:
        psql("INSERT INTO students (roll_no, name, course)"
             " VALUES (:'roll_no', :'name', :'course');", **values)
    except AppError as error:
        # The unique index decides, so simultaneous inserts are safe too.
        if "students_roll_no_unique" in str(error):
            raise AppError(409, f"Duplicate rejected by PostgreSQL: roll number "
                                f"{values['roll_no']} already exists.")
        raise
    return f"Added {values['roll_no']}."


def delete_student(data):
    if type(data.get("id")) is not int:
        raise AppError(400, "id must be a number.")
    deleted = psql("DELETE FROM students WHERE id = :'id' RETURNING roll_no;", id=data["id"])
    if not deleted.strip():
        raise AppError(404, "That student no longer exists.")
    return f"Deleted {deleted.strip()}."


def list_backups():
    found = kubectl("exec", "backup-reader", "--", "find", "/backups", "-maxdepth", "1",
                    "-name", "*.sql", "-printf", r"%T@\t%s\t%f\n")
    rows = sorted((line.split("\t") for line in found.splitlines()),
                  key=lambda row: float(row[0]), reverse=True)
    return {"total": len(rows),
            "newest": [{"time": float(t), "size": int(s), "file": f} for t, s, f in rows[:20]]}


def exclusive(task):
    if not slow_task.acquire(blocking=False):
        raise AppError(409, "Another backup or restore is still running.")
    try:
        return task()
    finally:
        slow_task.release()


def backup_now():
    job = f"gui-backup-{int(time.time())}"
    kubectl("create", "job", job, f"--from=cronjob/{CRONJOB}")
    kubectl("wait", "--for=condition=complete", f"job/{job}", "--timeout=120s", timeout=130)
    return kubectl("logs", f"job/{job}")


def restore(data):
    name = data.get("file")
    if not isinstance(name, str) or not BACKUP_NAME.fullmatch(name):
        raise AppError(400, "Invalid backup file name.")
    return run([str(ROOT / "scripts/restore.sh"), name], timeout=120)


def rollback_demo():
    sql = (ROOT / "database/rollback_demo.sql").read_text()
    # 2>&1 inside the Pod keeps PostgreSQL's warning in the right place.
    return kubectl("exec", "-i", "deployment/postgres", "--", "sh", "-c",
                   'psql -X -e -v ON_ERROR_STOP=1 -v roll="$1" -U admin -d projectdb -f - 2>&1',
                   "sh", f"ROLLBACK-{int(time.time())}", stdin=sql)


GET = {
    "/api/students": lambda query: list_students(query.get("db", ["projectdb"])[0]),
    "/api/backups": lambda query: list_backups(),
}
POST = {
    "/api/students": add_student,
    "/api/students/delete": delete_student,
    "/api/backup": lambda data: exclusive(backup_now),
    "/api/restore": lambda data: exclusive(lambda: restore(data)),
    "/api/rollback-demo": lambda data: rollback_demo(),
}


class Handler(BaseHTTPRequestHandler):
    def reply(self, status, body, content_type="application/json"):
        body = body if isinstance(body, bytes) else json.dumps(body).encode()
        self.send_response(status)
        self.send_header("Content-Type", content_type)
        self.send_header("Content-Length", str(len(body)))
        self.send_header("Cache-Control", "no-store")
        self.send_header("X-Frame-Options", "DENY")
        self.end_headers()
        self.wfile.write(body)

    def handle_api(self, routes, get_argument):
        url = urlparse(self.path)
        try:
            # Stops other websites from reaching this server via the browser.
            if self.headers.get("Host") not in (f"127.0.0.1:{PORT}", f"localhost:{PORT}"):
                raise AppError(403, "Open this page on 127.0.0.1.")
            if url.path not in routes:
                raise AppError(404, "Not found.")
            self.reply(200, {"result": routes[url.path](get_argument(url))})
        except AppError as error:
            self.reply(error.status, {"error": str(error)})

    def read_json(self, _url):
        # A JSON content type cannot be sent cross-site without permission.
        if self.headers.get("Content-Type") != "application/json":
            raise AppError(415, "Send JSON.")
        try:
            size = int(self.headers.get("Content-Length", 0))
            if not 0 <= size <= 10_000:
                raise ValueError
            data = json.loads(self.rfile.read(size) or b"{}")
            if not isinstance(data, dict):
                raise ValueError
        except ValueError:
            raise AppError(400, "Invalid JSON.")
        return data

    def do_GET(self):
        if self.path == "/":
            page = (ROOT / "gui/index.html").read_bytes()
            self.reply(200, page, "text/html; charset=utf-8")
        else:
            self.handle_api(GET, lambda url: parse_qs(url.query))

    def do_POST(self):
        self.handle_api(POST, self.read_json)


if __name__ == "__main__":
    profile = run(["minikube", "profile"]).strip("* \n")
    context = run(["kubectl", "config", "current-context"]).strip()
    if context != profile:
        sys.exit(f"kubectl context is '{context}' but the Minikube profile is '{profile}'.\n"
                 f"Run: kubectl config use-context {profile}")
    server = ThreadingHTTPServer(("127.0.0.1", PORT), Handler)
    print(f"Database Backup GUI: http://127.0.0.1:{PORT}  (Ctrl+C to stop)", flush=True)
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        pass
