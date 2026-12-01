# 검색 질의 모음
# 04_queries.sql의 Q1~Q5와 같은 SQL이며, 사용자 변수(@sid 등) 자리를
# PyMySQL의 이름 있는 자리표시자 %(이름)s 로 바꿨다.
# 값은 cursor.execute(sql, 딕셔너리)로 따로 넘기므로 SQL 인젝션을 막을 수 있다.
# 주의: 자리표시자를 쓰는 SQL 안에서 문자 '%' 자체는 '%%'로 적어야 한다.

# ---------------------------------------------------------------------
# 검색 화면의 선택 목록(드롭다운)용 질의
# ---------------------------------------------------------------------
STUDENTS = """
SELECT s.student_id, s.name, s.status, d.dept_name
  FROM student s JOIN department d ON d.dept_code = s.dept_code
 ORDER BY s.student_id
"""

DEPARTMENTS = """
SELECT dept_code, dept_name FROM department ORDER BY dept_name
"""

COURSES = """
SELECT course_code, course_name FROM course ORDER BY course_code
"""

TERMS = """
SELECT DISTINCT year, term FROM section
 ORDER BY year DESC, FIELD(term, '겨울', '2', '여름', '1')
"""

# ---------------------------------------------------------------------
# Q1. 학생별 학기 시간표 (7개 테이블 JOIN)
# ---------------------------------------------------------------------
Q1_TIMETABLE = """
SELECT st.student_id AS 학번, st.name AS 이름,
       t.weekday AS 요일, t.period AS 교시,
       c.course_name AS 과목명, e.section_no AS 분반,
       p.name AS 담당교수,
       CONCAT(r.building, ' ', r.room_no) AS 강의실
  FROM student st
  JOIN enrollment e  ON e.student_id = st.student_id
  JOIN section s     ON s.course_code = e.course_code AND s.year = e.year
                    AND s.term = e.term AND s.section_no = e.section_no
  JOIN course c      ON c.course_code = s.course_code
  JOIN professor p   ON p.prof_id = s.prof_id
  JOIN class_time t  ON t.course_code = s.course_code AND t.year = s.year
                    AND t.term = s.term AND t.section_no = s.section_no
  JOIN classroom r   ON r.room_id = t.room_id
 WHERE st.student_id = %(sid)s
   AND e.year = %(year)s AND e.term = %(term)s
   AND e.status = '신청'
 ORDER BY FIELD(t.weekday, '월', '화', '수', '목', '금'), t.period
"""

# ---------------------------------------------------------------------
# Q2. 학과별 개설 강좌 및 잔여 정원 (LEFT OUTER JOIN + COUNT)
#     dept가 None이면 모든 학과를 보여 준다.
# ---------------------------------------------------------------------
Q2_SECTIONS = """
SELECT d.dept_name AS 주관학과, c.course_code AS 과목코드, c.course_name AS 과목명,
       s.section_no AS 분반, c.credit AS 학점, p.name AS 담당교수,
       (SELECT GROUP_CONCAT(CONCAT(t.weekday, t.period, ' ', t.room_id)
                            ORDER BY FIELD(t.weekday, '월', '화', '수', '목', '금'), t.period
                            SEPARATOR ', ')
          FROM class_time t
         WHERE t.course_code = s.course_code AND t.year = s.year
           AND t.term = s.term AND t.section_no = s.section_no) AS 강의시간,
       s.capacity AS 정원,
       COUNT(e.student_id) AS 신청인원,
       s.capacity - COUNT(e.student_id) AS 잔여정원
  FROM department d
  JOIN course c    ON c.dept_code = d.dept_code
  JOIN section s   ON s.course_code = c.course_code
  JOIN professor p ON p.prof_id = s.prof_id
  LEFT JOIN enrollment e
         ON e.course_code = s.course_code AND e.year = s.year
        AND e.term = s.term AND e.section_no = s.section_no
        AND e.status = '신청'
 WHERE (%(dept)s IS NULL OR d.dept_code = %(dept)s)
   AND s.year = %(year)s AND s.term = %(term)s
 GROUP BY d.dept_name, c.course_code, c.course_name, s.section_no, c.credit,
          p.name, s.capacity, s.year, s.term
 ORDER BY d.dept_name, c.course_code, s.section_no
"""

# ---------------------------------------------------------------------
# Q3. 교수별 담당 강좌·수강 학생 수
# ---------------------------------------------------------------------
Q3_SUMMARY = """
SELECT p.prof_id AS 교수번호, p.name AS 교수명, d.dept_name AS 소속학과,
       COUNT(DISTINCT CONCAT(s.course_code, '-', s.section_no)) AS 담당강좌수,
       COUNT(e.student_id) AS 총수강학생수
  FROM professor p
  JOIN department d ON d.dept_code = p.dept_code
  LEFT JOIN section s
         ON s.prof_id = p.prof_id AND s.year = %(year)s AND s.term = %(term)s
  LEFT JOIN enrollment e
         ON e.course_code = s.course_code AND e.year = s.year
        AND e.term = s.term AND e.section_no = s.section_no
        AND e.status = '신청'
 GROUP BY p.prof_id, p.name, d.dept_name
 ORDER BY 총수강학생수 DESC, p.prof_id
"""

Q3_DETAIL = """
SELECT p.name AS 교수명, d.dept_name AS 소속학과, c.course_name AS 과목명,
       s.section_no AS 분반, COUNT(e.student_id) AS 수강학생수, s.capacity AS 정원
  FROM professor p
  JOIN department d ON d.dept_code = p.dept_code
  JOIN section s    ON s.prof_id = p.prof_id
  JOIN course c     ON c.course_code = s.course_code
  LEFT JOIN enrollment e
         ON e.course_code = s.course_code AND e.year = s.year
        AND e.term = s.term AND e.section_no = s.section_no
        AND e.status = '신청'
 WHERE s.year = %(year)s AND s.term = %(term)s
 GROUP BY p.prof_id, p.name, d.dept_name, c.course_name, s.course_code, s.section_no, s.capacity
 ORDER BY p.name, c.course_name, s.section_no
"""

# ---------------------------------------------------------------------
# Q4. 학생별 성적표 및 학기 평점
# ---------------------------------------------------------------------
Q4_REPORT = """
SELECT e.year AS 연도, e.term AS 학기, c.course_code AS 과목코드,
       c.course_name AS 과목명, c.category AS 이수구분, c.credit AS 학점,
       COALESCE(e.grade, '미확정') AS 성적, g.point AS 등급점수
  FROM enrollment e
  JOIN course c           ON c.course_code = e.course_code
  LEFT JOIN grade_scale g ON g.grade = e.grade
 WHERE e.student_id = %(sid)s AND e.status = '신청'
 ORDER BY e.year, FIELD(e.term, '1', '여름', '2', '겨울'), c.course_code
"""

Q4_GPA = """
SELECT IF(GROUPING(e.year), '전체', e.year) AS 연도,
       IF(GROUPING(e.term), '-', e.term)    AS 학기,
       SUM(c.credit) AS 이수학점,
       CAST(SUM(c.credit * g.point) / SUM(c.credit) AS DECIMAL(3, 2)) AS 평점
  FROM enrollment e
  JOIN course c      ON c.course_code = e.course_code
  JOIN grade_scale g ON g.grade = e.grade
 WHERE e.student_id = %(sid)s AND e.status = '신청'
 GROUP BY e.year, e.term WITH ROLLUP
HAVING GROUPING(e.term) = 0 OR GROUPING(e.year) = 1
"""

# ---------------------------------------------------------------------
# Q5. 교과목별 권장 선수과목 (셀프 조인)
# ---------------------------------------------------------------------
Q5_PREREQ = """
SELECT tgt.course_code AS 대상과목코드, tgt.course_name AS 대상과목,
       pre.course_code AS 선수과목코드, pre.course_name AS 선수과목,
       pre.credit AS 선수과목학점
  FROM prerequisite pr
  JOIN course tgt ON tgt.course_code = pr.course_code
  JOIN course pre ON pre.course_code = pr.prereq_code
 WHERE pr.course_code = %(course)s
"""

Q5_STATUS = """
SELECT tgt.course_name AS 신청하려는과목, pre.course_name AS 권장선수과목,
       CASE WHEN MAX(e.grade NOT IN ('F', 'NP')) = 1 THEN '이수함'
            WHEN MAX(e.student_id IS NOT NULL AND e.grade IS NULL) = 1 THEN '수강 중'
            ELSE '미이수 (수강 권장)' END AS 이수여부
  FROM prerequisite pr
  JOIN course tgt ON tgt.course_code = pr.course_code
  JOIN course pre ON pre.course_code = pr.prereq_code
  LEFT JOIN enrollment e
         ON e.course_code = pr.prereq_code AND e.student_id = %(sid)s AND e.status = '신청'
 WHERE pr.course_code = %(course)s
 GROUP BY tgt.course_name, pre.course_name
"""

Q5_SEARCH = """
SELECT tgt.course_code AS 대상과목코드, tgt.course_name AS 대상과목,
       pre.course_code AS 선수과목코드, pre.course_name AS 선수과목
  FROM prerequisite pr
  JOIN course tgt ON tgt.course_code = pr.course_code
  JOIN course pre ON pre.course_code = pr.prereq_code
 WHERE tgt.course_name LIKE CONCAT('%%', %(kw)s, '%%')
 ORDER BY tgt.course_name, pre.course_name
"""
