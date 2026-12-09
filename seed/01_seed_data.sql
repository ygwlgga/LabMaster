-- ============================================================
-- LabMaster — тестовые данные (исправленная версия)
-- Можно запускать повторно: сначала очищает таблицы
-- ============================================================

TRUNCATE TABLE
    audit_log,
    results,
    samples,
    referral_analyses,
    referrals,
    analysis_indicators,
    analysis_types,
    norm_ranges,
    indicators,
    analysis_categories,
    staff_laboratories,
    laboratories,
    staff,
    patients,
    users
RESTART IDENTITY CASCADE;

INSERT INTO users (login, password_hash, role) VALUES
('admin',     'hash_admin',  'admin'),
('doctor1',   'hash_doc1',   'doctor'),
('doctor2',   'hash_doc2',   'doctor'),
('labtech1',  'hash_lab1',   'lab_technician'),
('labtech2',  'hash_lab2',   'lab_technician'),
('patient1',  'hash_pat1',   'patient'),
('patient2',  'hash_pat2',   'patient'),
('patient3',  'hash_pat3',   'patient');

INSERT INTO staff (user_id, full_name, position, is_senior)
SELECT u.user_id, v.full_name, v.position, v.is_senior
FROM (VALUES
    ('admin',    'Админов Алексей Петрович',    'Администратор системы', true),
    ('doctor1',  'Сидоров Иван Сергеевич',      'Врач-терапевт',         true),
    ('doctor2',  'Козлова Мария Александровна', 'Врач-гематолог',        false),
    ('labtech1', 'Петрова Анна Владимировна',   'Лаборант',              false),
    ('labtech2', 'Иванов Дмитрий Олегович',     'Старший лаборант',      true)
) AS v(login, full_name, position, is_senior)
JOIN users u ON u.login = v.login;

INSERT INTO patients (user_id, full_name, gender, birth_date, phone, email)
SELECT u.user_id, v.full_name, v.gender, v.birth_date::date, v.phone, v.email
FROM (VALUES
    ('patient1', 'Смирнова Ольга Игоревна',  'F', '1985-03-12', '+79001112233', 'smirnova@mail.ru'),
    ('patient2', 'Кузнецов Павел Андреевич', 'M', '1978-11-05', '+79004445566', 'kuznetsov@mail.ru'),
    ('patient3', 'Васильева Елена Сергеевна','F', '1992-07-22', '+79007778899', 'vasilieva@mail.ru')
) AS v(login, full_name, gender, birth_date, phone, email)
JOIN users u ON u.login = v.login;

INSERT INTO laboratories (parent_lab_id, name, lab_type) VALUES
(NULL, 'Центральная клиническая лаборатория', 'clinical');

INSERT INTO laboratories (parent_lab_id, name, lab_type)
SELECT lab_id, 'Отделение гематологии', 'hematology'
FROM laboratories WHERE name = 'Центральная клиническая лаборатория';

INSERT INTO laboratories (parent_lab_id, name, lab_type)
SELECT lab_id, 'Отделение биохимии', 'biochemistry'
FROM laboratories WHERE name = 'Центральная клиническая лаборатория';

INSERT INTO laboratories (parent_lab_id, name, lab_type) VALUES
(NULL, 'Лаборатория поликлиники №3', 'clinical');

INSERT INTO staff_laboratories (staff_id, lab_id)
SELECT s.staff_id, l.lab_id
FROM staff s
CROSS JOIN laboratories l
WHERE s.full_name = 'Сидоров Иван Сергеевич'
  AND l.name = 'Центральная клиническая лаборатория';

INSERT INTO staff_laboratories (staff_id, lab_id)
SELECT s.staff_id, l.lab_id
FROM staff s
JOIN laboratories l ON l.name IN ('Отделение гематологии', 'Отделение биохимии')
WHERE s.full_name IN ('Козлова Мария Александровна', 'Петрова Анна Владимировна', 'Иванов Дмитрий Олегович');

INSERT INTO analysis_categories (parent_id, name) VALUES
(NULL, 'Общеклинические'),
(NULL, 'Биохимические');

INSERT INTO analysis_categories (parent_id, name)
SELECT category_id, 'Общий анализ крови'
FROM analysis_categories WHERE name = 'Общеклинические';

INSERT INTO analysis_categories (parent_id, name)
SELECT category_id, 'Биохимия крови'
FROM analysis_categories WHERE name = 'Биохимические';

INSERT INTO indicators (code, name, unit, value_type, description) VALUES
('HGB',  'Гемоглобин',               'г/л',     'numeric', 'Концентрация гемоглобина'),
('RBC',  'Эритроциты',               '10^12/л', 'numeric', 'Количество эритроцитов'),
('WBC',  'Лейкоциты',                '10^9/л',  'numeric', 'Количество лейкоцитов'),
('PLT',  'Тромбоциты',               '10^9/л',  'numeric', 'Количество тромбоцитов'),
('GLU',  'Глюкоза',                  'ммоль/л', 'numeric', 'Глюкоза крови'),
('CHOL', 'Холестерин общий',         'ммоль/л', 'numeric', 'Общий холестерин'),
('ALT',  'АЛТ',                      'Ед/л',    'numeric', 'Аланинаминотрансфераза'),
('AST',  'АСТ',                      'Ед/л',    'numeric', 'Аспартатаминотрансфераза'),
('CREA', 'Креатинин',                'мкмоль/л','numeric', 'Креатинин'),
('ESR',  'СОЭ',                      'мм/ч',    'numeric', 'Скорость оседания эритроцитов');

INSERT INTO norm_ranges (indicator_id, gender, age_from, age_to, min_value, max_value, critical_min, critical_max)
SELECT i.indicator_id, v.gender, v.age_from, v.age_to, v.min_value, v.max_value, v.critical_min, v.critical_max
FROM (VALUES
    ('HGB', 'M',  18, 65, 130, 160, 100, 200),
    ('HGB', 'F',  18, 65, 120, 140,  90, 180),
    ('HGB', NULL,  0, 17, 110, 140,  80, 170),
    ('RBC', 'M',  18, 65, 4.0, 5.5, 2.5, 7.0),
    ('RBC', 'F',  18, 65, 3.5, 5.0, 2.0, 6.5),
    ('WBC', NULL, 18, 65, 4.0, 9.0, 2.0, 20.0),
    ('PLT', NULL, 18, 65, 150, 400,  50, 800),
    ('GLU', NULL, 18, 65, 3.3, 5.5, 2.2, 15.0),
    ('CHOL',NULL, 18, 65, 3.0, 5.2, 1.5, 10.0),
    ('ALT', 'M',  18, 65, 0, 41, 0, 200),
    ('ALT', 'F',  18, 65, 0, 33, 0, 150),
    ('AST', 'M',  18, 65, 0, 40, 0, 200),
    ('AST', 'F',  18, 65, 0, 32, 0, 150),
    ('CREA','M',  18, 65, 62, 106, 30, 300),
    ('CREA','F',  18, 65, 44,  80, 20, 250),
    ('ESR', 'M',  18, 65, 0, 15, 0, 50),
    ('ESR', 'F',  18, 65, 0, 20, 0, 50)
) AS v(code, gender, age_from, age_to, min_value, max_value, critical_min, critical_max)
JOIN indicators i ON i.code = v.code;

INSERT INTO analysis_types (code, name, category_id)
SELECT 'OAK', 'Общий анализ крови', category_id
FROM analysis_categories WHERE name = 'Общий анализ крови';

INSERT INTO analysis_types (code, name, category_id)
SELECT 'BH', 'Биохимический анализ крови', category_id
FROM analysis_categories WHERE name = 'Биохимия крови';

INSERT INTO analysis_indicators (analysis_type_id, indicator_id)
SELECT a.analysis_type_id, i.indicator_id
FROM analysis_types a CROSS JOIN indicators i
WHERE a.code = 'OAK' AND i.code IN ('HGB','RBC','WBC','PLT','ESR');

INSERT INTO analysis_indicators (analysis_type_id, indicator_id)
SELECT a.analysis_type_id, i.indicator_id
FROM analysis_types a CROSS JOIN indicators i
WHERE a.code = 'BH' AND i.code IN ('GLU','CHOL','ALT','AST','CREA');

INSERT INTO referrals (referral_number, patient_id, doctor_id, status, created_at)
SELECT 'REF-2026-0001', p.patient_id, s.staff_id, 'completed', now() - interval '5 days'
FROM patients p, staff s
WHERE p.full_name = 'Смирнова Ольга Игоревна' AND s.full_name = 'Сидоров Иван Сергеевич';

INSERT INTO referrals (referral_number, patient_id, doctor_id, status, created_at)
SELECT 'REF-2026-0002', p.patient_id, s.staff_id, 'in_progress', now() - interval '2 days'
FROM patients p, staff s
WHERE p.full_name = 'Кузнецов Павел Андреевич' AND s.full_name = 'Сидоров Иван Сергеевич';

INSERT INTO referrals (referral_number, patient_id, doctor_id, status, created_at)
SELECT 'REF-2026-0003', p.patient_id, s.staff_id, 'registered', now() - interval '1 day'
FROM patients p, staff s
WHERE p.full_name = 'Васильева Елена Сергеевна' AND s.full_name = 'Козлова Мария Александровна';

INSERT INTO referrals (referral_number, patient_id, doctor_id, status, created_at)
SELECT 'REF-2026-0004', p.patient_id, s.staff_id, 'draft', now()
FROM patients p, staff s
WHERE p.full_name = 'Смирнова Ольга Игоревна' AND s.full_name = 'Козлова Мария Александровна';

INSERT INTO referral_analyses (referral_id, analysis_type_id)
SELECT r.referral_id, a.analysis_type_id FROM referrals r CROSS JOIN analysis_types a
WHERE r.referral_number = 'REF-2026-0001';

INSERT INTO referral_analyses (referral_id, analysis_type_id)
SELECT r.referral_id, a.analysis_type_id FROM referrals r JOIN analysis_types a ON a.code = 'OAK'
WHERE r.referral_number = 'REF-2026-0002';

INSERT INTO referral_analyses (referral_id, analysis_type_id)
SELECT r.referral_id, a.analysis_type_id FROM referrals r JOIN analysis_types a ON a.code = 'BH'
WHERE r.referral_number = 'REF-2026-0003';

INSERT INTO referral_analyses (referral_id, analysis_type_id)
SELECT r.referral_id, a.analysis_type_id FROM referrals r JOIN analysis_types a ON a.code = 'OAK'
WHERE r.referral_number = 'REF-2026-0004';

INSERT INTO samples (referral_id, sample_type, status, received_at, received_by, lab_id, barcode)
SELECT r.referral_id, 'Венозная кровь', 'completed', now() - interval '5 days', st.staff_id, l.lab_id, 'BC-001'
FROM referrals r JOIN staff st ON st.full_name = 'Петрова Анна Владимировна'
JOIN laboratories l ON l.name = 'Отделение гематологии' WHERE r.referral_number = 'REF-2026-0001';

INSERT INTO samples (referral_id, sample_type, status, received_at, received_by, lab_id, barcode)
SELECT r.referral_id, 'Венозная кровь', 'completed', now() - interval '5 days', st.staff_id, l.lab_id, 'BC-002'
FROM referrals r JOIN staff st ON st.full_name = 'Петрова Анна Владимировна'
JOIN laboratories l ON l.name = 'Отделение биохимии' WHERE r.referral_number = 'REF-2026-0001';

INSERT INTO samples (referral_id, sample_type, status, received_at, received_by, lab_id, barcode)
SELECT r.referral_id, 'Венозная кровь', 'in_analysis', now() - interval '2 days', st.staff_id, l.lab_id, 'BC-003'
FROM referrals r JOIN staff st ON st.full_name = 'Иванов Дмитрий Олегович'
JOIN laboratories l ON l.name = 'Отделение гематологии' WHERE r.referral_number = 'REF-2026-0002';

INSERT INTO samples (referral_id, sample_type, status, received_at, received_by, lab_id, barcode)
SELECT r.referral_id, 'Венозная кровь', 'received', now() - interval '1 day', st.staff_id, l.lab_id, 'BC-004'
FROM referrals r JOIN staff st ON st.full_name = 'Петрова Анна Владимировна'
JOIN laboratories l ON l.name = 'Отделение биохимии' WHERE r.referral_number = 'REF-2026-0003';

DO $$
DECLARE
    v_sample1 bigint; v_sample2 bigint; v_sample3 bigint;
    v_labtech1 bigint; v_labtech2 bigint; v_doctor1 bigint;
    v_hgb bigint; v_rbc bigint; v_wbc bigint; v_plt bigint; v_esr bigint;
    v_glu bigint; v_chol bigint; v_alt bigint; v_ast bigint; v_crea bigint;
BEGIN
    SELECT sample_id INTO v_sample1 FROM samples WHERE barcode = 'BC-001';
    SELECT sample_id INTO v_sample2 FROM samples WHERE barcode = 'BC-002';
    SELECT sample_id INTO v_sample3 FROM samples WHERE barcode = 'BC-003';
    SELECT staff_id INTO v_labtech1 FROM staff WHERE full_name = 'Петрова Анна Владимировна';
    SELECT staff_id INTO v_labtech2 FROM staff WHERE full_name = 'Иванов Дмитрий Олегович';
    SELECT staff_id INTO v_doctor1  FROM staff WHERE full_name = 'Сидоров Иван Сергеевич';
    SELECT indicator_id INTO v_hgb  FROM indicators WHERE code = 'HGB';
    SELECT indicator_id INTO v_rbc  FROM indicators WHERE code = 'RBC';
    SELECT indicator_id INTO v_wbc  FROM indicators WHERE code = 'WBC';
    SELECT indicator_id INTO v_plt  FROM indicators WHERE code = 'PLT';
    SELECT indicator_id INTO v_esr  FROM indicators WHERE code = 'ESR';
    SELECT indicator_id INTO v_glu  FROM indicators WHERE code = 'GLU';
    SELECT indicator_id INTO v_chol FROM indicators WHERE code = 'CHOL';
    SELECT indicator_id INTO v_alt  FROM indicators WHERE code = 'ALT';
    SELECT indicator_id INTO v_ast  FROM indicators WHERE code = 'AST';
    SELECT indicator_id INTO v_crea FROM indicators WHERE code = 'CREA';

    CALL submit_result(v_sample1, v_hgb, 125.0, v_labtech1);
    CALL submit_result(v_sample1, v_rbc, 4.2,   v_labtech1);
    CALL submit_result(v_sample1, v_wbc, 6.5,   v_labtech1);
    CALL submit_result(v_sample1, v_plt, 220,   v_labtech1);
    CALL submit_result(v_sample1, v_esr, 12,    v_labtech1);
    CALL submit_result(v_sample2, v_glu,  5.1, v_labtech1);
    CALL submit_result(v_sample2, v_chol, 6.8, v_labtech1);
    CALL submit_result(v_sample2, v_alt,  28,  v_labtech1);
    CALL submit_result(v_sample2, v_ast,  25,  v_labtech1);
    CALL submit_result(v_sample2, v_crea, 72,  v_labtech1);
    CALL submit_result(v_sample3, v_hgb, 148, v_labtech2);
    CALL submit_result(v_sample3, v_rbc, 4.8, v_labtech2);
    CALL submit_result(v_sample3, v_wbc, 7.2, v_labtech2);

    UPDATE results SET status = 'verified', verified_by = v_doctor1, verified_at = now()
    WHERE flag IN ('low', 'high', 'critical');
END $$;

SELECT 'users' AS t, count(*) FROM users
UNION ALL SELECT 'patients', count(*) FROM patients
UNION ALL SELECT 'staff', count(*) FROM staff
UNION ALL SELECT 'indicators', count(*) FROM indicators
UNION ALL SELECT 'results', count(*) FROM results
UNION ALL SELECT 'audit_log', count(*) FROM audit_log
ORDER BY 1;
