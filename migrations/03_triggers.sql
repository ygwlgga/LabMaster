-- ============================================================
-- LabMaster — триггеры (исправленная версия аудита)
-- ============================================================

-- 1. Запрет изменения верифицированных / выданных результатов
CREATE OR REPLACE FUNCTION prevent_result_change()
RETURNS trigger
LANGUAGE plpgsql
AS $$
BEGIN
    IF OLD.status IN ('verified', 'released') THEN
        IF NEW.value_numeric IS DISTINCT FROM OLD.value_numeric
           OR NEW.value_text  IS DISTINCT FROM OLD.value_text
           OR NEW.flag        IS DISTINCT FROM OLD.flag
           OR NEW.indicator_id IS DISTINCT FROM OLD.indicator_id THEN
            RAISE EXCEPTION 'Нельзя изменять значение/флаг результата в статусе %', OLD.status;
        END IF;
    END IF;
    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_prevent_result_change ON results;
CREATE TRIGGER trg_prevent_result_change
BEFORE UPDATE ON results
FOR EACH ROW
EXECUTE FUNCTION prevent_result_change();

-- 2. Универсальный аудит через jsonb (без обращения к несуществующим полям)
CREATE OR REPLACE FUNCTION audit_trigger_func()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'pg_catalog', 'public'
AS $$
DECLARE
    v_old  jsonb;
    v_new  jsonb;
    v_id   text;
    v_user bigint;
    v_row  jsonb;
BEGIN
    BEGIN
        v_user := NULLIF(
            current_setting('app.current_user_id', true), ''
        )::bigint;
    EXCEPTION WHEN OTHERS THEN
        v_user := NULL;
    END;

    IF TG_OP = 'DELETE' THEN
        v_old := to_jsonb(OLD);
        v_new := NULL;
        v_row := v_old;
    ELSIF TG_OP = 'UPDATE' THEN
        v_old := to_jsonb(OLD);
        v_new := to_jsonb(NEW);
        v_row := v_new;
    ELSE
        v_old := NULL;
        v_new := to_jsonb(NEW);
        v_row := v_new;
    END IF;

    v_id := COALESCE(
        v_row->>'result_id',
        v_row->>'referral_id',
        v_row->>'sample_id',
        v_row->>'indicator_id',
        v_row->>'norm_id',
        v_row->>'lab_id',
        v_row->>'user_id',
        v_row->>'patient_id',
        v_row->>'staff_id',
        v_row->>'audit_id',
        v_row->>'category_id',
        v_row->>'analysis_type_id',
        'unknown'
    );

    INSERT INTO audit_log (
        table_name, record_id, action,
        old_values, new_values, changed_by, changed_at
    )
    VALUES (
        TG_TABLE_NAME, v_id, TG_OP,
        v_old, v_new, v_user, now()
    );

    IF TG_OP = 'DELETE' THEN
        RETURN OLD;
    ELSE
        RETURN NEW;
    END IF;
END;
$$;

DROP TRIGGER IF EXISTS trg_audit_results ON results;
DROP TRIGGER IF EXISTS trg_audit_indicators ON indicators;
DROP TRIGGER IF EXISTS trg_audit_norm_ranges ON norm_ranges;
DROP TRIGGER IF EXISTS trg_audit_referrals ON referrals;

CREATE TRIGGER trg_audit_results
AFTER INSERT OR UPDATE OR DELETE ON results
FOR EACH ROW EXECUTE FUNCTION audit_trigger_func();

CREATE TRIGGER trg_audit_indicators
AFTER INSERT OR UPDATE OR DELETE ON indicators
FOR EACH ROW EXECUTE FUNCTION audit_trigger_func();

CREATE TRIGGER trg_audit_norm_ranges
AFTER INSERT OR UPDATE OR DELETE ON norm_ranges
FOR EACH ROW EXECUTE FUNCTION audit_trigger_func();

CREATE TRIGGER trg_audit_referrals
AFTER INSERT OR UPDATE OR DELETE ON referrals
FOR EACH ROW EXECUTE FUNCTION audit_trigger_func();

-- 3. Защита иерархии лабораторий
CREATE OR REPLACE FUNCTION check_lab_hierarchy()
RETURNS trigger
LANGUAGE plpgsql
AS $$
DECLARE
    v_parent bigint;
    v_depth  int := 0;
BEGIN
    IF NEW.parent_lab_id IS NULL THEN
        RETURN NEW;
    END IF;

    IF NEW.parent_lab_id = NEW.lab_id THEN
        RAISE EXCEPTION 'Лаборатория не может быть родителем самой себя';
    END IF;

    v_parent := NEW.parent_lab_id;
    WHILE v_parent IS NOT NULL AND v_depth < 20 LOOP
        IF v_parent = NEW.lab_id THEN
            RAISE EXCEPTION 'Обнаружен цикл в иерархии лабораторий';
        END IF;
        SELECT parent_lab_id INTO v_parent
        FROM laboratories WHERE lab_id = v_parent;
        v_depth := v_depth + 1;
    END LOOP;

    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_lab_hierarchy ON laboratories;
CREATE TRIGGER trg_lab_hierarchy
BEFORE INSERT OR UPDATE ON laboratories
FOR EACH ROW
EXECUTE FUNCTION check_lab_hierarchy();
