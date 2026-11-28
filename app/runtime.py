"""Shared Cloud SQL and Secret Manager access for the API and the migration job."""

import os

import psycopg
from google.cloud import secretmanager


def read_secret(secret_version: str) -> str:
    """Read one secret version. Called on each health request; nothing is cached."""
    client = secretmanager.SecretManagerServiceClient(transport="rest")
    response = client.access_secret_version(request={"name": secret_version})
    payload = response.payload.data.decode("utf-8")
    if payload == "":
        raise RuntimeError("secret payload is empty")
    return payload


def connect(password: str, application_name: str) -> psycopg.Connection:
    """Open a TLS connection to the Private Service Connect endpoint."""
    return psycopg.connect(
        host=os.environ["DB_HOST"],
        port=int(os.environ["DB_PORT"]),
        dbname=os.environ["DB_NAME"],
        user=os.environ["DB_USER"],
        password=password,
        sslmode="require",
        connect_timeout=10,
        application_name=application_name,
    )
