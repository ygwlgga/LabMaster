
import getpass
import psycopg


def connect_to_database():
    print("=== LabMaster CLI ===")
    print("Подключение к PostgreSQL\n")

    db_user = input("Пользователь PostgreSQL: ")
    db_password = getpass.getpass("Пароль PostgreSQL: ")

    try:
        connection = psycopg.connect(
            host="localhost",
            port=5432,
            dbname="labmaster",
            user=db_user,
            password=db_password
        )

        print("\nПодключение успешно!")
        return connection

    except psycopg.Error as error:
        print("\nОшибка подключения:", error)
        return None


def show_menu():
    print("\n" + "=" * 45)
    print("              LabMaster CLI")
    print("=" * 45)
    print("1. Просмотреть пациентов")
    print("2. Просмотреть направления")
    print("3. Просмотреть образцы")
    print("4. Просмотреть результаты анализов")
    print("0. Выход")
    print("=" * 45)


def display_table(cursor, rows):
    if not rows:
        print("\nЗаписей не найдено.")
        return

    columns = [description.name for description in cursor.description]

    table_rows = [
        [str(value) if value is not None else "NULL" for value in row]
        for row in rows
    ]

    widths = [
        max(
            len(columns[i]),
            max(len(row[i]) for row in table_rows)
        )
        for i in range(len(columns))
    ]

    print()
    print(" | ".join(
        columns[i].ljust(widths[i])
        for i in range(len(columns))
    ))

    print("-+-".join("-" * width for width in widths))

    for row in table_rows:
        print(" | ".join(
            row[i].ljust(widths[i])
            for i in range(len(columns))
        ))

    print(f"\nВсего выведено записей: {len(rows)}")


def main():
    connection = connect_to_database()

    if connection is None:
        return

    queries = {
        "1": """
            SELECT patient_id, full_name, gender, birth_date
            FROM patients
            ORDER BY patient_id
            LIMIT 10;
        """,

        "2": """
            SELECT referral_id, patient_id, status
            FROM referrals
            ORDER BY referral_id
            LIMIT 10;
        """,

        "3": """
            SELECT sample_id, referral_id, lab_id, status
            FROM samples
            ORDER BY sample_id
            LIMIT 10;
        """,

        "4": """
            SELECT result_id, referral_id, value_numeric, status
            FROM results
            ORDER BY result_id
            LIMIT 10;
        """
    }

    try:
        while True:
            show_menu()
            choice = input("\nВыберите действие: ")

            if choice == "0":
                print("\nЗавершение работы LabMaster CLI.")
                break

            if choice not in queries:
                print("\nНеверный пункт меню. Попробуйте снова.")
                continue

            try:
                with connection.cursor() as cursor:
                    cursor.execute(queries[choice])
                    rows = cursor.fetchall()
                    display_table(cursor, rows)

            except psycopg.Error as error:
                print("\nОшибка выполнения запроса:", error)

    finally:
        connection.close()
        print("Соединение с PostgreSQL закрыто.")


if __name__ == "__main__":
    main()
