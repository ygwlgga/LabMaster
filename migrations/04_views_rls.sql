```sql
-- ============================================================
-- LabMaster — представления и RLS
-- ============================================================

-- ------------------------------------------------------------
-- Представления
-- ------------------------------------------------------------

CREATE OR REPLACE VIEW v_results_with_norms AS
SELECT
    r.result_id,
    r.sample_id,
    r.referral_id,
    i.code AS indicator_code,
    i.name AS indicator_name,
    i.unit,
    r.value_numeric,
    r.value_text,
    r.flag,
    r.status,
    nr.min_value,
    nr.max_value,
    nr.critical_min,
    nr.critical_max,
    p.full_name AS patient_name,
    p.gender,
    p.birth_date,
    r.entered_at,
    r.verified_at,
    r.entered_by,
    r.verified_by
FROM results r
JOIN indicators i ON i.indicator_id = r.indicator_id
JOIN samples s ON s.sample_id = r.sample_id
JOIN referrals ref ON ref.referral_id = r.referral_id
JOIN patients p ON p.patient_id = ref.patient_id
LEFT JOIN LATERAL get_norm_range(
    r.indicator_id,
    p.gender,
    EXTRACT(YEAR FROM age(current_date, p.birth_date))::int
) nr ON true;

COMMENT ON VIEW v_results_with_norms IS
    'Результаты с нормами и данными пациента';


CREATE OR REPLACE VIEW v_lab_workload AS
SELECT
    l.lab_id,
    l.name AS lab_name,
    count(s.sample_id) FILTER (WHERE s.status = 'received') AS received,
    count(s.sample_id) FILTER (WHERE s.status = 'in_analysis') AS in_analysis,
    count(s.sample_id) FILTER (WHERE s.status = 'completed') AS completed,
    count(s.sample_id) FILTER (WHERE s.status = 'rejected') AS rejected,
    count(s.sample_id) AS total
FROM laboratories l
LEFT JOIN samples s ON s.lab_id = l.lab_id
GROUP BY l.lab_id, l.name;

COMMENT ON VIEW v_lab_workload IS
    'Загрузка лабораторий по статусам образцов';


CREATE OR REPLACE VIEW v_patient_referrals AS
SELECT
    p.patient_id,
    p.full_name,
    r.referral_id,
    r.referral_number,
    r.status AS referral_status,
    r.created_at,
    s.full_name AS doctor_name,
    (
        SELECT count(*)
        FROM samples sm
        WHERE sm.referral_id = r.referral_id
    ) AS samples_count,
    (
        SELECT count(*)
        FROM results res
        WHERE res.referral_id = r.referral_id
    ) AS results_count
FROM patients p
JOIN referrals r ON r.patient_id = p.patient_id
JOIN staff s ON s.staff_id = r.doctor_id;

COMMENT ON VIEW v_patient_referrals IS
    'Направления пациентов с количеством образцов и результатов';


-- ------------------------------------------------------------
-- Row Level Security
-- ------------------------------------------------------------

ALTER TABLE patients ENABLE ROW LEVEL SECURITY;
ALTER TABLE referrals ENABLE ROW LEVEL SECURITY;
ALTER TABLE results ENABLE ROW LEVEL SECURITY;

CREATE POLICY patient_own_data ON patients
    FOR SELECT
    USING (
        user_id = NULLIF(current_setting('app.current_user_id', true), '')::bigint
        OR current_setting('app.current_role', true)
            IN ('doctor', 'admin', 'lab_technician')
    );

CREATE POLICY patient_own_referrals ON referrals
    FOR SELECT
    USING (
        patient_id IN (
            SELECT patient_id
            FROM patients
            WHERE user_id = NULLIF(
                current_setting('app.current_user_id', true), ''
            )::bigint
        )
        OR current_setting('app.current_role', true)
            IN ('doctor', 'admin', 'lab_technician')
    );

CREATE POLICY patient_own_results ON results
    FOR SELECT
    USING (
        (
            status = 'released'
            AND referral_id IN (
                SELECT r.referral_id
                FROM referrals r
                JOIN patients p ON p.patient_id = r.patient_id
                WHERE p.user_id = NULLIF(
                    current_setting('app.current_user_id', true), ''
                )::bigint
            )
        )
        OR current_setting('app.current_role', true)
            IN ('doctor', 'admin', 'lab_technician')
    );


-- ------------------------------------------------------------
-- Установка контекста сессии
-- ------------------------------------------------------------

CREATE OR REPLACE FUNCTION set_session_context(
    p_user_id bigint,
    p_role varchar
)
RETURNS void
LANGUAGE plpgsql
AS $$
BEGIN
    PERFORM set_config('app.current_user_id', p_user_id::text, false);
    PERFORM set_config('app.current_role', p_role, false);
END;
$$;

COMMENT ON FUNCTION set_session_context IS
    'Устанавливает user_id и role для RLS';
```
