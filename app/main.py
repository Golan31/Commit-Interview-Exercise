"""HTTP API for the Meridian proof of concept.

GET /health reports the candidate, the deployed commit, and the region, then
runs two live checks: a Cloud SQL query and a Secret Manager read. Neither
result is hardcoded.
"""

import json
import os
import sys
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

from runtime import connect, read_secret

CONFIG_KEYS = (
    "CANDIDATE_NAME",
    "GIT_COMMIT",
    "REGION",
    "DB_HOST",
    "DB_PORT",
    "DB_NAME",
    "DB_USER",
    "DB_PASSWORD_SECRET",
    "API_TOKEN_SECRET",
)


def load_config() -> dict[str, str]:
    missing = [key for key in CONFIG_KEYS if not os.environ.get(key)]
    if missing:
        raise SystemExit("missing environment variables: " + ", ".join(missing))
    return {key: os.environ[key] for key in CONFIG_KEYS}


def log_failure(check: str, exc: Exception) -> None:
    message = str(exc).replace("\n", " ")[:300]
    print(
        f"health {check} failed: {type(exc).__name__}: {message}",
        file=sys.stderr,
        flush=True,
    )


def check_database(config: dict[str, str]) -> str:
    password = read_secret(config["DB_PASSWORD_SECRET"])
    conn = connect(password, "meridian-api")
    try:
        if getattr(conn.info, "ssl_in_use", None) is False:
            raise RuntimeError("database connection is not using TLS")
        with conn.cursor() as cur:
            cur.execute("SELECT 1")
            row = cur.fetchone()
    finally:
        conn.close()
    if row is None or row[0] != 1:
        raise RuntimeError("database query returned an unexpected result")
    return "ok"


def check_secret(config: dict[str, str]) -> str:
    read_secret(config["API_TOKEN_SECRET"])
    return "ok"


def build_report(config: dict[str, str]) -> dict[str, str]:
    try:
        db_status = check_database(config)
    except Exception as exc:
        log_failure("db", exc)
        db_status = "error"

    try:
        secret_status = check_secret(config)
    except Exception as exc:
        log_failure("secret", exc)
        secret_status = "error"

    return {
        "candidate": config["CANDIDATE_NAME"],
        "commit": config["GIT_COMMIT"],
        "region": config["REGION"],
        "db": db_status,
        "secret": secret_status,
    }


class HealthHandler(BaseHTTPRequestHandler):
    config: dict[str, str] = {}

    def do_GET(self) -> None:
        path = self.path.split("?", 1)[0]
        if path != "/health":
            self.send_response(404)
            self.end_headers()
            return

        report = build_report(self.config)
        body = json.dumps(report).encode("utf-8")
        status = 200 if report["db"] == "ok" and report["secret"] == "ok" else 503
        self.send_response(status)
        self.send_header("Content-Type", "application/json")
        self.send_header("Cache-Control", "no-store")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def log_message(self, fmt: str, *args: object) -> None:
        print(f"{self.address_string()} {fmt % args}", file=sys.stderr, flush=True)


def main() -> None:
    config = load_config()
    HealthHandler.config = config
    port = int(os.environ.get("PORT", "8080"))
    server = ThreadingHTTPServer(("0.0.0.0", port), HealthHandler)
    print(f"listening on {port}", flush=True)
    server.serve_forever()


if __name__ == "__main__":
    main()
