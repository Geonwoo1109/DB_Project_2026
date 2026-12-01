# 데이터베이스 접속 설정
# 본인 PC의 MySQL 설정에 맞게 값을 바꾼다. (기본값: 포트 3306, root / root)
# 환경 변수 DB_HOST, DB_PORT, DB_USER, DB_PASSWORD 가 있으면 그 값을 우선 사용한다.
import os

DB_CONFIG = {
    "host": os.environ.get("DB_HOST", "localhost"),
    "port": int(os.environ.get("DB_PORT", "3306")),
    "user": os.environ.get("DB_USER", "root"),
    "password": os.environ.get("DB_PASSWORD", "root"),
    "database": "univ_enroll",
    "charset": "utf8mb4",
}
