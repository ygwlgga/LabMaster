-- ============================================================
-- LabMaster — полезные запросы (для демонстрации / защиты)
-- ============================================================

-- Q1. Результаты с отклонениями по лабораториям
SELECT
    l.name AS laboratory,
    i.code,
    i.name AS indicator,
    r.value_numeric,
    r.flag,
    r.status,
    p.full_name AS patient
FROM results r
JOIN samples s ON s.sample_id = r.sample_id
JOIN laboratories l ON l.lab_id = s.lab_id
JOIN indicators i ON i.indicator_id = r.indicator_id
JOIN referrals ref ON ref.referral_id = r.referral_id
JOIN patients p ON p.patient_id = ref.patient_id
WHERE r.flag IN ('low', 'high', 'critical')
ORDER BY l.name, r.flag;

-- Q2. Среднее время от приёма образца до ввода результата
SELECT
    avg(r.entered_at - s.received_at) AS avg_processing_time
FROM results r
JOIN samples s ON s.sample_id = r.sample_id
WHERE r.entered_at IS NOT NULL AND s.received_at IS NOT NULL;

-- Q3. Топ показателей с критическими значениями
SELECT
    i.code,
    i.name,
    count(*) AS critical_count
FROM results r
JOIN indicators i ON i.indicator_id = r.indicator_id
WHERE r.flag = 'critical'
GROUP BY i.code, i.name
ORDER BY critical_count DESC
LIMIT 10;

-- Q4. Направления пациента со статусами
SELECT
    p.full_name,
    r.referral_number,
    r.status,
    r.created_at,
    st.full_name AS doctor
FROM referrals r
JOIN patients p ON p.patient_id = r.patient_id
JOIN staff st ON st.staff_id = r.doctor_id
WHERE p.full_name ILIKE '%Смирнова%'
ORDER BY r.created_at DESC;

-- Q5. Аудит изменений за последние 30 дней
SELECT
    table_name,
    record_id,
    action,
    changed_at,
    left(old_values::text, 80) AS old_preview,
    left(new_values::text, 80) AS new_preview
FROM audit_log
WHERE changed_at > now() - interval '30 days'
ORDER BY changed_at DESC
LIMIT 50;

-- Q6. Загрузка лабораторий
SELECT * FROM v_lab_workload ORDER BY total DESC;

-- Q7. Результаты с нормами (представление)
SELECT
    patient_name,
    indicator_code,
    value_numeric,
    min_value,
    max_value,
    flag,
    status
FROM v_results_with_norms
ORDER BY patient_name, indicator_code
LIMIT 50;

-- Q8. Пациенты с количеством направлений и результатов
SELECT * FROM v_patient_referrals ORDER BY created_at DESC;

-- Q9. Количество направлений по врачам
SELECT
    st.staff_id,
    st.full_name AS doctor,
    count(r.referral_id) AS referral_count
FROM staff st
LEFT JOIN referrals r ON r.doctor_id = st.staff_id
GROUP BY st.staff_id, st.full_name
ORDER BY referral_count DESC;


-- Q10. Количество образцов по лабораториям и статусам
SELECT
    l.name AS laboratory,
    s.status,
    count(*) AS sample_count
FROM samples s
JOIN laboratories l ON l.lab_id = s.lab_id
GROUP BY l.name, s.status
ORDER BY l.name, sample_count DESC;


-- Q11. Количество выполненных исследований по показателям
SELECT
    i.code,
    i.name AS indicator,
    count(r.result_id) AS result_count
FROM indicators i
LEFT JOIN results r ON r.indicator_id = i.indicator_id
GROUP BY i.indicator_id, i.code, i.name
ORDER BY result_count DESC;


-- Q12. Распределение результатов по статусам
SELECT
    status,
    count(*) AS result_count
FROM results
GROUP BY status
ORDER BY result_count DESC;


-- Q13. Пациенты с наибольшим количеством результатов
SELECT
    p.patient_id,
    p.full_name,
    count(r.result_id) AS result_count
FROM patients p
JOIN referrals ref ON ref.patient_id = p.patient_id
JOIN results r ON r.referral_id = ref.referral_id
GROUP BY p.patient_id, p.full_name
ORDER BY result_count DESC
LIMIT 20;


-- Q14. Пациенты без направлений
SELECT
    p.patient_id,
    p.full_name
FROM patients p
LEFT JOIN referrals r ON r.patient_id = p.patient_id
WHERE r.referral_id IS NULL
ORDER BY p.full_name;


-- Q15. Количество образцов по каждому направлению
SELECT
    r.referral_id,
    r.referral_number,
    r.status,
    count(s.sample_id) AS sample_count
FROM referrals r
LEFT JOIN samples s ON s.referral_id = r.referral_id
GROUP BY r.referral_id, r.referral_number, r.status
ORDER BY sample_count DESC;


-- Q16. Направления, созданные за последние 30 дней
SELECT
    referral_id,
    referral_number,
    patient_id,
    doctor_id,
    status,
    created_at
FROM referrals
WHERE created_at >= now() - interval '30 days'
ORDER BY created_at DESC;


-- Q17. Количество аудиторских событий по таблицам и действиям
SELECT
    table_name,
    action,
    count(*) AS event_count
FROM audit_log
GROUP BY table_name, action
ORDER BY event_count DESC;


-- Q18. Количество критических результатов по лабораториям
SELECT
    l.name AS laboratory,
    count(r.result_id) AS critical_count
FROM results r
JOIN samples s ON s.sample_id = r.sample_id
JOIN laboratories l ON l.lab_id = s.lab_id
WHERE r.flag = 'critical'
GROUP BY l.lab_id, l.name
ORDER BY critical_count DESC;

-- ============================================================
-- ============================================================
-- Примеры вызова процедур
-- ============================================================

-- Демонстрационные вызовы.
-- Для выполнения необходимо предварительно установить контекст
-- пользователя и переключить роль PostgreSQL.

-- Врач (user_id = 2):
-- SET ROLE lm_admin;
-- SELECT set_session_context(2, 'doctor');
-- RESET ROLE;
-- SET ROLE lm_doctor;

-- Верификация результата:
-- CALL verify_result(1, 2);

-- Публикация результата:
-- CALL change_status('result', 7, 'released', 2);

-- Завершение направления:
-- CALL change_status('referral', 2, 'completed', 2);

-- RESET ROLE;


-- Лаборант (user_id = 4):
-- SET ROLE lm_admin;
-- SELECT set_session_context(4, 'lab_technician');
-- RESET ROLE;
-- SET ROLE lm_lab_technician;

-- Завершение исследования:
-- CALL change_status('sample', 3, 'completed', 4);

-- Ввод результата:
-- CALL submit_result(3, 4, 250, 4, NULL);

-- RESET ROLE;
