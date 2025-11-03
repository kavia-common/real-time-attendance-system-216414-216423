-- 001_init.sql
-- Relational schema to emulate Firestore collections for a real-time attendance system
-- Tables: users, courses, enrollments, sessions, attendance, events (optional)
-- Includes indexes and seed demo data.

-- Enable UUID support if available; fallback uses SERIAL ids but we keep simple INT for this setup.

-- Drop tables in dependency order for idempotency during development
DO $$
BEGIN
    IF EXISTS (SELECT FROM information_schema.tables WHERE table_name = 'attendance') THEN
        EXECUTE 'DROP TABLE IF EXISTS attendance CASCADE';
    END IF;
    IF EXISTS (SELECT FROM information_schema.tables WHERE table_name = 'sessions') THEN
        EXECUTE 'DROP TABLE IF EXISTS sessions CASCADE';
    END IF;
    IF EXISTS (SELECT FROM information_schema.tables WHERE table_name = 'enrollments') THEN
        EXECUTE 'DROP TABLE IF EXISTS enrollments CASCADE';
    END IF;
    IF EXISTS (SELECT FROM information_schema.tables WHERE table_name = 'courses') THEN
        EXECUTE 'DROP TABLE IF EXISTS courses CASCADE';
    END IF;
    IF EXISTS (SELECT FROM information_schema.tables WHERE table_name = 'users') THEN
        EXECUTE 'DROP TABLE IF EXISTS users CASCADE';
    END IF;
    IF EXISTS (SELECT FROM information_schema.tables WHERE table_name = 'events') THEN
        EXECUTE 'DROP TABLE IF EXISTS events CASCADE';
    END IF;
END $$;

-- Users emulate a "users" collection (roles: student, teacher, admin)
CREATE TABLE users (
    id              SERIAL PRIMARY KEY,
    uid             VARCHAR(64) UNIQUE NOT NULL, -- external auth uid if needed
    email           VARCHAR(255) UNIQUE NOT NULL,
    full_name       VARCHAR(255) NOT NULL,
    role            VARCHAR(16) NOT NULL CHECK (role IN ('student','teacher','admin')),
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- Courses emulate a "courses" collection
CREATE TABLE courses (
    id              SERIAL PRIMARY KEY,
    course_code     VARCHAR(32) NOT NULL,
    title           VARCHAR(255) NOT NULL,
    description     TEXT,
    teacher_id      INTEGER NOT NULL REFERENCES users(id) ON DELETE RESTRICT,
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    UNIQUE(course_code)
);

-- Enrollments emulate a "course_students" mapping collection
CREATE TABLE enrollments (
    id              SERIAL PRIMARY KEY,
    course_id       INTEGER NOT NULL REFERENCES courses(id) ON DELETE CASCADE,
    student_id      INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    enrolled_at     TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    UNIQUE(course_id, student_id)
);

-- Sessions emulate "course_sessions" collection (each class date/time)
CREATE TABLE sessions (
    id              SERIAL PRIMARY KEY,
    course_id       INTEGER NOT NULL REFERENCES courses(id) ON DELETE CASCADE,
    session_date    DATE NOT NULL,
    start_time      TIME,
    end_time        TIME,
    topic           VARCHAR(255),
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    UNIQUE(course_id, session_date)
);

-- Attendance emulate "attendances" collection
CREATE TABLE attendance (
    id              SERIAL PRIMARY KEY,
    session_id      INTEGER NOT NULL REFERENCES sessions(id) ON DELETE CASCADE,
    student_id      INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    status          VARCHAR(16) NOT NULL CHECK (status IN ('present','absent','late','excused')),
    marked_at       TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    marked_by       INTEGER REFERENCES users(id) ON DELETE SET NULL,
    notes           TEXT,
    UNIQUE(session_id, student_id)
);

-- Optional events table for real-time logs/stream
CREATE TABLE events (
    id              SERIAL PRIMARY KEY,
    event_type      VARCHAR(64) NOT NULL, -- e.g., 'attendance_marked'
    payload         JSONB NOT NULL,
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- Indexes to support common queries
CREATE INDEX idx_users_role ON users(role);
CREATE INDEX idx_courses_teacher ON courses(teacher_id);
CREATE INDEX idx_enrollments_student ON enrollments(student_id);
CREATE INDEX idx_enrollments_course ON enrollments(course_id);
CREATE INDEX idx_sessions_course_date ON sessions(course_id, session_date);
CREATE INDEX idx_attendance_session ON attendance(session_id);
CREATE INDEX idx_attendance_student ON attendance(student_id);
CREATE INDEX idx_events_type_created ON events(event_type, created_at DESC);

-- Triggers to update updated_at automatically
CREATE OR REPLACE FUNCTION set_updated_at()
RETURNS TRIGGER AS $$
BEGIN
  NEW.updated_at = NOW();
  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER users_set_updated_at
BEFORE UPDATE ON users
FOR EACH ROW EXECUTE FUNCTION set_updated_at();

CREATE TRIGGER courses_set_updated_at
BEFORE UPDATE ON courses
FOR EACH ROW EXECUTE FUNCTION set_updated_at();

-- Seed demo data
-- Teachers
INSERT INTO users (uid, email, full_name, role) VALUES
  ('tch_1', 'alice.teacher@example.com', 'Alice Teacher', 'teacher'),
  ('tch_2', 'bob.teacher@example.com', 'Bob Teacher', 'teacher')
ON CONFLICT (email) DO NOTHING;

-- Admin
INSERT INTO users (uid, email, full_name, role) VALUES
  ('adm_1', 'admin@example.com', 'Admin User', 'admin')
ON CONFLICT (email) DO NOTHING;

-- Students
INSERT INTO users (uid, email, full_name, role) VALUES
  ('std_1', 'sam.student@example.com', 'Sam Student', 'student'),
  ('std_2', 'sara.student@example.com', 'Sara Student', 'student'),
  ('std_3', 'li.student@example.com', 'Li Student', 'student')
ON CONFLICT (email) DO NOTHING;

-- Create two demo courses under Alice Teacher
WITH alice AS (
  SELECT id AS teacher_id FROM users WHERE email = 'alice.teacher@example.com' LIMIT 1
)
INSERT INTO courses (course_code, title, description, teacher_id) 
SELECT 'CS101', 'Intro to CS', 'Foundations of computer science', teacher_id FROM alice
ON CONFLICT (course_code) DO NOTHING;

WITH alice AS (
  SELECT id AS teacher_id FROM users WHERE email = 'alice.teacher@example.com' LIMIT 1
)
INSERT INTO courses (course_code, title, description, teacher_id) 
SELECT 'MATH201', 'Discrete Math', 'Logic, sets, and combinatorics', teacher_id FROM alice
ON CONFLICT (course_code) DO NOTHING;

-- Enroll 3 students to CS101 and 2 students to MATH201
WITH s AS (SELECT id, email FROM users WHERE role='student'),
     cs AS (SELECT id AS course_id FROM courses WHERE course_code='CS101'),
     dm AS (SELECT id AS course_id FROM courses WHERE course_code='MATH201')
INSERT INTO enrollments (course_id, student_id)
SELECT cs.course_id, (SELECT id FROM s WHERE email='sam.student@example.com') FROM cs
UNION ALL
SELECT cs.course_id, (SELECT id FROM s WHERE email='sara.student@example.com') FROM cs
UNION ALL
SELECT cs.course_id, (SELECT id FROM s WHERE email='li.student@example.com') FROM cs
ON CONFLICT DO NOTHING;

WITH s AS (SELECT id, email FROM users WHERE role='student'),
     dm AS (SELECT id AS course_id FROM courses WHERE course_code='MATH201')
INSERT INTO enrollments (course_id, student_id)
SELECT dm.course_id, (SELECT id FROM s WHERE email='sam.student@example.com') FROM dm
UNION ALL
SELECT dm.course_id, (SELECT id FROM s WHERE email='sara.student@example.com') FROM dm
ON CONFLICT DO NOTHING;

-- Create recent sessions (3 days for CS101, 2 for MATH201)
-- CS101 sessions
WITH cs AS (SELECT id AS course_id FROM courses WHERE course_code='CS101')
INSERT INTO sessions (course_id, session_date, start_time, end_time, topic)
SELECT cs.course_id, CURRENT_DATE - 2, TIME '09:00', TIME '10:00', 'Intro & Syllabus' FROM cs
UNION ALL
SELECT cs.course_id, CURRENT_DATE - 1, TIME '09:00', TIME '10:00', 'Binary & Logic' FROM cs
UNION ALL
SELECT cs.course_id, CURRENT_DATE,     TIME '09:00', TIME '10:00', 'Algorithms 101' FROM cs
ON CONFLICT DO NOTHING;

-- MATH201 sessions
WITH dm AS (SELECT id AS course_id FROM courses WHERE course_code='MATH201')
INSERT INTO sessions (course_id, session_date, start_time, end_time, topic)
SELECT dm.course_id, CURRENT_DATE - 1, TIME '11:00', TIME '12:00', 'Sets & Functions' FROM dm
UNION ALL
SELECT dm.course_id, CURRENT_DATE,     TIME '11:00', TIME '12:00', 'Counting Principles' FROM dm
ON CONFLICT DO NOTHING;

-- Seed attendance for CS101: mark all students present for last 2 sessions, mixed for today
DO $$
DECLARE
  cs_id INT;
  teacher_id INT;
  sess RECORD;
  s_sam INT;
  s_sara INT;
  s_li INT;
BEGIN
  SELECT id INTO teacher_id FROM users WHERE email='alice.teacher@example.com';
  SELECT id INTO cs_id FROM courses WHERE course_code='CS101';
  SELECT id INTO s_sam FROM users WHERE email='sam.student@example.com';
  SELECT id INTO s_sara FROM users WHERE email='sara.student@example.com';
  SELECT id INTO s_li  FROM users WHERE email='li.student@example.com';

  FOR sess IN
    SELECT id, session_date FROM sessions WHERE course_id=cs_id ORDER BY session_date
  LOOP
    IF sess.session_date < CURRENT_DATE THEN
      -- Past sessions: all present
      INSERT INTO attendance (session_id, student_id, status, marked_by, notes)
      VALUES (sess.id, s_sam, 'present', teacher_id, 'On time')
      ON CONFLICT DO NOTHING;
      INSERT INTO attendance (session_id, student_id, status, marked_by, notes)
      VALUES (sess.id, s_sara, 'present', teacher_id, 'On time')
      ON CONFLICT DO NOTHING;
      INSERT INTO attendance (session_id, student_id, status, marked_by, notes)
      VALUES (sess.id, s_li, 'present', teacher_id, 'On time')
      ON CONFLICT DO NOTHING;
    ELSE
      -- Today: mix
      INSERT INTO attendance (session_id, student_id, status, marked_by, notes)
      VALUES (sess.id, s_sam, 'present', teacher_id, 'On time')
      ON CONFLICT DO NOTHING;
      INSERT INTO attendance (session_id, student_id, status, marked_by, notes)
      VALUES (sess.id, s_sara, 'late', teacher_id, '5 min late')
      ON CONFLICT DO NOTHING;
      INSERT INTO attendance (session_id, student_id, status, marked_by, notes)
      VALUES (sess.id, s_li, 'absent', teacher_id, 'Not in class')
      ON CONFLICT DO NOTHING;
    END IF;
  END LOOP;
END $$;

-- Events sample rows
INSERT INTO events (event_type, payload)
VALUES
  ('attendance_marked', jsonb_build_object('course_code','CS101','session','today','student','sam','status','present')),
  ('attendance_marked', jsonb_build_object('course_code','CS101','session','today','student','sara','status','late'))
ON CONFLICT DO NOTHING;
