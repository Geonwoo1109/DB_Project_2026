# 대학교 수강관리 DB 검색 프로그램 (Flask + PyMySQL)
# 실행: python app.py  →  브라우저에서 http://127.0.0.1:5000 접속
import pymysql
from flask import Flask, render_template, request

import queries as Q
from config import DB_CONFIG

app = Flask(__name__)

WEEKDAYS = ["월", "화", "수", "목", "금"]
PERIODS = list(range(1, 10))  # 1~9교시 (R15)


# ---------------------------------------------------------------------
# 공통 함수
# ---------------------------------------------------------------------
def run_query(sql, params=None):
    """SQL을 실행하고 결과를 [{열이름: 값}, ...] 형태의 리스트로 돌려준다."""
    conn = pymysql.connect(**DB_CONFIG, cursorclass=pymysql.cursors.DictCursor)
    try:
        with conn.cursor() as cur:
            cur.execute(sql, params or {})
            return cur.fetchall()
    finally:
        conn.close()


def term_options():
    """개설강좌가 있는 학기 목록. 값은 '2026-2'처럼 '연도-학기' 문자열로 쓴다."""
    return [{"value": f"{r['year']}-{r['term']}",
             "label": f"{r['year']}년 {r['term']}학기" if r["term"] in ("1", "2")
                      else f"{r['year']}년 {r['term']}계절학기"}
            for r in run_query(Q.TERMS)]


def parse_term(value, options):
    """'2026-2' → (2026, '2'). 값이 없으면 가장 최근 학기를 쓴다."""
    value = value or (options[0]["value"] if options else "")
    year, term = value.split("-", 1)
    return value, int(year), term


@app.errorhandler(pymysql.err.OperationalError)
def db_error(err):
    """MySQL에 접속하지 못했을 때 원인과 확인할 점을 보여 준다."""
    return render_template("error.html", error=err, config=DB_CONFIG), 500


# ---------------------------------------------------------------------
# 화면
# ---------------------------------------------------------------------
@app.route("/")
def index():
    counts = run_query("""
        SELECT (SELECT COUNT(*) FROM student)    AS 학생,
               (SELECT COUNT(*) FROM professor)  AS 교수,
               (SELECT COUNT(*) FROM course)     AS 교과목,
               (SELECT COUNT(*) FROM section)    AS 개설강좌,
               (SELECT COUNT(*) FROM enrollment) AS 수강신청
    """)[0]
    return render_template("index.html", counts=counts)


@app.route("/q1")
def q1_timetable():
    """Q1. 학생별 학기 시간표"""
    terms = term_options()
    sid = request.args.get("sid", "")
    term_value, year, term = parse_term(request.args.get("yt"), terms)

    rows, grid = [], {}
    if sid:
        rows = run_query(Q.Q1_TIMETABLE, {"sid": sid, "year": year, "term": term})
        # 목록 결과를 (교시, 요일) 칸에 채워 시간표 표를 만든다
        for r in rows:
            grid[(r["교시"], r["요일"])] = r
    return render_template("q1.html", students=run_query(Q.STUDENTS), terms=terms,
                           sid=sid, term_value=term_value, rows=rows, grid=grid,
                           weekdays=WEEKDAYS, periods=PERIODS, sql=Q.Q1_TIMETABLE)


@app.route("/q2")
def q2_sections():
    """Q2. 학과별 개설 강좌 및 잔여 정원"""
    terms = term_options()
    dept = request.args.get("dept", "")
    term_value, year, term = parse_term(request.args.get("yt"), terms)
    searched = "yt" in request.args

    rows = []
    if searched:
        rows = run_query(Q.Q2_SECTIONS, {"dept": dept or None, "year": year, "term": term})
    return render_template("q2.html", depts=run_query(Q.DEPARTMENTS), terms=terms,
                           dept=dept, term_value=term_value, rows=rows,
                           searched=searched, sql=Q.Q2_SECTIONS)


@app.route("/q3")
def q3_professors():
    """Q3. 교수별 담당 강좌·수강 학생 수"""
    terms = term_options()
    term_value, year, term = parse_term(request.args.get("yt"), terms)
    searched = "yt" in request.args

    summary, detail = [], []
    if searched:
        params = {"year": year, "term": term}
        summary = run_query(Q.Q3_SUMMARY, params)
        detail = run_query(Q.Q3_DETAIL, params)
    return render_template("q3.html", terms=terms, term_value=term_value,
                           summary=summary, detail=detail, searched=searched,
                           sql=Q.Q3_SUMMARY + "\n-- 강좌별 상세\n" + Q.Q3_DETAIL)


@app.route("/q4")
def q4_transcript():
    """Q4. 학생별 성적표 및 학기 평점"""
    sid = request.args.get("sid", "")
    report, gpa = [], []
    if sid:
        report = run_query(Q.Q4_REPORT, {"sid": sid})
        gpa = run_query(Q.Q4_GPA, {"sid": sid})
    return render_template("q4.html", students=run_query(Q.STUDENTS), sid=sid,
                           report=report, gpa=gpa,
                           sql=Q.Q4_REPORT + "\n-- 학기 평점 + 전체 평점\n" + Q.Q4_GPA)


@app.route("/q5")
def q5_prerequisites():
    """Q5. 교과목별 권장 선수과목"""
    course = request.args.get("course", "")
    sid = request.args.get("sid", "")
    kw = request.args.get("kw", "").strip()

    prereq, status, found = [], [], []
    if course:
        prereq = run_query(Q.Q5_PREREQ, {"course": course})
        if sid:
            status = run_query(Q.Q5_STATUS, {"course": course, "sid": sid})
    if kw:
        found = run_query(Q.Q5_SEARCH, {"kw": kw})
    return render_template("q5.html", courses=run_query(Q.COURSES),
                           students=run_query(Q.STUDENTS),
                           course=course, sid=sid, kw=kw,
                           prereq=prereq, status=status, found=found,
                           sql=Q.Q5_PREREQ + "\n-- 학생별 이수 여부\n" + Q.Q5_STATUS
                               + "\n-- 과목명 검색\n" + Q.Q5_SEARCH)


if __name__ == "__main__":
    app.run(debug=True)
