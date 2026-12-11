-- 教材用の架空データ（実在の人物・会社とは関係ありません）
-- 設定不備（教材）：サテライト側の DB が、アプリでは使わない連絡先・住所・生年月日まで持っている
CREATE TABLE lab_members (
    member_no      INTEGER PRIMARY KEY,
    nickname       TEXT NOT NULL,
    point_balance  INTEGER NOT NULL,
    full_name      TEXT NOT NULL,
    email          TEXT NOT NULL,
    phone          TEXT NOT NULL,
    address        TEXT NOT NULL,
    birth_date     DATE NOT NULL
);

INSERT INTO lab_members VALUES
 (1001, 'たろう',   1200, '山田 太郎', 'taro.yamada@example.invalid',  '090-0000-0011', '東京都サンプル区1-1-1', '1990-04-01'),
 (1002, 'はなこ',    800, '佐藤 花子', 'hanako.sato@example.invalid',  '090-0000-0022', '東京都サンプル区2-2-2', '1992-08-15'),
 (1003, 'いちろう',  350, '鈴木 一郎', 'ichiro.suzuki@example.invalid', '090-0000-0033', '東京都サンプル区3-3-3', '1988-12-24');

CREATE TABLE lab_point_history (
    history_id  SERIAL PRIMARY KEY,
    member_no   INTEGER NOT NULL REFERENCES lab_members(member_no),
    delta       INTEGER NOT NULL,
    reason      TEXT NOT NULL
);
INSERT INTO lab_point_history (member_no, delta, reason) VALUES
 (1001, 1200, 'サンプル付与'), (1002, 800, 'サンプル付与'), (1003, 350, 'サンプル付与');

CREATE ROLE lab_app LOGIN PASSWORD 'lab_app_demo_pass';
GRANT SELECT ON ALL TABLES IN SCHEMA public TO lab_app;
