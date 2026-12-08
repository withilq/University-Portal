
import http.client
import os
import sys

HOST = "127.0.0.1"
PORT = int(os.environ.get("HEALTHCHECK_PORT", "5000"))
PATH = os.environ.get("HEALTHCHECK_PATH", "/")
TIMEOUT = 3


def check_http():
    conn = http.client.HTTPConnection(HOST, PORT, timeout=TIMEOUT)
    try:
        conn.request("GET", PATH)
        status = conn.getresponse().status
    finally:
        conn.close()
    if status >= 500:
        raise RuntimeError(f"HTTP {status}")
    return f"HTTP {status}"


def check_database():
    url = os.environ.get("DATABASE_URL_DOCKER")
    if not url:
        raise RuntimeError("DATABASE_URL_DOCKER is not set")
    if not url.startswith("postgresql"):
        raise RuntimeError("DATABASE_URL_DOCKER is not a PostgreSQL URL")

    from sqlalchemy import create_engine, text

    engine = create_engine(url, connect_args={"connect_timeout": TIMEOUT})
    try:
        with engine.connect() as conn:
            conn.execute(text("SELECT 1"))
    finally:
        engine.dispose()
    return "SELECT 1 succeeded"


def run(name, check):
    try:
        detail = check()
    except RuntimeError as exc:
        # Messages raised above are written by us and contain no secrets.
        print(f"FAIL {name}: {exc}")
        return False
    except Exception as exc:
        # Print only the exception class: library messages can include hosts or URLs.
        print(f"FAIL {name}: {type(exc).__name__}")
        return False
    print(f"OK {name}: {detail}")
    return True


def main():
    results = [run("http", check_http), run("db", check_database)]
    return 0 if all(results) else 1


if __name__ == "__main__":
    sys.exit(main())