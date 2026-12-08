import os
from getpass import getpass
from sqlalchemy import create_engine, inspect, select, Integer, text
from sqlalchemy.engine import URL
from app import app, db
def main():
    sqlite_url = app.config["SQLALCHEMY_DATABASE_URI"]
    sqlite_engine = create_engine(sqlite_url)
    password = getpass("PostgreSQL password: ")
    postgres_url = URL.create(
        drivername="postgresql+psycopg",
        username="postgres",
        password=password,
        host="localhost",
        port=5432,
        database="university_cabinet",
    )
    postgres_engine = create_engine(postgres_url)
    try:
        existing_tables = inspect(postgres_engine).get_table_names()
        if existing_tables:
            print("PostgreSQL database is not empty.")
            print("Existing tables:", existing_tables)
            print("No data was copied. Check the database first.")
            return
        source_tables = set(inspect(sqlite_engine).get_table_names())
        db.metadata.create_all(postgres_engine)
        with sqlite_engine.connect() as source, \
                postgres_engine.begin() as destination:
            for table in db.metadata.sorted_tables:
                if table.name not in source_tables:
                    continue
                rows = source.execute(select(table)).mappings().all()
                if rows:
                    destination.execute(
                        table.insert(),
                        [dict(row) for row in rows],
                    )
                print(f"{table.name}: {len(rows)} rows copied")
            preparer = postgres_engine.dialect.identifier_preparer
            for table in db.metadata.sorted_tables:
                pk = table.autoincrement_column
                if pk is None or not isinstance(pk.type, Integer):
                    continue
                table_name = preparer.quote(table.name)
                column_name = preparer.quote(pk.name)
                destination.execute(
                    text(
                        f"""
                        SELECT setval(
                            pg_get_serial_sequence(
                                :table_name, :column_name
                            ),
                            COALESCE(MAX({column_name}), 1),
                            MAX({column_name}) IS NOT NULL
                        )
                        FROM {table_name}
                        """
                    ),
                    {
                        "table_name": table.name,
                        "column_name": pk.name,
                    },
                )

        print("\nMigration completed successfully!")
    finally:
        sqlite_engine.dispose()
        postgres_engine.dispose()
if __name__ == "__main__":
    main()