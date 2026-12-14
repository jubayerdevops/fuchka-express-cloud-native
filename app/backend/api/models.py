from django.db import models


class Visit(models.Model):
    """One row per page load: proves the backend really talks to Postgres."""

    created_at = models.DateTimeField(auto_now_add=True)
