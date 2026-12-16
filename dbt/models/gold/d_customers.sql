{{
    config(
        materialized='table'
    )
}}

/*
  Gold Customers (Data Governance: PII Masking)
  - Masks customer name, email, and phone while preserving analytical join keys
    and deterministic hashes (`email_hash`, `phone_hash`) + `ver` from Bronze/Silver.
*/

SELECT
    id,
    CASE
        WHEN first_name IS NULL OR LENGTH(first_name) = 0 THEN NULL
        ELSE LEFT(first_name, 1) || '***'
    END AS first_name_masked,
    CASE
        WHEN last_name IS NULL OR LENGTH(last_name) = 0 THEN NULL
        ELSE LEFT(last_name, 1) || '***'
    END AS last_name_masked,
    CASE
        WHEN email IS NULL OR POSITION('@' IN email) = 0 THEN '***'
        ELSE '***@' || SPLIT_PART(email, '@', 2)
    END AS email_masked,
    SHA256(LOWER(TRIM(email))) AS email_hash,
    CASE
        WHEN phone IS NULL OR LENGTH(phone) < 4 THEN '***'
        ELSE '***' || RIGHT(phone, 4)
    END AS phone_masked,
    CASE
        WHEN phone IS NULL OR LENGTH(TRIM(phone)) = 0 THEN NULL
        ELSE SHA256(TRIM(phone))
    END AS phone_hash,
    is_test,
    ver,
    created_at,
    updated_at
FROM {{ ref('prod_silver_customers') }}
