import os
from sqlalchemy import create_engine, inspect, text
from sqlalchemy.orm import declarative_base, sessionmaker

DATABASE_URL = os.getenv("DATABASE_URL", "sqlite:///./digidoc.db")

connect_args = {"check_same_thread": False} if DATABASE_URL.startswith("sqlite") else {}

engine = create_engine(DATABASE_URL, connect_args=connect_args)
SessionLocal = sessionmaker(autocommit=False, autoflush=False, bind=engine)

Base = declarative_base()


def get_db():
    db = SessionLocal()
    try:
        yield db
    finally:
        db.close()


def _sql_type_for_column(col) -> str:
    tname = type(col.type).__name__.upper()
    if "INT" in tname:
        return "INTEGER"
    if "FLOAT" in tname or "NUMERIC" in tname:
        return "FLOAT"
    if "BOOL" in tname:
        return "BOOLEAN"
    if "JSON" in tname:
        return "JSON"
    if "TEXT" in tname:
        return "TEXT"
    if "DATETIME" in tname:
        return "DATETIME"
    return "VARCHAR"


def ensure_schema_migrations() -> None:
    """Create missing tables and automatically add missing columns on existing SQLite/Postgres tables."""
    Base.metadata.create_all(bind=engine)
    inspector = inspect(engine)
    existing_tables = set(inspector.get_table_names())

    with engine.begin() as conn:
        for table_name, table in Base.metadata.tables.items():
            if table_name not in existing_tables:
                continue
            existing_cols = {c["name"] for c in inspector.get_columns(table_name)}
            for col in table.columns:
                if col.name not in existing_cols:
                    sql_type = _sql_type_for_column(col)
                    conn.execute(text(f"ALTER TABLE {table_name} ADD COLUMN {col.name} {sql_type}"))
