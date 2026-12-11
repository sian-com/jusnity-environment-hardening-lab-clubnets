"""教材用のサテライト型ポイント照会アプリ（架空データ・学習用）。"""
import json
import os
import platform
import re
import shutil
import sys
import urllib.parse
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "vendor"))

import lab_markup  # noqa: E402
import psycopg  # noqa: E402

SERVICE = "jusnity-lab-satellite"
VARIANT = "hardened-solution"
DATABASE_URL = os.environ["DATABASE_URL"]
PUBLIC_DIR = os.environ.get("LAB_PUBLIC_DIR", "")
SEED_DIR = os.path.join(os.path.dirname(os.path.abspath(__file__)), "seed_public")


def seed_public_dir() -> None:
    """起動時に利用ガイドを公開ディレクトリへ置く（公開ディレクトリを使う構成のときだけ）。"""
    if not PUBLIC_DIR or not os.path.isdir(PUBLIC_DIR):
        return
    for name in os.listdir(SEED_DIR):
        dst = os.path.join(PUBLIC_DIR, name)
        if not os.path.exists(dst):
            shutil.copyfile(os.path.join(SEED_DIR, name), dst)


def db_query(sql: str, params=()):
    with psycopg.connect(DATABASE_URL, connect_timeout=3) as conn:
        return conn.execute(sql, params).fetchall()


class Handler(BaseHTTPRequestHandler):
    server_version = "lab-satellite"
    sys_version = ""

    def log_message(self, fmt, *args):  # アプリ側では記録しない（入口のゲートウェイで記録する前提）
        return

    def send_json(self, code: int, obj) -> None:
        body = json.dumps(obj, ensure_ascii=False).encode("utf-8")
        self.send_response(code)
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def send_html(self, code: int, html_text: str) -> None:
        body = html_text.encode("utf-8")
        self.send_response(code)
        self.send_header("Content-Type", "text/html; charset=utf-8")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def do_GET(self):  # noqa: N802
        u = urllib.parse.urlsplit(self.path)
        path = u.path
        try:
            if path == "/ready":
                n = db_query("SELECT count(*) FROM lab_members")[0][0]
                return self.send_json(200, {"service": SERVICE, "variant": VARIANT, "members_seeded": n})
            if path == "/api/inventory":
                comps = [
                    {"name": "python", "version": platform.python_version()},
                    {"name": "psycopg", "version": psycopg.__version__},
                    {"name": "lab_markup", "version": lab_markup.__version__},
                ]
                return self.send_json(200, {"service": SERVICE, "components": comps})
            m = re.fullmatch(r"/api/members/(\d{1,9})/points", path)
            if m:
                rows = db_query(
                    "SELECT member_no, nickname, point_balance FROM lab_members WHERE member_no = %s",
                    (int(m.group(1)),),
                )
                if not rows:
                    return self.send_json(404, {"error": "not found"})
                no, nick, bal = rows[0]
                return self.send_json(200, {"member_no": no, "nickname": nick, "point_balance": bal})
            if path == "/notices/preview":
                text = urllib.parse.parse_qs(u.query).get("text", [""])[0][:500]
                page = "<!doctype html><meta charset='utf-8'><title>お知らせのプレビュー</title>" + lab_markup.render(text)
                return self.send_html(200, page)
            return self.send_json(404, {"error": "not found"})
        except psycopg.Error:
            return self.send_json(503, {"error": "database unavailable"})


if __name__ == "__main__":
    seed_public_dir()
    ThreadingHTTPServer(("0.0.0.0", 8000), Handler).serve_forever()
