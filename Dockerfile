# Smart Timetable AI — Production Dockerfile for Render (includes Tesseract OCR)
FROM python:3.12-slim

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    PIP_NO_CACHE_DIR=1

# System libraries for Tesseract OCR, PyMuPDF/pdfplumber, and PostgreSQL (psycopg2)
RUN apt-get update && apt-get install -y --no-install-recommends \
    tesseract-ocr \
    tesseract-ocr-eng \
    libpq5 \
    gcc \
    libpq-dev \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /app

COPY backend/requirements.txt ./backend/requirements.txt
RUN pip install --upgrade pip && pip install -r backend/requirements.txt

COPY backend ./backend
COPY frontend ./frontend
COPY samples ./samples

RUN mkdir -p /app/backend/uploads

EXPOSE 8000

# Render injects $PORT automatically; single worker prevents duplicate in-process APScheduler jobs
CMD ["sh", "-c", "uvicorn backend.main:app --host 0.0.0.0 --port ${PORT:-8000} --workers 1"]
