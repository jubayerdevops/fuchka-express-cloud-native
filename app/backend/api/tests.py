from django.test import TestCase


class TeaAddaApiTests(TestCase):
    def test_health_is_ok(self):
        response = self.client.get("/api/health/")
        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.json()["db"], "ok")

    def test_info_shows_owner_and_flavor(self):
        data = self.client.get("/api/info/").json()
        self.assertEqual(data["owner"], "Jubayer")
        self.assertIn("Tea Adda", data["flavor"])
        self.assertGreater(len(data["menu"]), 0)
        self.assertIn("served_from", data)

    def test_visits_are_counted_in_the_database(self):
        self.client.get("/api/info/")
        data = self.client.get("/api/info/").json()
        self.assertEqual(data["visits"], 2)
