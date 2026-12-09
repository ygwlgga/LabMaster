# LabMaster — Система учёта ведения журналов медицинских анализов

Реляционная база данных PostgreSQL для курсовой работы.

## Структура проекта

```
labmaster/
├── migrations/
│   ├── 01_schema.sql              # Таблицы + индексы
│   ├── 02_functions_procedures.sql # Функции и процедуры
│   ├── 03_triggers.sql            # Триггеры
│   └── 04_views_rls.sql           # Представления + RLS
├── seed/
│   └── 01_seed_data.sql           # Тестовые данные
├── queries/
│   └── 01_useful_queries.sql      # Полезные запросы для демо
└── README.md
```

## Требования

- PostgreSQL 14+ (рекомендуется 16)
- pgAdmin 4 (или DBeaver / psql)

## Установка через pgAdmin (пошагово)

### 1. Создать базу данных

1. Открой **pgAdmin**.
2. Подключись к серверу PostgreSQL.
3. ПКМ по **Databases** → **Create** → **Database**.
4. Имя: `labmaster`
5. Owner: `postgres` (или свой пользователь)
6. Save.

### 2. Выполнить скрипты по порядку

Открой **Query Tool** для базы `labmaster` и выполняй файлы **строго по порядку**:

| № | Файл | Что делает |
|---|------|------------|
| 1 | `migrations/01_schema.sql` | Создаёт все таблицы и индексы |
| 2 | `migrations/02_functions_procedures.sql` | Функции и процедуры |
| 3 | `migrations/03_triggers.sql` | Триггеры |
| 4 | `migrations/04_views_rls.sql` | Представления и RLS |
| 5 | `seed/01_seed_data.sql` | Тестовые данные |

**Как выполнить файл в pgAdmin:**
1. Query Tool → Open File (иконка папки)
2. Выбери `.sql` файл
3. Нажми **Execute** (F5)
4. Убедись, что внизу нет ошибок

### 3. Проверка

```sql
-- Список таблиц
SELECT table_name FROM information_schema.tables
WHERE table_schema = 'public' ORDER BY 1;

-- Количество записей
SELECT 'users' AS t, count(*) FROM users
UNION ALL SELECT 'patients', count(*) FROM patients
UNION ALL SELECT 'results', count(*) FROM results
UNION ALL SELECT 'audit_log', count(*) FROM audit_log;

-- Результаты с нормами
SELECT patient_name, indicator_code, value_numeric, flag, status
FROM v_results_with_norms
ORDER BY patient_name;
```

## Основные объекты

### Таблицы (14+)
`users`, `patients`, `staff`, `laboratories`, `staff_laboratories`,
`analysis_categories`, `indicators`, `norm_ranges`, `analysis_types`,
`analysis_indicators`, `referrals`, `referral_analyses`, `samples`,
`results`, `audit_log`

### Процедуры / функции
- `get_norm_range(indicator_id, gender, age)` — норма по полу и возрасту
- `submit_result(...)` — ввод результата + автопроверка норм
- `verify_result(result_id, staff_id)` — верификация врачом
- `change_status(entity, id, new_status)` — смена статуса
- `set_session_context(user_id, role)` — контекст для RLS

### Триггеры
- `trg_prevent_result_change` — нельзя менять verified/released
- `trg_audit_*` — запись в audit_log
- `trg_lab_hierarchy` — защита от циклов в иерархии лабораторий

### Представления
- `v_results_with_norms`
- `v_lab_workload`
- `v_patient_referrals`

## Примеры работы

```sql
-- 1. Ввод результата (лаборант staff_id = 4, образец 3, гемоглобин)
CALL submit_result(3, 1, 95.0, 4);

-- 2. Смотрим, какой флаг поставился
SELECT result_id, value_numeric, flag, status
FROM results ORDER BY result_id DESC LIMIT 5;

-- 3. Верификация врачом (staff_id = 2)
CALL verify_result(12, 2);  -- подставь актуальный result_id

-- 4. Выдача результата
CALL change_status('result', 12, 'released');

-- 5. Попытка изменить verified-результат (должна упасть с ошибкой)
UPDATE results SET value_numeric = 200 WHERE result_id = 1;
```

## Демонстрация на защите

1. Показать схему таблиц (pgAdmin → Schema → Tables).
2. Выполнить запросы из `queries/01_useful_queries.sql`.
3. Вызвать `submit_result` с критическим значением → показать флаг `critical`.
4. Показать `verify_result` и запрет изменения после верификации.
5. Показать `audit_log` — что записалось.
6. Показать представление `v_results_with_norms`.

## Возможные проблемы

| Проблема | Решение |
|----------|---------|
| `EXECUTE FUNCTION` не работает | В PostgreSQL < 14 используй `EXECUTE PROCEDURE` |
| Ошибка кодировки | Убедись, что файл в UTF-8 |
| RLS блокирует запросы | Выполни `SELECT set_session_context(1, 'admin');` |
| Нет прав | Подключайся под суперпользователем (postgres) |

## Соответствие курсовой

- ≥ 10 сущностей, 3+ M:N, 2 иерархии
- Аудит, статусы, роли, RLS
- Нормы по полу/возрасту
- Процедуры, триггеры, представления
- Готово к наполнению 100k+ строк генератором

## Генерация тестовых данных

Для массового наполнения базы данных используется SQL-генератор:

`seed/02_generate_test_data.sql`

Генератор создаёт связанные записи в следующих таблицах:

| Таблица | Количество записей за один запуск |
|---|---:|
| patients | 10 000 |
| referrals | 10 000 |
| referral_analyses | 20 000 |
| samples | 20 000 |
| results | 100 000 |

Для генерации используются существующие справочники:
- пользователи и сотрудники;
- лаборатории;
- виды анализов;
- показатели анализов;
- референсные диапазоны.

Для каждого пациента создаются направление, два образца и результаты по десяти показателям. Значения результатов рассчитываются на основе референсных диапазонов с учётом пола и возраста пациента.

Генератор использует уникальный идентификатор партии, поэтому повторный запуск не конфликтует с ранее созданными номерами направлений и штрихкодами.

**Важно:** повторный запуск создаёт новую партию данных, а не заменяет предыдущую. Перед запуском следует убедиться, что в базе достаточно свободного места.

### Запуск генератора

Запуск выполняется от имени пользователя PostgreSQL с необходимыми правами:

```powershell
& "C:\Program Files\PostgreSQL\19\bin\psql.exe" -U postgres -d labmaster -v ON_ERROR_STOP=1 -P pager=off -f "seed/02_generate_test_data.sql"
```

В скрипте можно изменить количество создаваемых пациентов, изменив параметр `patient_count`.

### Проверка генерации

После выполнения можно проверить количество записей:

```sql
SELECT 'patients' AS table_name, COUNT(*) FROM patients
UNION ALL
SELECT 'referrals', COUNT(*) FROM referrals
UNION ALL
SELECT 'samples', COUNT(*) FROM samples
UNION ALL
SELECT 'results', COUNT(*) FROM results;
```

Генератор проверен на отдельной тестовой копии базы данных. За один запуск успешно созданы 10 000 пациентов, 10 000 направлений, 20 000 образцов и 100 000 результатов.
