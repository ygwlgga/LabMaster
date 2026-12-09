-- ============================================================
-- LabMaster — функции и процедуры
-- ============================================================

-- ------------------------------------------------------------
-- 1. Получение применимого диапазона норм
-- ------------------------------------------------------------

CREATE OR REPLACE FUNCTION get_norm_range(
    p_indicator_id bigint,
    p_gender       char(1),
    p_age          int
)
RETURNS TABLE (
    min_value    numeric,
    max_value    numeric,
    critical_min numeric,
    critical_max numeric
)
LANGUAGE plpgsql
STABLE
AS $$
BEGIN
    RETURN QUERY
    SELECT
        nr.min_value,
        nr.max_value,
        nr.critical_min,
        nr.critical_max
    FROM norm_ranges nr
    WHERE nr.indicator_id = p_indicator_id
      AND (nr.gender = p_gender OR nr.gender IS NULL)
      AND (nr.age_from IS NULL OR nr.age_from <= p_age)
      AND (nr.age_to IS NULL OR nr.age_to >= p_age)
    ORDER BY
        CASE WHEN nr.gender = p_gender THEN 0 ELSE 1 END,
        CASE
            WHEN nr.age_from IS NOT NULL AND nr.age_to IS NOT NULL THEN 0
            WHEN nr.age_from IS NOT NULL OR nr.age_to IS NOT NULL THEN 1
            ELSE 2
        END,
        CASE
            WHEN nr.age_from IS NOT NULL AND nr.age_to IS NOT NULL
            THEN nr.age_to - nr.age_from
            ELSE 32767
        END,
        nr.age_from DESC NULLS LAST
    LIMIT 1;
END;
$$;


COMMENT ON FUNCTION get_norm_range IS 'Возвращает референсный интервал показателя с учётом пола и возраста';

-- ------------------------------------------------------------
-- 2. Ввод результата + автоматическая проверка норм
-- ------------------------------------------------------------
CREATE OR REPLACE PROCEDURE submit_result(
    p_sample_id      bigint,
    p_indicator_id   bigint,
    p_value_numeric  numeric,
    p_entered_by     bigint,
    p_value_text     varchar DEFAULT NULL
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_gender       char(1);
    v_age          int;
    v_referral_id  bigint;
    v_flag         varchar(10) := 'normal';
    v_norm         RECORD;
    v_value_type   varchar(10);
    v_result_id    bigint;
BEGIN
    -- Данные пациента и направления
    SELECT p.gender,
           EXTRACT(YEAR FROM age(current_date, p.birth_date))::int,
           s.referral_id
    INTO v_gender, v_age, v_referral_id
    FROM samples s
    JOIN referrals r ON r.referral_id = s.referral_id
    JOIN patients p ON p.patient_id = r.patient_id
    WHERE s.sample_id = p_sample_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Образец % не найден или нет связанного пациента', p_sample_id;
    END IF;

    -- Тип показателя
    SELECT value_type INTO v_value_type
    FROM indicators
    WHERE indicator_id = p_indicator_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Показатель % не найден', p_indicator_id;
    END IF;

    -- Проверка норм только для numeric
    IF v_value_type = 'numeric' AND p_value_numeric IS NOT NULL THEN
        SELECT * INTO v_norm
        FROM get_norm_range(p_indicator_id, v_gender, v_age);

        IF FOUND AND v_norm IS NOT NULL THEN
            IF v_norm.critical_min IS NOT NULL AND p_value_numeric < v_norm.critical_min THEN
                v_flag := 'critical';
            ELSIF v_norm.critical_max IS NOT NULL AND p_value_numeric > v_norm.critical_max THEN
                v_flag := 'critical';
            ELSIF v_norm.min_value IS NOT NULL AND p_value_numeric < v_norm.min_value THEN
                v_flag := 'low';
            ELSIF v_norm.max_value IS NOT NULL AND p_value_numeric > v_norm.max_value THEN
                v_flag := 'high';
            ELSE
                v_flag := 'normal';
            END IF;
        END IF;
    END IF;

    INSERT INTO results (
        sample_id, referral_id, indicator_id,
        value_numeric, value_text,
        status, flag, entered_by, entered_at
    ) VALUES (
        p_sample_id, v_referral_id, p_indicator_id,
        p_value_numeric, p_value_text,
        'entered', v_flag, p_entered_by, now()
    )
    RETURNING result_id INTO v_result_id;

    -- Аудит пишется триггером
END;
$$;

COMMENT ON PROCEDURE submit_result IS 'Ввод результата с автопроверкой норм и установкой флага';

-- ------------------------------------------------------------
-- 3. Верификация результата (только врач / admin)
-- ------------------------------------------------------------

CREATE OR REPLACE PROCEDURE verify_result(
    p_result_id    bigint,
    p_verified_by  bigint
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_role   varchar(20);
    v_status varchar(20);
BEGIN
    SELECT u.role INTO v_role
    FROM staff s
    JOIN users u ON u.user_id = s.user_id
    WHERE s.staff_id = p_verified_by;

    IF v_role IS NULL OR v_role NOT IN ('doctor', 'admin') THEN
        RAISE EXCEPTION 'Только врач или администратор может верифицировать результат';
    END IF;

    SELECT status INTO v_status
    FROM results
    WHERE result_id = p_result_id
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Результат % не найден', p_result_id;
    END IF;

    IF v_status <> 'entered' THEN
        RAISE EXCEPTION
            'Можно верифицировать только результат в статусе entered (сейчас: %)',
            v_status;
    END IF;

    UPDATE results
    SET status = 'verified',
        verified_by = p_verified_by,
        verified_at = now()
    WHERE result_id = p_result_id;
END;
$$;

COMMENT ON PROCEDURE verify_result IS
    'Верификация результата врачом';

COMMENT ON PROCEDURE verify_result IS 'Верификация результата врачом';

-- ------------------------------------------------------------
-- 4. Контролируемое изменение статуса
-- ------------------------------------------------------------

CREATE OR REPLACE PROCEDURE change_status(
    p_entity     varchar,
    p_id         bigint,
    p_new_status varchar,
    p_user_id    bigint DEFAULT NULL
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_old_status varchar(20);
BEGIN
    IF p_entity = 'result' THEN
        SELECT status INTO v_old_status
        FROM results
        WHERE result_id = p_id;

        IF v_old_status IS NULL THEN
            RAISE EXCEPTION 'Результат % не найден', p_id;
        END IF;

        -- Базовые допустимые переходы
        IF v_old_status = 'verified' AND p_new_status = 'released' THEN
            NULL;
        ELSIF v_old_status = 'released' AND p_new_status = 'recalled' THEN
            NULL;
        ELSIF v_old_status = 'entered' AND p_new_status = 'verified' THEN
            RAISE EXCEPTION 'Для перехода entered → verified используйте процедуру verify_result';
        ELSIF v_old_status IN ('verified', 'released')
              AND p_new_status IN ('draft', 'entered') THEN
            RAISE EXCEPTION 'Нельзя вернуть результат из статуса % в %',
                v_old_status, p_new_status;
        END IF;

        UPDATE results
        SET status = p_new_status
        WHERE result_id = p_id;

    ELSIF p_entity = 'sample' THEN
        UPDATE samples
        SET status = p_new_status
        WHERE sample_id = p_id;

        IF NOT FOUND THEN
            RAISE EXCEPTION 'Образец % не найден', p_id;
        END IF;

    ELSIF p_entity = 'referral' THEN
        UPDATE referrals
        SET status = p_new_status
        WHERE referral_id = p_id;

        IF NOT FOUND THEN
            RAISE EXCEPTION 'Направление % не найдено', p_id;
        END IF;

    ELSE
        RAISE EXCEPTION 'Неизвестная сущность: %. Допустимо: referral, sample, result', p_entity;
    END IF;
END;
$$;


COMMENT ON PROCEDURE change_status IS 'Контролируемое изменение статуса сущности';
