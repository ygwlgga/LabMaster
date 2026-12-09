
-- ============================================================
-- LabMaster: генератор тестовых данных
-- Создаёт связанных пациентов, направления, образцы и результаты.
-- Запускать от имени postgres.
-- ============================================================

BEGIN;

-- НАСТРОЙКА: количество новых пациентов в одной партии.
-- 10000 пациентов = 10000 направлений = 20000 образцов = 100000 результатов.

CREATE TEMP TABLE _gen_config (
    batch_tag text NOT NULL,
    patient_count integer NOT NULL
) ON COMMIT DROP;

INSERT INTO _gen_config (batch_tag, patient_count)
VALUES (
    'B' || to_char(clock_timestamp(), 'YYYYMMDDHH24MISSMS')
        || '_' || txid_current(),
    10000
);

-- Временные таблицы для связи созданных записей.

CREATE TEMP TABLE _gen_patients (
    n integer,
    patient_id bigint,
    gender char(1),
    birth_date date
) ON COMMIT DROP;

CREATE TEMP TABLE _gen_referrals (
    n integer,
    referral_id bigint
) ON COMMIT DROP;

CREATE TEMP TABLE _gen_samples (
    n integer,
    sample_no integer,
    sample_id bigint
) ON COMMIT DROP;

-- ============================================================
-- 1. ПАЦИЕНТЫ
-- ============================================================

WITH source_data AS (
    SELECT
        g.n,
        CASE WHEN g.n % 2 = 0 THEN 'M' ELSE 'F' END::char(1) AS gender,
        make_date(
            1966 + (g.n % 40),
            1 + (g.n * 7 % 12),
            1 + (g.n * 13 % 27)
        ) AS birth_date,
        'LM_TEST_' || c.batch_tag || '_' || g.n AS full_name
    FROM generate_series(
        1,
        (SELECT patient_count FROM _gen_config)
    ) AS g(n)
    CROSS JOIN _gen_config c
),
inserted AS (
    INSERT INTO patients (full_name, gender, birth_date)
    SELECT full_name, gender, birth_date
    FROM source_data
    RETURNING patient_id, full_name
)
INSERT INTO _gen_patients (n, patient_id, gender, birth_date)
SELECT
    s.n,
    i.patient_id,
    s.gender,
    s.birth_date
FROM source_data s
JOIN inserted i ON i.full_name = s.full_name;

-- ============================================================
-- 2. НАПРАВЛЕНИЯ
-- ============================================================

WITH source_data AS (
    SELECT
        p.n,
        p.patient_id,
        'LM-GEN-' || c.batch_tag || '-' || p.n AS referral_number,
        CASE WHEN p.n % 2 = 0 THEN 2 ELSE 3 END AS doctor_id
    FROM _gen_patients p
    CROSS JOIN _gen_config c
),
inserted AS (
    INSERT INTO referrals (
        referral_number,
        patient_id,
        doctor_id,
        status,
        notes
    )
    SELECT
        referral_number,
        patient_id,
        doctor_id,
        'registered',
        'Автоматически созданные тестовые данные'
    FROM source_data
    RETURNING referral_id, referral_number
)
INSERT INTO _gen_referrals (n, referral_id)
SELECT s.n, i.referral_id
FROM source_data s
JOIN inserted i ON i.referral_number = s.referral_number;

-- ============================================================
-- 3. СВЯЗЬ НАПРАВЛЕНИЙ С ДВУМЯ ВИДАМИ АНАЛИЗОВ
-- OAK = 1, BH = 2
-- ============================================================

INSERT INTO referral_analyses (referral_id, analysis_type_id)
SELECT r.referral_id, a.analysis_type_id
FROM _gen_referrals r
CROSS JOIN (
    VALUES (1), (2)
) AS a(analysis_type_id);

-- ============================================================
-- 4. ОБРАЗЦЫ
-- По два образца на направление.
-- ============================================================

WITH source_data AS (
    SELECT
        r.n,
        r.referral_id,
        s.sample_no,
        'LM-GEN-' || c.batch_tag || '-' || r.n
            || '-' || s.sample_no AS barcode,
        ((r.n + s.sample_no - 2) % 4) + 1 AS lab_id,
        CASE
            WHEN r.n % 2 = 0 THEN 4
            ELSE 5
        END AS received_by
    FROM _gen_referrals r
    CROSS JOIN _gen_config c
    CROSS JOIN (VALUES (1), (2)) AS s(sample_no)
),
inserted AS (
    INSERT INTO samples (
        referral_id,
        sample_type,
        status,
        received_at,
        received_by,
        lab_id,
        barcode
    )
    SELECT
        referral_id,
        'venous_blood',
        'received',
        now(),
        received_by,
        lab_id,
        barcode
    FROM source_data
    RETURNING sample_id, barcode
)
INSERT INTO _gen_samples (n, sample_no, sample_id)
SELECT s.n, s.sample_no, i.sample_id
FROM source_data s
JOIN inserted i ON i.barcode = s.barcode;

-- ============================================================
-- 5. РЕЗУЛЬТАТЫ
-- 10 показателей на направление:
-- 5 показателей в первом образце и 5 во втором.
-- Значения берутся из середины подходящего диапазона норм.
-- ============================================================

INSERT INTO results (
    sample_id,
    referral_id,
    indicator_id,
    value_numeric,
    status,
    flag,
    entered_by,
    entered_at
)
SELECT
    sm.sample_id,
    r.referral_id,
    indicators.indicator_id,
    round(
        (norm.min_value + norm.max_value) / 2,
        2
    ),
    'entered',
    'normal',
    CASE WHEN r.n % 2 = 0 THEN 4 ELSE 5 END,
    now()
FROM _gen_referrals r
JOIN _gen_patients p ON p.n = r.n
CROSS JOIN LATERAL (
    SELECT
        g.ind_no,
        (ARRAY[1, 2, 3, 4, 10, 5, 6, 7, 8, 9])[g.ind_no]
            AS indicator_id,
        CASE WHEN g.ind_no <= 5 THEN 1 ELSE 2 END AS sample_no
    FROM generate_series(1, 10) AS g(ind_no)
) indicators
JOIN _gen_samples sm
    ON sm.n = r.n
   AND sm.sample_no = indicators.sample_no
JOIN LATERAL (
    SELECT nr.min_value, nr.max_value
    FROM norm_ranges nr
    WHERE nr.indicator_id = indicators.indicator_id
      AND (nr.gender IS NULL OR nr.gender = p.gender)
      AND (nr.age_from IS NULL OR nr.age_from <=
           EXTRACT(YEAR FROM age(current_date, p.birth_date)))
      AND (nr.age_to IS NULL OR nr.age_to >=
           EXTRACT(YEAR FROM age(current_date, p.birth_date)))
      AND nr.min_value IS NOT NULL
      AND nr.max_value IS NOT NULL
    ORDER BY (nr.gender = p.gender) DESC NULLS LAST
    LIMIT 1
) norm ON true;

-- ============================================================
-- 6. ПРОВЕРКА РЕЗУЛЬТАТА ГЕНЕРАЦИИ
-- ============================================================

SELECT 'patients' AS table_name, COUNT(*) AS generated_rows
FROM _gen_patients

UNION ALL

SELECT 'referrals', COUNT(*)
FROM _gen_referrals

UNION ALL

SELECT 'samples', COUNT(*)
FROM _gen_samples

UNION ALL

SELECT 'results', COUNT(*)
FROM results r
JOIN _gen_referrals gr ON gr.referral_id = r.referral_id;

COMMIT;

-- Конец генератора.
