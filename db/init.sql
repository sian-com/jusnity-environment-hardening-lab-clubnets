-- 教材用の架空データ（実在の人物・会社とは関係ありません）
-- 修正：サテライト側 DB には、ポイント照会に要る項目（会員番号・ニックネーム・残高）だけを持つ。
-- 氏名・メール・電話・住所・生年月日は持たない（必要なら本体側でだけ管理する想定）。
CREATE TABLE lab_members (
    member_no      INTEGER PRIMARY KEY,
    nickname       TEXT NOT NULL,
    point_balance  INTEGER NOT NULL
);

INSERT INTO lab_members VALUES
 (1001, 'たろう',   1200),
 (1002, 'はなこ',    800),
 (1003, 'いちろう',  350);

CREATE TABLE lab_point_history (
    history_id  SERIAL PRIMARY KEY,
    member_no   INTEGER NOT NULL REFERENCES lab_members(member_no),
    delta       INTEGER NOT NULL,
    reason      TEXT NOT NULL
);
INSERT INTO lab_point_history (member_no, delta, reason) VALUES
 (1001, 1200, 'サンプル付与'), (1002, 800, 'サンプル付与'), (1003, 350, 'サンプル付与');

CREATE ROLE lab_app LOGIN PASSWORD 'lab_app_demo_pass';
GRANT SELECT ON lab_members, lab_point_history TO lab_app;
