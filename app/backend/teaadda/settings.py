"""Django settings for the Tea Adda backend. Everything secret comes from environment variables."""
import os
import secrets
from pathlib import Path

BASE_DIR = Path(__file__).resolve().parent.parent

# No sessions or logins in this API, so a random key per start is fine.
SECRET_KEY = os.environ.get("DJANGO_SECRET_KEY") or secrets.token_urlsafe(50)
DEBUG = os.environ.get("DJANGO_DEBUG") == "1"
ALLOWED_HOSTS = ["*"]

INSTALLED_APPS = ["api"]
MIDDLEWARE = ["django.middleware.common.CommonMiddleware"]
ROOT_URLCONF = "teaadda.urls"
WSGI_APPLICATION = "teaadda.wsgi.application"

if os.environ.get("DB_ENGINE") == "sqlite":
    # Used by the Test stage in Jenkins (no Postgres needed)
    DATABASES = {
        "default": {"ENGINE": "django.db.backends.sqlite3", "NAME": BASE_DIR / "test.sqlite3"}
    }
else:
    DATABASES = {
        "default": {
            "ENGINE": "django.db.backends.postgresql",
            "HOST": os.environ.get("DB_HOST", "db"),
            "PORT": os.environ.get("DB_PORT", "5432"),
            "NAME": os.environ.get("DB_NAME", "teaadda"),
            "USER": os.environ.get("DB_USER", "teaadda"),
            "PASSWORD": os.environ.get("DB_PASSWORD", ""),
            "OPTIONS": {"connect_timeout": 3},
        }
    }

DEFAULT_AUTO_FIELD = "django.db.models.BigAutoField"
USE_TZ = True
TIME_ZONE = "Asia/Dhaka"
