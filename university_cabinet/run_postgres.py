import os
import sys
import subprocess
from getpass import getpass
from sqlalchemy.engine import URL
password = getpass("PostgreSQL password: ")
url = URL.create(
    drivername="postgresql+psycopg",
    username="postgres",
    password=password,
    host="localhost",
    port=5432,
    database="university_cabinet",
)
env = os.environ.copy()
env["DATABASE_URL"] = url.render_as_string(hide_password=False)
subprocess.run([sys.executable, "app.py"], env=env)