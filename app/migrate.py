"""Apply the proof-of-concept schema over the private Cloud SQL path.

Runs as a Cloud Run Job with its own service account. The job reads only the
database password from Secret Manager.
"""

import os
import sys
import time

from runtime import connect, read_secret

REQUIRED = (
    "DB_HOST",
    "DB_PORT",
    "DB_NAME",
    "DB_USER",
    "DB_PASSWORD_SECRET",
)

STATEMENTS = (
    """
    CREATE TABLE IF NOT EXISTS meridian_meta (
        id integer PRIMARY KEY,
        note text NOT NULL
    )
    """,
    """
    INSERT INTO meridian_meta (id, note)
    VALUES (1, 'synthetic')
    ON CONFLICT (id) DO NOTHING
    """,
)


def main() -> None:
    missing = [key for key in REQUIRED if not os.environ.get(key)]
    if missing:
        raise SystemExit("missing environment variables: " + ", ".join(missing))

    password = read_secret(os.environ["DB_PASSWORD_SECRET"])
    conn = None
    last_error: Exception | None = None
    for attempt in range(1, 6):
        try:
            conn = connect(password, "meridian-migrate")
            break
        except Exception as exc:
            last_error = exc
            print(
                f"database not ready, attempt {attempt}: {type(exc).__name__}: {exc}",
                file=sys.stderr,
                flush=True,
            )
            if attempt < 5:
                time.sleep(5)
    if conn is None:
        raise SystemExit(1) from last_error

    try:
        if getattr(conn.info, "ssl_in_use", None) is False:
            raise RuntimeError("database connection is not using TLS")
        with conn.cursor() as cur:
            for statement in STATEMENTS:
                cur.execute(statement)
        conn.commit()
    finally:
        conn.close()
    print("migration applied", flush=True)


if __name__ == "__main__":
    try:
        main()
    except Exception as exc:
        print(f"migration failed: {type(exc).__name__}: {exc}", file=sys.stderr, flush=True)
        raise SystemExit(1) from exc
