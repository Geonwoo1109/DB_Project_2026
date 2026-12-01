-- =====================================================================
-- 대학교 수강관리 데이터베이스 : 03. 무결성 규칙 검증
-- 01, 02를 실행한 뒤 실행한다. 아래 T1~T12는 모두 "오류가 나야 정상"인 문장이다.
-- mysql 클라이언트에서는 오류가 나도 계속 진행하도록 --force 옵션으로 실행한다.
--   mysql -u root -p --force univ_enroll < 03_constraint_tests.sql
-- (Workbench에서는 문장을 하나씩 실행해 오류 메시지를 확인한다.)
-- =====================================================================
SET NAMES utf8mb4;
USE univ_enroll;

-- T1. R20 정원 초과: CSE401(2학기)은 정원 4명이 모두 찼다.
--     기대: ERROR 1644 강좌 정원이 가득 찼습니다. (R20)
INSERT INTO enrollment (student_id, course_code, year, term, section_no, apply_date)
VALUES ('20240021', 'CSE401', 2026, '2', 1, '2026-08-20');

-- T2. R19 학생 시간 충돌: 정하은은 월1·수1에 경영학원론을 듣고 있다. 자료구조도 월1·수1이다.
--     기대: ERROR 1644 이미 신청한 강좌와 수업 시간이 겹칩니다. (R19)
INSERT INTO enrollment (student_id, course_code, year, term, section_no, apply_date)
VALUES ('20240023', 'CSE201', 2026, '2', 1, '2026-08-20');

-- T3. R23 학점 상한: 김민지는 상한 23학점 대상이며 이미 21학점이다. 3학점을 더하면 24학점이다.
--     기대: ERROR 1644 신청 학점이 상한(23학점)을 넘습니다. 현재 21학점 + 신청 3학점 (R23)
INSERT INTO enrollment (student_id, course_code, year, term, section_no, apply_date)
VALUES ('20230011', 'CSE201', 2026, '2', 1, '2026-08-20');

-- T4. R29 같은 교과목 분반 중복 신청: 박서연은 데이터베이스 2분반을 이미 신청했다.
--     기대: ERROR 1062 Duplicate entry ... for key 'enrollment.PRIMARY'
INSERT INTO enrollment (student_id, course_code, year, term, section_no, apply_date)
VALUES ('20240021', 'CSE301', 2026, '2', 1, '2026-08-20');

-- T5. R22 취소된 신청에 성적 입력: 윤채원의 경제학원론은 취소 상태다.
--     기대: ERROR 3819 Check constraint 'ck_enroll_grade' is violated.
UPDATE enrollment SET grade = 'A+'
 WHERE student_id = '20250032' AND course_code = 'ECO101' AND year = 2026 AND term = '2';

-- T6. R13 허용되지 않은 성적: 'A-'는 성적등급에 없다.
--     기대: ERROR 1452 Cannot add or update a child row: a foreign key constraint fails (fk_enroll_grade)
UPDATE enrollment SET grade = 'A-'
 WHERE student_id = '20230011' AND course_code = 'CSE302' AND year = 2026 AND term = '2';

-- T7. R17 강의실 시간 충돌: 2학기 월요일 1교시 E301은 자료구조가 쓰고 있다.
--     기대: ERROR 1062 Duplicate entry ... for key 'class_time.uq_room_slot'
INSERT INTO class_time VALUES ('CSE303', 2026, '2', 1, '월', 1, 'E301');

-- T8. R18 교수 시간 충돌: 박성민 교수(P003)는 화요일 3교시에 데이터베이스 1분반을 강의한다.
--     기대: ERROR 1644 담당 교수의 다른 강의와 시간이 겹칩니다. (R18)
INSERT INTO class_time VALUES ('CSE401', 2026, '2', 1, '화', 3, 'M102');

-- T9. R21 정원 > 강의실 수용인원: 경영학원론(정원 80)을 H201(40석)에 배정한다.
--     기대: ERROR 1644 강의실 수용인원이 강좌 정원보다 작습니다. (R21)
INSERT INTO class_time VALUES ('BUS101', 2026, '2', 1, '금', 7, 'H201');

-- T10. 휴학생 신청: 임태양은 휴학 상태다.
--     기대: ERROR 1644 재학 중인 학생만 수강신청할 수 있습니다.
INSERT INTO enrollment (student_id, course_code, year, term, section_no, apply_date)
VALUES ('20250033', 'MAT201', 2026, '2', 1, '2026-08-20');

-- T11. R25 자기 자신을 선수과목으로 지정 / R11 학점 범위 위반
--     기대: ERROR 3819 Check constraint 'ck_prereq_self' is violated.
INSERT INTO prerequisite VALUES ('CSE301', 'CSE301');
--     기대: ERROR 3819 Check constraint 'ck_course_credit' is violated.
INSERT INTO course VALUES ('CSE999', '캡스톤디자인', 5, '전공선택', 'CSE');

-- T12. R27 기록이 있는 학생 삭제
--     기대: ERROR 1451 Cannot delete or update a parent row: a foreign key constraint fails (fk_enroll_student)
DELETE FROM student WHERE student_id = '20230011';

-- ---------------------------------------------------------------------
-- 정상 동작 확인 (오류 없이 실행되어야 한다)
-- ---------------------------------------------------------------------

-- V1. 성적 입력은 트리거 검사를 거치지 않고 바로 반영된다 (확인 후 되돌림)
UPDATE enrollment SET grade = 'A0'
 WHERE student_id = '20230011' AND course_code = 'CSE302' AND year = 2026 AND term = '2';
UPDATE enrollment SET grade = NULL
 WHERE student_id = '20230011' AND course_code = 'CSE302' AND year = 2026 AND term = '2';

-- V2. 강좌마다 강의시간이 1개 이상 있는지 확인 (결과가 0행이어야 한다)
SELECT s.course_code, s.year, s.term, s.section_no
  FROM section s
  LEFT JOIN class_time t
         ON t.course_code = s.course_code AND t.year = s.year
        AND t.term = s.term AND t.section_no = s.section_no
 WHERE t.course_code IS NULL;

-- V3. 학기별 신청 학점이 9학점 이상인지 확인 (R23 하한, 정규학기 결과가 0행이어야 한다)
SELECT e.student_id, e.year, e.term, SUM(c.credit) AS credits
  FROM enrollment e JOIN course c ON c.course_code = e.course_code
 WHERE e.status = '신청' AND e.term IN ('1', '2')
 GROUP BY e.student_id, e.year, e.term
HAVING SUM(c.credit) < 9;

-- V4. 파생 속성 뷰
SELECT * FROM v_section_status WHERE year = 2026 AND term = '2' ORDER BY remaining;
SELECT * FROM v_term_gpa ORDER BY year, term, term_gpa DESC;
