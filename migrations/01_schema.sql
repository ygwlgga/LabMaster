-- ============================================================
-- LabMaster — схема базы данных
-- Система учёта ведения журналов медицинских анализов
-- PostgreSQL 14+
-- ============================================================

-- Расширения (при необходимости)
-- CREATE EXTENSION IF NOT EXISTS "uuid-ossp";

-- ------------------------------------------------------------
-- 1. Пользователи и роли
-- ------------------------------------------------------------
CREATE TABLE users (
    user_id        bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    login          varchar(100) NOT NULL UNIQUE,
    password_hash  varchar(255) NOT NULL,
    role           varchar(20)  NOT NULL
                   CHECK (role IN ('patient','lab_technician','doctor','admin')),
    status         varchar(10)  NOT NULL DEFAULT 'active'
                   CHECK (status IN ('active','blocked')),
    created_at     timestamptz  NOT NULL DEFAULT now()
);

CREATE TABLE patients (
    patient_id     bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    user_id        bigint UNIQUE REFERENCES users(user_id) ON DELETE SET NULL,
    full_name      varchar(150) NOT NULL,
    gender         char(1)      NOT NULL CHECK (gender IN ('M','F')),
    birth_date     date         NOT NULL,
    phone          varchar(20),
    email          varchar(255),
    created_at     timestamptz  NOT NULL DEFAULT now()
);

CREATE TABLE staff (
    staff_id       bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    user_id        bigint UNIQUE REFERENCES users(user_id) ON DELETE SET NULL,
    full_name      varchar(150) NOT NULL,
    position       varchar(100),
    is_senior      boolean      NOT NULL DEFAULT false
);

-- ------------------------------------------------------------
-- 2. Лаборатории (иерархия)
-- ------------------------------------------------------------
CREATE TABLE laboratories (
    lab_id         bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    parent_lab_id  bigint REFERENCES laboratories(lab_id) ON DELETE RESTRICT,
    name           varchar(150) NOT NULL,
    lab_type       varchar(50),
    is_active      boolean      NOT NULL DEFAULT true
);

-- Связь staff ↔ laboratories (M:N)
CREATE TABLE staff_laboratories (
    staff_id       bigint NOT NULL REFERENCES staff(staff_id) ON DELETE CASCADE,
    lab_id         bigint NOT NULL REFERENCES laboratories(lab_id) ON DELETE CASCADE,
    PRIMARY KEY (staff_id, lab_id)
);

-- ------------------------------------------------------------
-- 3. Справочники показателей и норм
-- ------------------------------------------------------------
CREATE TABLE analysis_categories (
    category_id    bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    parent_id      bigint REFERENCES analysis_categories(category_id) ON DELETE RESTRICT,
    name           varchar(150) NOT NULL,
    description    text
);

CREATE TABLE indicators (
    indicator_id   bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    code           varchar(30)  NOT NULL UNIQUE,
    name           varchar(150) NOT NULL,
    unit           varchar(30),
    value_type     varchar(10)  NOT NULL
                   CHECK (value_type IN ('numeric','text','boolean')),
    description    text
);

CREATE TABLE norm_ranges (
    norm_id        bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    indicator_id   bigint NOT NULL REFERENCES indicators(indicator_id) ON DELETE CASCADE,
    gender         char(1) CHECK (gender IN ('M','F') OR gender IS NULL),
    age_from       smallint,
    age_to         smallint,
    min_value      numeric(12,4),
    max_value      numeric(12,4),
    critical_min   numeric(12,4),
    critical_max   numeric(12,4),
    CONSTRAINT chk_age CHECK (age_from IS NULL OR age_to IS NULL OR age_from <= age_to)
);

CREATE TABLE analysis_types (
    analysis_type_id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    code             varchar(30)  NOT NULL UNIQUE,
    name             varchar(150) NOT NULL,
    category_id      bigint REFERENCES analysis_categories(category_id),
    description      text
);

-- Связь analysis_types ↔ indicators (M:N)
CREATE TABLE analysis_indicators (
    analysis_type_id bigint NOT NULL REFERENCES analysis_types(analysis_type_id) ON DELETE CASCADE,
    indicator_id     bigint NOT NULL REFERENCES indicators(indicator_id) ON DELETE CASCADE,
    PRIMARY KEY (analysis_type_id, indicator_id)
);

-- ------------------------------------------------------------
-- 4. Направления, образцы, результаты
-- ------------------------------------------------------------
CREATE TABLE referrals (
    referral_id      bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    referral_number  varchar(50)  NOT NULL UNIQUE,
    patient_id       bigint NOT NULL REFERENCES patients(patient_id) ON DELETE RESTRICT,
    doctor_id        bigint NOT NULL REFERENCES staff(staff_id) ON DELETE RESTRICT,
    status           varchar(20)  NOT NULL DEFAULT 'draft'
                     CHECK (status IN ('draft','registered','in_progress','completed','cancelled')),
    created_at       timestamptz  NOT NULL DEFAULT now(),
    notes            text
);

-- Связь referral ↔ analysis_types (M:N)
CREATE TABLE referral_analyses (
    referral_id      bigint NOT NULL REFERENCES referrals(referral_id) ON DELETE CASCADE,
    analysis_type_id bigint NOT NULL REFERENCES analysis_types(analysis_type_id) ON DELETE RESTRICT,
    PRIMARY KEY (referral_id, analysis_type_id)
);

CREATE TABLE samples (
    sample_id        bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    referral_id      bigint NOT NULL REFERENCES referrals(referral_id) ON DELETE RESTRICT,
    sample_type      varchar(50),
    status           varchar(20)  NOT NULL DEFAULT 'registered'
                     CHECK (status IN ('registered','received','in_analysis','completed','rejected')),
    received_at      timestamptz,
    received_by      bigint REFERENCES staff(staff_id),
    lab_id           bigint REFERENCES laboratories(lab_id),
    barcode          varchar(50) UNIQUE
);

CREATE TABLE results (
    result_id        bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    sample_id        bigint REFERENCES samples(sample_id) ON DELETE RESTRICT,
    referral_id      bigint REFERENCES referrals(referral_id) ON DELETE RESTRICT,
    indicator_id     bigint NOT NULL REFERENCES indicators(indicator_id) ON DELETE RESTRICT,
    value_numeric    numeric(12,4),
    value_text       varchar(255),
    status           varchar(20)  NOT NULL DEFAULT 'draft'
                     CHECK (status IN ('draft','entered','verified','released','recalled')),
    flag             varchar(10)  CHECK (flag IN ('normal','low','high','critical')),
    entered_by       bigint REFERENCES staff(staff_id),
    verified_by      bigint REFERENCES staff(staff_id),
    entered_at       timestamptz,
    verified_at      timestamptz
);

-- ------------------------------------------------------------
-- 5. Журнал аудита
-- ------------------------------------------------------------
CREATE TABLE audit_log (
    audit_id         bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    table_name       varchar(63)  NOT NULL,
    record_id        varchar(64)  NOT NULL,
    action           varchar(6)   NOT NULL CHECK (action IN ('INSERT','UPDATE','DELETE')),
    old_values       jsonb,
    new_values       jsonb,
    changed_by       bigint REFERENCES users(user_id),
    changed_at       timestamptz  NOT NULL DEFAULT now()
);

-- ------------------------------------------------------------
-- 6. Индексы
-- ------------------------------------------------------------
CREATE INDEX idx_patients_user ON patients(user_id);
CREATE INDEX idx_staff_user ON staff(user_id);
CREATE INDEX idx_laboratories_parent ON laboratories(parent_lab_id);
CREATE INDEX idx_norm_ranges_indicator ON norm_ranges(indicator_id);
CREATE INDEX idx_referrals_patient ON referrals(patient_id);
CREATE INDEX idx_referrals_doctor ON referrals(doctor_id);
CREATE INDEX idx_referrals_status ON referrals(status);
CREATE INDEX idx_samples_referral ON samples(referral_id);
CREATE INDEX idx_samples_lab_status ON samples(lab_id, status);
CREATE INDEX idx_samples_status ON samples(status);
CREATE INDEX idx_results_sample ON results(sample_id);
CREATE INDEX idx_results_referral ON results(referral_id);
CREATE INDEX idx_results_indicator ON results(indicator_id);
CREATE INDEX idx_results_status ON results(status);
CREATE INDEX idx_results_flag ON results(flag) WHERE flag IS DISTINCT FROM 'normal';
CREATE INDEX idx_audit_table_time ON audit_log(table_name, changed_at DESC);
CREATE INDEX idx_audit_record ON audit_log(table_name, record_id);

COMMENT ON TABLE users IS 'Учётные записи и роли';
COMMENT ON TABLE patients IS 'Пациенты (минимум ПДн)';
COMMENT ON TABLE staff IS 'Сотрудники лаборатории / врачи';
COMMENT ON TABLE laboratories IS 'Лаборатории (иерархия)';
COMMENT ON TABLE indicators IS 'Справочник показателей';
COMMENT ON TABLE norm_ranges IS 'Референсные интервалы с учётом пола и возраста';
COMMENT ON TABLE referrals IS 'Направления на исследования';
COMMENT ON TABLE samples IS 'Образцы биоматериала';
COMMENT ON TABLE results IS 'Результаты анализов';
COMMENT ON TABLE audit_log IS 'Журнал аудита изменений';
