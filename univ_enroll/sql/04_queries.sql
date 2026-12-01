-- =====================================================================
-- 대학교 수강관리 데이터베이스 : 04. 검색 질의 Q1~Q5 (JOIN 검색)
-- 01, 02를 실행한 뒤 실행한다.
-- 각 질의의 검색 조건은 맨 앞의 사용자 변수(@...)로 바꾼다.
-- 5단계 프로그램에서는 이 변수 자리가 입력값(%s)으로 바뀐다.
-- =====================================================================
SET NAMES utf8mb4;
USE univ_enroll;

-- ---------------------------------------------------------------------
-- Q1. 학생별 학기 시간표 (과목·교수·강의실)
--     JOIN 7개 테이블: 학생–수강신청–개설강좌–교과목–교수–강의시간–강의실
-- ---------------------------------------------------------------------
SET @sid  = '20230011';   -- 학번
SET @year = 2026;         -- 연도
SET @term = '2';          -- 학기

-- Q1-a. 목록형: 요일·교시 순서로 한 줄에 수업 한 칸
SELECT st.student_id                        AS 학번,
       st.name                              AS 이름,
       t.weekday                            AS 요일,
       t.period                             AS 교시,
       c.course_name                        AS 과목명,
       e.section_no                         AS 분반,
       p.name                               AS 담당교수,
       CONCAT(r.building, ' ', r.room_no)   AS 강의실
  FROM student st
  JOIN enrollment e  ON e.student_id = st.student_id
  JOIN section s     ON s.course_code = e.course_code AND s.year = e.year
                    AND s.term = e.term AND s.section_no = e.section_no
  JOIN course c      ON c.course_code = s.course_code
  JOIN professor p   ON p.prof_id = s.prof_id
  JOIN class_time t  ON t.course_code = s.course_code AND t.year = s.year
                    AND t.term = s.term AND t.section_no = s.section_no
  JOIN classroom r   ON r.room_id = t.room_id
 WHERE st.student_id = @sid
   AND e.year = @year AND e.term = @term
   AND e.status = '신청'                       -- 취소한 강좌는 시간표에서 뺀다
 ORDER BY FIELD(t.weekday, '월', '화', '수', '목', '금'), t.period;

-- Q1-b. 시간표형: 행 = 교시, 열 = 요일 (조건부 집계로 행을 열로 펼친다)
SELECT t.period AS 교시,
       MAX(CASE WHEN t.weekday = '월' THEN CONCAT(c.course_name, ' (', t.room_id, ')') END) AS 월,
       MAX(CASE WHEN t.weekday = '화' THEN CONCAT(c.course_name, ' (', t.room_id, ')') END) AS 화,
       MAX(CASE WHEN t.weekday = '수' THEN CONCAT(c.course_name, ' (', t.room_id, ')') END) AS 수,
       MAX(CASE WHEN t.weekday = '목' THEN CONCAT(c.course_name, ' (', t.room_id, ')') END) AS 목,
       MAX(CASE WHEN t.weekday = '금' THEN CONCAT(c.course_name, ' (', t.room_id, ')') END) AS 금
  FROM enrollment e
  JOIN course c     ON c.course_code = e.course_code
  JOIN class_time t ON t.course_code = e.course_code AND t.year = e.year
                   AND t.term = e.term AND t.section_no = e.section_no
 WHERE e.student_id = @sid AND e.year = @year AND e.term = @term AND e.status = '신청'
 GROUP BY t.period
 ORDER BY t.period;

-- ---------------------------------------------------------------------
-- Q2. 학과별 개설 강좌 및 잔여 정원
--     LEFT OUTER JOIN: 신청자가 0명인 강좌도 결과에 나와야 한다
-- ---------------------------------------------------------------------
SET @dept = 'CSE';        -- 학과코드 (NULL이면 모든 학과)
SET @year = 2026;
SET @term = '2';

SELECT d.dept_name                              AS 주관학과,
       c.course_code                            AS 과목코드,
       c.course_name                            AS 과목명,
       s.section_no                             AS 분반,
       c.credit                                 AS 학점,
       p.name                                   AS 담당교수,
       (SELECT GROUP_CONCAT(CONCAT(t.weekday, t.period, ' ', t.room_id)
                            ORDER BY FIELD(t.weekday, '월', '화', '수', '목', '금'), t.period
                            SEPARATOR ', ')
          FROM class_time t
         WHERE t.course_code = s.course_code AND t.year = s.year
           AND t.term = s.term AND t.section_no = s.section_no) AS 강의시간,
       s.capacity                               AS 정원,
       COUNT(e.student_id)                      AS 신청인원,
       s.capacity - COUNT(e.student_id)         AS 잔여정원
  FROM department d
  JOIN course c       ON c.dept_code = d.dept_code
  JOIN section s      ON s.course_code = c.course_code
  JOIN professor p    ON p.prof_id = s.prof_id
  LEFT JOIN enrollment e
                      ON e.course_code = s.course_code AND e.year = s.year
                     AND e.term = s.term AND e.section_no = s.section_no
                     AND e.status = '신청'      -- 조건을 ON에 두어야 신청 0명 강좌가 사라지지 않는다
 WHERE (@dept IS NULL OR d.dept_code = @dept)
   AND s.year = @year AND s.term = @term
 GROUP BY d.dept_name, c.course_code, c.course_name, s.section_no, c.credit,
          p.name, s.capacity, s.year, s.term
 ORDER BY d.dept_name, c.course_code, s.section_no;

-- ---------------------------------------------------------------------
-- Q3. 교수별 담당 강좌·수강 학생 수
-- ---------------------------------------------------------------------
SET @year = 2026;
SET @term = '2';

-- Q3-a. 강좌 단위 상세
SELECT p.name                       AS 교수명,
       d.dept_name                  AS 소속학과,
       c.course_name                AS 과목명,
       s.section_no                 AS 분반,
       COUNT(e.student_id)          AS 수강학생수,
       s.capacity                   AS 정원
  FROM professor p
  JOIN department d  ON d.dept_code = p.dept_code
  JOIN section s     ON s.prof_id = p.prof_id
  JOIN course c      ON c.course_code = s.course_code
  LEFT JOIN enrollment e
                     ON e.course_code = s.course_code AND e.year = s.year
                    AND e.term = s.term AND e.section_no = s.section_no
                    AND e.status = '신청'
 WHERE s.year = @year AND s.term = @term
 GROUP BY p.prof_id, p.name, d.dept_name, c.course_name, s.course_code, s.section_no, s.capacity
 ORDER BY p.name, c.course_name, s.section_no;

-- Q3-b. 교수 단위 요약 (담당 강좌가 없는 교수도 0으로 표시)
SELECT p.prof_id                                                AS 교수번호,
       p.name                                                   AS 교수명,
       d.dept_name                                              AS 소속학과,
       COUNT(DISTINCT CONCAT(s.course_code, '-', s.section_no)) AS 담당강좌수,
       COUNT(e.student_id)                                      AS 총수강학생수
  FROM professor p
  JOIN department d  ON d.dept_code = p.dept_code
  LEFT JOIN section s
                     ON s.prof_id = p.prof_id AND s.year = @year AND s.term = @term
  LEFT JOIN enrollment e
                     ON e.course_code = s.course_code AND e.year = s.year
                    AND e.term = s.term AND e.section_no = s.section_no
                    AND e.status = '신청'
 GROUP BY p.prof_id, p.name, d.dept_name
 ORDER BY 총수강학생수 DESC, p.prof_id;

-- ---------------------------------------------------------------------
-- Q4. 학생별 성적표 및 학기 평점
--     평점 = SUM(학점 × 등급 점수) / SUM(학점), 성적이 확정된 신청만 계산
-- ---------------------------------------------------------------------
SET @sid = '20250031';

-- Q4-a. 성적표 (성적 미확정 강좌는 '미확정'으로, 취소한 강좌는 제외)
SELECT e.year                         AS 연도,
       e.term                         AS 학기,
       c.course_code                  AS 과목코드,
       c.course_name                  AS 과목명,
       c.category                     AS 이수구분,
       c.credit                       AS 학점,
       COALESCE(e.grade, '미확정')    AS 성적,
       g.point                        AS 등급점수
  FROM enrollment e
  JOIN course c           ON c.course_code = e.course_code
  LEFT JOIN grade_scale g ON g.grade = e.grade      -- 성적이 NULL인 행도 남긴다
 WHERE e.student_id = @sid AND e.status = '신청'
 ORDER BY e.year, FIELD(e.term, '1', '여름', '2', '겨울'), c.course_code;

-- Q4-b. 학기 평점 + 전체 평점 (WITH ROLLUP의 합계 행이 전체 평점)
SELECT IF(GROUPING(e.year), '전체', e.year)                              AS 연도,
       IF(GROUPING(e.term), '-',    e.term)                              AS 학기,
       SUM(c.credit)                                                     AS 이수학점,
       CAST(SUM(c.credit * g.point) / SUM(c.credit) AS DECIMAL(3, 2))    AS 평점
  FROM enrollment e
  JOIN course c      ON c.course_code = e.course_code
  JOIN grade_scale g ON g.grade = e.grade           -- 성적이 확정된 행만 남는다
 WHERE e.student_id = @sid AND e.status = '신청'
 GROUP BY e.year, e.term WITH ROLLUP
HAVING GROUPING(e.term) = 0 OR GROUPING(e.year) = 1; -- 연도별 소계 행은 숨기고 학기 행과 전체 행만 표시

-- ---------------------------------------------------------------------
-- Q5. 교과목별 권장 선수과목 (셀프 조인: course 테이블을 두 번 사용)
-- ---------------------------------------------------------------------
SET @course = 'CSE401';   -- 과목코드

-- Q5-a. 이 과목을 듣기 전에 권장되는 선수과목
SELECT tgt.course_code   AS 대상과목코드,
       tgt.course_name   AS 대상과목,
       pre.course_code   AS 선수과목코드,
       pre.course_name   AS 선수과목,
       pre.credit        AS 선수과목학점
  FROM prerequisite pr
  JOIN course tgt ON tgt.course_code = pr.course_code   -- 첫 번째 역할: 대상 과목
  JOIN course pre ON pre.course_code = pr.prereq_code   -- 두 번째 역할: 선수 과목
 WHERE pr.course_code = @course;

-- Q5-b. 특정 학생 기준 선수과목 이수 여부 안내 (권장 관계이므로 경고만 한다: R26)
--       F·NP는 이수하지 못한 것으로, 성적 미확정(NULL)은 수강 중으로 본다
SET @sid = '20240021';
SELECT tgt.course_name                                   AS 신청하려는과목,
       pre.course_name                                   AS 권장선수과목,
       CASE WHEN MAX(e.grade NOT IN ('F', 'NP')) = 1           THEN '이수함'
            WHEN MAX(e.student_id IS NOT NULL AND e.grade IS NULL) = 1 THEN '수강 중'
            ELSE '미이수 (수강 권장)' END                  AS 이수여부
  FROM prerequisite pr
  JOIN course tgt ON tgt.course_code = pr.course_code
  JOIN course pre ON pre.course_code = pr.prereq_code
  LEFT JOIN enrollment e
         ON e.course_code = pr.prereq_code AND e.student_id = @sid AND e.status = '신청'
 WHERE pr.course_code = @course
 GROUP BY tgt.course_name, pre.course_name;

-- Q5-c. 전체 선수과목 관계 목록 (과목명 검색: 대상 과목명에 검색어가 들어간 것)
SET @keyword = '데이터';
SELECT tgt.course_name AS 대상과목, pre.course_name AS 선수과목
  FROM prerequisite pr
  JOIN course tgt ON tgt.course_code = pr.course_code
  JOIN course pre ON pre.course_code = pr.prereq_code
 WHERE tgt.course_name LIKE CONCAT('%', @keyword, '%')
 ORDER BY tgt.course_name, pre.course_name;
