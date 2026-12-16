-- =============================================================================
-- DuckDB SQL Extensions
-- =============================================================================
-- Installs and loads extensions used by the Bronze -> Silver -> Gold pipeline.

-- JSON support for Silver DLQ raw_payload serialization (TO_JSON / STRUCT_PACK)
INSTALL json;
LOAD json;

-- Parquet support for optional archival / export
INSTALL parquet;
LOAD parquet;

-- HTTP/S3 object storage support (for cloud CSV/Parquet ingestion)
INSTALL httpfs;
LOAD httpfs;
