import os

from django.db import connection
from django.http import JsonResponse

from .models import Visit

VERSION = os.environ.get("APP_VERSION", "dev")
# "Kubernetes 🚀" on the cluster, "Docker Compose 🐳" on the old single server
SERVED_FROM = os.environ.get("SERVED_FROM", "Docker Compose 🐳")

SHOP = {
    "shop": "Fuchka Express",
    "owner": "Jubayer",
    "flavor": "Jubayer's Tea Adda ☕",
    "tagline": "Crispy fuchka, a cup of malai cha and endless adda.",
    "menu": [
        {"name": "Malai Cha Fuchka", "desc": "Creamy malai cha poured into crispy puri", "price": 60},
        {"name": "Lebu Cha Fuchka", "desc": "Lemon tea tetul pani with a ginger kick", "price": 50},
        {"name": "Masala Adda Plate", "desc": "10 fuchka, masala cha, extra chatpati", "price": 90},
        {"name": "Rong Cha Classic", "desc": "Plain fuchka with a hot cup of rong cha", "price": 40},
    ],
}


def health(request):
    """Health endpoint for Jenkins and Zabbix: 200 only when the database answers."""
    try:
        with connection.cursor() as cursor:
            cursor.execute("SELECT 1")
        return JsonResponse({"status": "ok", "db": "ok", "version": VERSION})
    except Exception as exc:  # database down / unreachable
        return JsonResponse({"status": "down", "db": "error", "error": str(exc), "version": VERSION}, status=503)


def info(request):
    """Shop data for the frontend. Every call stores a visit in Postgres."""
    Visit.objects.create()
    return JsonResponse({**SHOP, "visits": Visit.objects.count(), "version": VERSION, "served_from": SERVED_FROM})
