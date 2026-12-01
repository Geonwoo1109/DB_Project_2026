-- =====================================================================
-- 대학교 수강관리 데이터베이스 : 01. 스키마 (DDL, 뷰, 저장 프로시저, 트리거)
-- 대상 DBMS : MySQL 8.0.16 이상 (CHECK 제약조건이 실제로 검사되는 버전)
-- 실행 방법 : mysql -u root -p < 01_schema.sql
--             (MySQL Workbench에서는 파일을 열어 전체 실행)
-- 규칙 번호(R*)는 제출물 01 「요구사항 (개선된 버전)」의 번호를 따른다.
-- =====================================================================

SET NAMES utf8mb4;  -- 한글 문자열이 깨지지 않도록 클라이언트 문자셋 지정

DROP DATABASE IF EXISTS univ_enroll;
CREATE DATABASE univ_enroll DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci;
USE univ_enroll;

-- ---------------------------------------------------------------------
-- 1. 테이블
--    참조되는 테이블을 먼저 만든다: 학과 → 학생·교수·교과목 → 강의실·성적등급
--    → 개설강좌 → 강의시간·수강신청·선수과목
--    외래키의 삭제 정책은 기본값(RESTRICT)으로 두어, 기록이 있는 행은 지울 수 없게 한다(R27).
--    예외: 강의시간은 약한 엔터티이므로 개설강좌와 함께 삭제한다(CASCADE).
-- ---------------------------------------------------------------------

-- 학과
CREATE TABLE department (
    dept_code   CHAR(3)      NOT NULL COMMENT '학과코드',
    dept_name   VARCHAR(40)  NOT NULL COMMENT '학과명',
    college     VARCHAR(40)  NOT NULL COMMENT '단과대학',
    office_tel  VARCHAR(20)           COMMENT '사무실 전화',
    PRIMARY KEY (dept_code)
) COMMENT '학과';

-- 학생
CREATE TABLE student (
    student_id  CHAR(8)      NOT NULL COMMENT '학번',
    name        VARCHAR(30)  NOT NULL COMMENT '이름',
    year_level  VARCHAR(2)   NOT NULL COMMENT '학년',
    email       VARCHAR(100) NOT NULL COMMENT '이메일',
    phone       VARCHAR(20)           COMMENT '연락처',
    status      VARCHAR(2)   NOT NULL DEFAULT '재학' COMMENT '학적상태',
    dept_code   CHAR(3)      NOT NULL COMMENT '소속 학과',
    PRIMARY KEY (student_id),
    CONSTRAINT uq_student_email UNIQUE (email),                                   -- R14
    CONSTRAINT ck_student_year  CHECK (year_level IN ('1', '2', '3', '4', '초과')), -- R10
    CONSTRAINT ck_student_status CHECK (status IN ('재학', '휴학', '졸업')),
    CONSTRAINT fk_student_dept FOREIGN KEY (dept_code) REFERENCES department (dept_code)
) COMMENT '학생';

-- 교수
CREATE TABLE professor (
    prof_id     CHAR(4)      NOT NULL COMMENT '교수번호',
    name        VARCHAR(30)  NOT NULL COMMENT '이름',
    position    VARCHAR(3)   NOT NULL COMMENT '직위',
    email       VARCHAR(100) NOT NULL COMMENT '이메일',
    office      VARCHAR(20)           COMMENT '연구실',
    dept_code   CHAR(3)      NOT NULL COMMENT '소속 학과',
    PRIMARY KEY (prof_id),
    CONSTRAINT uq_prof_email UNIQUE (email),                                      -- R14
    CONSTRAINT ck_prof_position CHECK (position IN ('조교수', '부교수', '정교수')),
    CONSTRAINT fk_prof_dept FOREIGN KEY (dept_code) REFERENCES department (dept_code)
) COMMENT '교수';

-- 교과목
CREATE TABLE course (
    course_code CHAR(6)      NOT NULL COMMENT '과목코드',
    course_name VARCHAR(50)  NOT NULL COMMENT '과목명',
    credit      TINYINT      NOT NULL COMMENT '학점',
    category    VARCHAR(4)   NOT NULL COMMENT '이수구분',
    dept_code   CHAR(3)      NOT NULL COMMENT '주관 학과',
    PRIMARY KEY (course_code),
    CONSTRAINT ck_course_credit   CHECK (credit BETWEEN 1 AND 4),                    -- R11
    CONSTRAINT ck_course_category CHECK (category IN ('전공필수', '전공선택', '교양')),
    CONSTRAINT fk_course_dept FOREIGN KEY (dept_code) REFERENCES department (dept_code)
) COMMENT '교과목';

-- 강의실
CREATE TABLE classroom (
    room_id     VARCHAR(10)  NOT NULL COMMENT '강의실번호',
    building    VARCHAR(30)  NOT NULL COMMENT '건물명',
    room_no     VARCHAR(10)  NOT NULL COMMENT '호실',
    seats       SMALLINT     NOT NULL COMMENT '수용인원',
    PRIMARY KEY (room_id),
    CONSTRAINT uq_room_location UNIQUE (building, room_no),                       -- 후보키 (정규화 검토)
    CONSTRAINT ck_room_seats CHECK (seats >= 1)                                   -- R11
) COMMENT '강의실';

-- 성적등급 (P/NP는 4.5/0.0으로 평점에 포함: 정책 결정)
CREATE TABLE grade_scale (
    grade       VARCHAR(2)    NOT NULL COMMENT '등급',
    point       DECIMAL(3, 2) NOT NULL COMMENT '평점',
    PRIMARY KEY (grade),
    CONSTRAINT ck_grade_point CHECK (point BETWEEN 0.00 AND 4.50)                 -- R13
) COMMENT '성적등급';

-- 개설강좌 (교과목의 약한 엔터티: 기본키 = 과목코드 + 연도 + 학기 + 분반, R16)
CREATE TABLE section (
    course_code CHAR(6)      NOT NULL COMMENT '과목코드',
    year        SMALLINT     NOT NULL COMMENT '연도',
    term        VARCHAR(2)   NOT NULL COMMENT '학기',
    section_no  TINYINT      NOT NULL COMMENT '분반',
    capacity    SMALLINT     NOT NULL COMMENT '정원',
    prof_id     CHAR(4)      NOT NULL COMMENT '담당 교수 (R28)',
    PRIMARY KEY (course_code, year, term, section_no),
    CONSTRAINT ck_section_term     CHECK (term IN ('1', '2', '여름', '겨울')),    -- R10
    CONSTRAINT ck_section_no       CHECK (section_no >= 1),
    CONSTRAINT ck_section_capacity CHECK (capacity >= 1),                         -- R11
    CONSTRAINT fk_section_course FOREIGN KEY (course_code) REFERENCES course (course_code),
    CONSTRAINT fk_section_prof   FOREIGN KEY (prof_id)     REFERENCES professor (prof_id)
) COMMENT '개설강좌';

-- 강의시간 (개설강좌의 약한 엔터티: 요일·교시마다 강의실을 배정, R15)
CREATE TABLE class_time (
    course_code CHAR(6)      NOT NULL COMMENT '과목코드',
    year        SMALLINT     NOT NULL COMMENT '연도',
    term        VARCHAR(2)   NOT NULL COMMENT '학기',
    section_no  TINYINT      NOT NULL COMMENT '분반',
    weekday     CHAR(1)      NOT NULL COMMENT '요일',
    period      TINYINT      NOT NULL COMMENT '교시',
    room_id     VARCHAR(10)  NOT NULL COMMENT '강의실번호',
    PRIMARY KEY (course_code, year, term, section_no, weekday, period),
    CONSTRAINT uq_room_slot UNIQUE (year, term, weekday, period, room_id),        -- R17 강의실 시간 충돌 방지
    CONSTRAINT ck_time_weekday CHECK (weekday IN ('월', '화', '수', '목', '금')), -- R15
    CONSTRAINT ck_time_period  CHECK (period BETWEEN 1 AND 9),                    -- R15
    CONSTRAINT fk_time_section FOREIGN KEY (course_code, year, term, section_no)
        REFERENCES section (course_code, year, term, section_no) ON DELETE CASCADE,
    CONSTRAINT fk_time_room FOREIGN KEY (room_id) REFERENCES classroom (room_id)
) COMMENT '강의시간';

-- 수강신청 (학생–개설강좌 M:N. 기본키에서 분반을 뺀 것은 R29: 같은 학기 같은 교과목은 한 분반만)
CREATE TABLE enrollment (
    student_id  CHAR(8)      NOT NULL COMMENT '학번',
    course_code CHAR(6)      NOT NULL COMMENT '과목코드',
    year        SMALLINT     NOT NULL COMMENT '연도',
    term        VARCHAR(2)   NOT NULL COMMENT '학기',
    section_no  TINYINT      NOT NULL COMMENT '분반',
    apply_date  DATE         NOT NULL COMMENT '신청일',
    status      VARCHAR(2)   NOT NULL DEFAULT '신청' COMMENT '상태',
    grade       VARCHAR(2)       NULL COMMENT '성적 (확정 전 NULL)',
    PRIMARY KEY (student_id, course_code, year, term),                            -- R6, R29
    CONSTRAINT ck_enroll_status CHECK (status IN ('신청', '취소')),               -- R12
    CONSTRAINT ck_enroll_grade  CHECK (status = '신청' OR grade IS NULL),         -- R22
    CONSTRAINT fk_enroll_student FOREIGN KEY (student_id) REFERENCES student (student_id),
    CONSTRAINT fk_enroll_section FOREIGN KEY (course_code, year, term, section_no)
        REFERENCES section (course_code, year, term, section_no),
    CONSTRAINT fk_enroll_grade FOREIGN KEY (grade) REFERENCES grade_scale (grade) -- R13
) COMMENT '수강신청';

-- 선수과목 (교과목의 자기참조 M:N, 권장 관계이므로 신청 시 검사하지 않음: R26)
CREATE TABLE prerequisite (
    course_code CHAR(6)      NOT NULL COMMENT '대상 과목코드',
    prereq_code CHAR(6)      NOT NULL COMMENT '선수 과목코드',
    PRIMARY KEY (course_code, prereq_code),
    CONSTRAINT ck_prereq_self CHECK (course_code <> prereq_code),                 -- R25
    CONSTRAINT fk_prereq_course FOREIGN KEY (course_code) REFERENCES course (course_code),
    CONSTRAINT fk_prereq_prereq FOREIGN KEY (prereq_code) REFERENCES course (course_code)
) COMMENT '선수과목';

-- ---------------------------------------------------------------------
-- 2. 뷰 : 파생 속성(잔여 정원, 학기 평점, 전체 평점)은 저장하지 않고 계산한다.
-- ---------------------------------------------------------------------

-- 강좌별 신청 인원과 잔여 정원 (취소된 신청은 세지 않음: R20)
CREATE VIEW v_section_status AS
SELECT s.course_code, c.course_name, s.year, s.term, s.section_no,
       s.prof_id, s.capacity,
       COUNT(e.student_id)              AS enrolled,
       s.capacity - COUNT(e.student_id) AS remaining
FROM section s
JOIN course c ON c.course_code = s.course_code
LEFT JOIN enrollment e
       ON e.course_code = s.course_code AND e.year = s.year
      AND e.term = s.term AND e.section_no = s.section_no
      AND e.status = '신청'
GROUP BY s.course_code, c.course_name, s.year, s.term, s.section_no, s.prof_id, s.capacity;

-- 학생별 학기 평점: 성적이 확정된 신청만 계산 (R9, R13, R24)
CREATE VIEW v_term_gpa AS
SELECT e.student_id, e.year, e.term,
       SUM(c.credit) AS graded_credits,
       CAST(SUM(c.credit * g.point) / SUM(c.credit) AS DECIMAL(3, 2)) AS term_gpa
FROM enrollment e
JOIN course c      ON c.course_code = e.course_code
JOIN grade_scale g ON g.grade = e.grade
WHERE e.status = '신청'
GROUP BY e.student_id, e.year, e.term;

-- 학생별 전체 평점 (재수강 전 성적도 모두 포함: 임시 정책)
CREATE VIEW v_student_gpa AS
SELECT e.student_id,
       SUM(c.credit) AS total_credits,
       CAST(SUM(c.credit * g.point) / SUM(c.credit) AS DECIMAL(3, 2)) AS total_gpa
FROM enrollment e
JOIN course c      ON c.course_code = e.course_code
JOIN grade_scale g ON g.grade = e.grade
WHERE e.status = '신청'
GROUP BY e.student_id;

-- ---------------------------------------------------------------------
-- 3. 저장 프로시저와 트리거
--    CHECK 제약으로는 여러 행·여러 테이블을 볼 수 없으므로 트리거로 검사한다.
--    검사 실패 시 SIGNAL SQLSTATE '45000'으로 오류를 내고 INSERT/UPDATE를 막는다.
-- ---------------------------------------------------------------------
DELIMITER //

-- 수강신청 검사: 재학 여부, R20 정원, R19 학생 시간 충돌, R23 학점 범위 상한
CREATE PROCEDURE sp_check_enrollment(
    IN p_student CHAR(8), IN p_course CHAR(6), IN p_year SMALLINT,
    IN p_term VARCHAR(2), IN p_section TINYINT)
BEGIN
    DECLARE v_status       VARCHAR(2);
    DECLARE v_capacity     INT;
    DECLARE v_count        INT;
    DECLARE v_new_credit   INT;
    DECLARE v_cur_credits  INT;
    DECLARE v_limit        INT DEFAULT 20;
    DECLARE v_prev_year    SMALLINT;
    DECLARE v_prev_term    VARCHAR(2);
    DECLARE v_prev_credits INT;
    DECLARE v_prev_gpa     DECIMAL(3, 2);
    DECLARE v_msg          VARCHAR(200);

    -- (1) 재학생만 신청 가능 (요구사항 7절의 임시 기본값)
    SELECT status INTO v_status FROM student WHERE student_id = p_student;
    IF v_status <> '재학' THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = '재학 중인 학생만 수강신청할 수 있습니다.';
    END IF;

    -- (2) R20 정원 초과 방지: 이 학생을 뺀 '신청' 인원이 이미 정원에 도달했는지 확인
    SELECT capacity INTO v_capacity FROM section
     WHERE course_code = p_course AND year = p_year AND term = p_term AND section_no = p_section;
    SELECT COUNT(*) INTO v_count FROM enrollment
     WHERE course_code = p_course AND year = p_year AND term = p_term
       AND section_no = p_section AND status = '신청' AND student_id <> p_student;
    IF v_count >= v_capacity THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = '강좌 정원이 가득 찼습니다. (R20)';
    END IF;

    -- (3) R19 학생 시간 충돌 방지: 같은 학기에 이미 신청한 강좌와 요일·교시가 겹치는지 확인
    IF EXISTS (
        SELECT 1
          FROM enrollment e
          JOIN class_time t1 ON t1.course_code = e.course_code AND t1.year = e.year
                            AND t1.term = e.term AND t1.section_no = e.section_no
          JOIN class_time t2 ON t2.course_code = p_course AND t2.year = p_year
                            AND t2.term = p_term AND t2.section_no = p_section
                            AND t2.weekday = t1.weekday AND t2.period = t1.period
         WHERE e.student_id = p_student AND e.year = p_year AND e.term = p_term
           AND e.status = '신청' AND e.course_code <> p_course) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = '이미 신청한 강좌와 수업 시간이 겹칩니다. (R19)';
    END IF;

    -- (4) R23 학점 범위 상한: 정규학기(1·2학기)에만 적용
    --     직전 정규학기에 17학점 이상 이수 + 평점 3.50 이상이면 23학점, 아니면 20학점
    IF p_term IN ('1', '2') THEN
        IF p_term = '2' THEN
            SET v_prev_year = p_year;     SET v_prev_term = '1';
        ELSE
            SET v_prev_year = p_year - 1; SET v_prev_term = '2';
        END IF;

        SELECT COALESCE(SUM(c.credit), 0),
               ROUND(SUM(c.credit * g.point) / SUM(c.credit), 2)
          INTO v_prev_credits, v_prev_gpa
          FROM enrollment e
          JOIN course c      ON c.course_code = e.course_code
          JOIN grade_scale g ON g.grade = e.grade
         WHERE e.student_id = p_student AND e.year = v_prev_year
           AND e.term = v_prev_term AND e.status = '신청';

        IF v_prev_credits >= 17 AND v_prev_gpa >= 3.50 THEN
            SET v_limit = 23;
        END IF;

        SELECT credit INTO v_new_credit FROM course WHERE course_code = p_course;
        SELECT COALESCE(SUM(c.credit), 0) INTO v_cur_credits
          FROM enrollment e
          JOIN course c ON c.course_code = e.course_code
         WHERE e.student_id = p_student AND e.year = p_year AND e.term = p_term
           AND e.status = '신청' AND e.course_code <> p_course;

        IF v_cur_credits + v_new_credit > v_limit THEN
            SET v_msg = CONCAT('신청 학점이 상한(', v_limit, '학점)을 넘습니다. 현재 ',
                               v_cur_credits, '학점 + 신청 ', v_new_credit, '학점 (R23)');
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_msg;
        END IF;
    END IF;
END //

-- 강의시간 검사: R21 정원 ≤ 강의실 수용인원, R18 교수 시간 충돌 방지
CREATE PROCEDURE sp_check_class_time(
    IN p_course CHAR(6), IN p_year SMALLINT, IN p_term VARCHAR(2), IN p_section TINYINT,
    IN p_weekday CHAR(1), IN p_period TINYINT, IN p_room VARCHAR(10))
BEGIN
    DECLARE v_capacity INT;
    DECLARE v_seats    INT;
    DECLARE v_prof     CHAR(4);

    SELECT capacity, prof_id INTO v_capacity, v_prof FROM section
     WHERE course_code = p_course AND year = p_year AND term = p_term AND section_no = p_section;
    SELECT seats INTO v_seats FROM classroom WHERE room_id = p_room;

    IF v_seats < v_capacity THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = '강의실 수용인원이 강좌 정원보다 작습니다. (R21)';
    END IF;

    IF EXISTS (
        SELECT 1
          FROM class_time t
          JOIN section s ON s.course_code = t.course_code AND s.year = t.year
                        AND s.term = t.term AND s.section_no = t.section_no
         WHERE s.prof_id = v_prof AND t.year = p_year AND t.term = p_term
           AND t.weekday = p_weekday AND t.period = p_period
           AND NOT (t.course_code = p_course AND t.section_no = p_section)) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = '담당 교수의 다른 강의와 시간이 겹칩니다. (R18)';
    END IF;
END //

-- 수강신청 INSERT: '신청' 상태로 들어오는 행만 검사
CREATE TRIGGER trg_enrollment_bi BEFORE INSERT ON enrollment
FOR EACH ROW
BEGIN
    IF NEW.status = '신청' THEN
        CALL sp_check_enrollment(NEW.student_id, NEW.course_code, NEW.year, NEW.term, NEW.section_no);
    END IF;
END //

-- 수강신청 UPDATE: 취소→신청 재신청이나 분반 변경일 때만 검사 (성적 입력만 할 때는 검사하지 않음)
CREATE TRIGGER trg_enrollment_bu BEFORE UPDATE ON enrollment
FOR EACH ROW
BEGIN
    IF NEW.status = '신청'
       AND (OLD.status <> '신청' OR OLD.section_no <> NEW.section_no) THEN
        CALL sp_check_enrollment(NEW.student_id, NEW.course_code, NEW.year, NEW.term, NEW.section_no);
    END IF;
END //

CREATE TRIGGER trg_class_time_bi BEFORE INSERT ON class_time
FOR EACH ROW
BEGIN
    CALL sp_check_class_time(NEW.course_code, NEW.year, NEW.term, NEW.section_no,
                             NEW.weekday, NEW.period, NEW.room_id);
END //

CREATE TRIGGER trg_class_time_bu BEFORE UPDATE ON class_time
FOR EACH ROW
BEGIN
    CALL sp_check_class_time(NEW.course_code, NEW.year, NEW.term, NEW.section_no,
                             NEW.weekday, NEW.period, NEW.room_id);
END //

-- 개설강좌 정원 변경: R21(배정된 가장 작은 강의실 이하), R20(현재 신청 인원 이상)
CREATE TRIGGER trg_section_bu BEFORE UPDATE ON section
FOR EACH ROW
BEGIN
    DECLARE v_min_seats INT;
    DECLARE v_count     INT;
    IF NEW.capacity <> OLD.capacity THEN
        SELECT MIN(r.seats) INTO v_min_seats
          FROM class_time t JOIN classroom r ON r.room_id = t.room_id
         WHERE t.course_code = NEW.course_code AND t.year = NEW.year
           AND t.term = NEW.term AND t.section_no = NEW.section_no;
        IF v_min_seats IS NOT NULL AND NEW.capacity > v_min_seats THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = '정원이 배정된 강의실의 수용인원보다 큽니다. (R21)';
        END IF;
        SELECT COUNT(*) INTO v_count FROM enrollment
         WHERE course_code = NEW.course_code AND year = NEW.year AND term = NEW.term
           AND section_no = NEW.section_no AND status = '신청';
        IF NEW.capacity < v_count THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = '정원을 현재 신청 인원보다 작게 줄일 수 없습니다. (R20)';
        END IF;
    END IF;
END //

DELIMITER ;
