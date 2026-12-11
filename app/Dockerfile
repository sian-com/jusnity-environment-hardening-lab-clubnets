FROM python:3.12-slim

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1

RUN groupadd -r -g 10001 labapp && useradd -r -u 10001 -g labapp -s /usr/sbin/nologin -d /nonexistent labapp

WORKDIR /app
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt

# コードは root 所有のまま（実行ユーザーからは読むだけ）
COPY main.py .
COPY vendor ./vendor

# 修正：root ではなく専用の一般ユーザーで動かす
USER 10001:10001
EXPOSE 8000
CMD ["python3", "main.py"]
