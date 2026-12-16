CREATE OR REPLACE TABLE d_date AS
SELECT
    CAST(strftime(d, '%Y%m%d') AS INTEGER)        AS date_key,
    d::DATE                                       AS date,
    YEAR(d)                                       AS year,
    QUARTER(d)                                    AS quarter,
    'Q' || QUARTER(d)                             AS quarter_name,
    MONTH(d)                                      AS month,
    strftime(d, '%B')                             AS month_name,
    strftime(d, '%b')                             AS month_short,
    strftime(d, '%Y-%m')                          AS year_month,
    CAST(strftime(d, '%Y%m') AS INTEGER)          AS year_month_key,
    WEEKOFYEAR(d)                                 AS iso_week,
    ISOYEAR(d)                                    AS iso_year,
    DAY(d)                                        AS day,
    DAYOFYEAR(d)                                  AS day_of_year,
    ISODOW(d)                                     AS day_of_week,      -- 1 = Mon ... 7 = Sun
    strftime(d, '%A')                             AS day_name,
    strftime(d, '%a')                             AS day_short,
    ISODOW(d) IN (6, 7)                           AS is_weekend,
    d = DATE_TRUNC('month', d)                    AS is_month_start,
    d = LAST_DAY(d)                               AS is_month_end,
    DATE_TRUNC('month', d)::DATE                  AS month_start_date,
    LAST_DAY(d)::DATE                             AS month_end_date,
    DATE_TRUNC('week', d)::DATE                   AS week_start_date,
    DATE_TRUNC('quarter', d)::DATE                AS quarter_start_date,
    DATE_TRUNC('year', d)::DATE                   AS year_start_date
FROM generate_series(DATE '2015-01-01', DATE '2035-12-31', INTERVAL 1 DAY) AS t(d);