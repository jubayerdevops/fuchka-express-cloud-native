FROM python:3.12-slim

ENV PYTHONDONTWRITEBYTECODE=1 PYTHONUNBUFFERED=1
WORKDIR /app

COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt

COPY . .
RUN useradd --system app && chown -R app /app
USER app

EXPOSE 8000
# Run database migrations, then start the app server on port 8000
CMD ["sh", "-c", "python manage.py migrate --noinput && exec gunicorn teaadda.wsgi:application --bind 0.0.0.0:8000 --workers 2 --access-logfile -"]
