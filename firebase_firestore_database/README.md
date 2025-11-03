# PostgreSQL Database - Real-time Attendance System

This container provides a PostgreSQL schema that mirrors the conceptual Firestore collections used by the app. It includes an initial migration that creates all required tables, indexes, and seeds demo data for quick end-to-end testing.

What gets created
- users: teacher, student, admin profiles
- courses: course definitions owned by a teacher
- enrollments: course-to-student mapping
- sessions: class sessions (by date/time) for a course
- attendance: per-student attendance for a given session
- events (optional): an append-only log for real-time events

How to start locally in this environment
- Run the startup script:
  ./startup.sh

This will:
- Start PostgreSQL (if not already running) on port 5000
- Create database myapp and user appuser
- Apply migrations from migrations/*.sql
- Seed demo data
- Save connection helper to db_connection.txt
- Write db_visualizer/postgres.env for the simple Node DB viewer

Connection details (also see db_connection.txt)
- psql postgresql://appuser:dbuser123@localhost:5000/myapp

Environment variables exposed for other containers
- POSTGRES_URL: postgresql://localhost:5000/myapp
- POSTGRES_USER: appuser
- POSTGRES_PASSWORD: dbuser123
- POSTGRES_DB: myapp
- POSTGRES_PORT: 5000

Schema outline
- users(id, uid, email, full_name, role, created_at, updated_at)
- courses(id, course_code, title, description, teacher_id, created_at, updated_at)
- enrollments(id, course_id, student_id, enrolled_at)
- sessions(id, course_id, session_date, start_time, end_time, topic, created_at)
- attendance(id, session_id, student_id, status, marked_at, marked_by, notes)
- events(id, event_type, payload, created_at)

Indices
- users(role), courses(teacher_id),
- enrollments(student_id), enrollments(course_id),
- sessions(course_id, session_date),
- attendance(session_id), attendance(student_id),
- events(event_type, created_at desc)

Seed data
- Teachers: Alice Teacher, Bob Teacher
- Admin: Admin User
- Students: Sam, Sara, Li
- Courses: CS101, MATH201 (owned by Alice)
- Enrollments: 3 students in CS101, 2 in MATH201
- Sessions: Recent days for both courses
- Attendance: Mixed statuses for today, present for prior CS101 sessions

Using with the backend
- The backend should rely on environment variables (do not hardcode):
  - POSTGRES_URL, POSTGRES_USER, POSTGRES_PASSWORD, POSTGRES_DB, POSTGRES_PORT
- In this workspace, these are saved to db_visualizer/postgres.env after startup for convenience.

Troubleshooting
- If a migration fails, post_process_status.lock is written with FAILURE.
- Re-run ./startup.sh to retry.
- To inspect tables quickly, you can use the included DB viewer:
  - cd db_visualizer
  - source postgres.env
  - npm install
  - npm start
  - Open http://localhost:3000 and select postgres
