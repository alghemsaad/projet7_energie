CREATE DATABASE IF NOT EXISTS energie_db;
USE energie_db;

CREATE EXTERNAL TABLE IF NOT EXISTS conso_brute_ext (
    date_str STRING,
    time_str STRING,
    global_active_power STRING,
    global_reactive_power STRING,
    voltage STRING,
    global_intensity STRING,
    sub_metering_1 STRING,
    sub_metering_2 STRING,
    sub_metering_3 STRING
)
ROW FORMAT DELIMITED
FIELDS TERMINATED BY ';'
STORED AS TEXTFILE
LOCATION '/data/energie/raw'
TBLPROPERTIES ("skip.header.line.count"="1");

SET hive.exec.dynamic.partition=true;
SET hive.exec.dynamic.partition.mode=nonstrict;

CREATE TABLE IF NOT EXISTS conso_horaire_orc (
    dt_heure TIMESTAMP,
    conso_moy_kw DOUBLE,
    conso_max_kw DOUBLE,
    tension_moy DOUBLE,
    sub_1_total DOUBLE,
    sub_2_total DOUBLE,
    sub_3_total DOUBLE
)
PARTITIONED BY (annee INT, mois INT)
STORED AS ORC;

INSERT OVERWRITE TABLE conso_horaire_orc PARTITION (annee, mois)
SELECT
    CAST(
        concat(
            substr(regexp_replace(trim(date_str), '^([0-9]{1,2})/([0-9]{1,2})/([0-9]{4})$', '$3-$2-$1'), 1, 10),
            ' ',
            substr(trim(time_str), 1, 2),
            ':00:00'
        ) AS TIMESTAMP
    ) AS dt_heure,
    AVG(CAST(global_active_power AS DOUBLE)) AS conso_moy_kw,
    MAX(CAST(global_active_power AS DOUBLE)) AS conso_max_kw,
    AVG(CAST(voltage AS DOUBLE)) AS tension_moy,
    SUM(CAST(sub_metering_1 AS DOUBLE)) AS sub_1_total,
    SUM(CAST(sub_metering_2 AS DOUBLE)) AS sub_2_total,
    SUM(CAST(sub_metering_3 AS DOUBLE)) AS sub_3_total,
    YEAR(
        CAST(regexp_replace(trim(date_str), '^([0-9]{1,2})/([0-9]{1,2})/([0-9]{4})$', '$3-$2-$1') AS DATE)
    ) AS annee,
    MONTH(
        CAST(regexp_replace(trim(date_str), '^([0-9]{1,2})/([0-9]{1,2})/([0-9]{4})$', '$3-$2-$1') AS DATE)
    ) AS mois
FROM conso_brute_ext
WHERE global_active_power IS NOT NULL
  AND trim(global_active_power) != ''
  AND trim(global_active_power) != '?'
  AND CAST(global_active_power AS DOUBLE) IS NOT NULL
GROUP BY
    CAST(
        concat(
            substr(regexp_replace(trim(date_str), '^([0-9]{1,2})/([0-9]{1,2})/([0-9]{4})$', '$3-$2-$1'), 1, 10),
            ' ',
            substr(trim(time_str), 1, 2),
            ':00:00'
        ) AS TIMESTAMP
    ),
    YEAR(
        CAST(regexp_replace(trim(date_str), '^([0-9]{1,2})/([0-9]{1,2})/([0-9]{4})$', '$3-$2-$1') AS DATE)
    ),
    MONTH(
        CAST(regexp_replace(trim(date_str), '^([0-9]{1,2})/([0-9]{1,2})/([0-9]{4})$', '$3-$2-$1') AS DATE)
    );
