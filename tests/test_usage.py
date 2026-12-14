"""Checks usage.parse() on sample API payloads. Run: python3 -m unittest discover tests"""
import datetime as dt
import os
import sys
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(__file__), "..", "contents", "code"))
import usage  # noqa: E402


def in_hours(h):
    return (dt.datetime.now(dt.timezone.utc) + dt.timedelta(hours=h)).isoformat()


class ParseTest(unittest.TestCase):
    def test_limits_pace_and_fable(self):
        out = usage.parse({
            "limits": [
                {"kind": "session", "percent": 11, "percent_precise": 10.6, "resets_at": in_hours(2)},
                # 84h left = half the week gone; 60% used = 10 points over pace
                {"kind": "weekly_all", "percent": 60, "resets_at": in_hours(84)},
                {"kind": "weekly_fable", "percent": 30, "resets_at": in_hours(84)},
                {"kind": "weekly_opus", "percent": 5, "resets_at": in_hours(84)},
            ],
            "seven_day_breakdown": {"rows": [{"display_name": "Chats", "percent_of_limit": 7},
                                             {"display_name": "Other", "percent_of_limit": 0}]},
        })
        self.assertEqual(out["session"]["percent"], 11)
        self.assertEqual(out["weekly"]["hours_left"], 84.0)
        self.assertEqual(out["pace"], 10)
        self.assertEqual(out["fable"]["label"], "Fable (week)")
        self.assertEqual([m["kind"] for m in out["models"]], ["weekly_opus"])
        self.assertEqual(out["breakdown"], [{"name": "Chats", "percent": 7}])

    def test_old_payload_without_reset_time_has_no_pace(self):
        # Regression: the fallback path used to store hours_left=-0.0, which passed the >= 0 check.
        out = usage.parse({"five_hour": {"utilization": 3}, "seven_day": {"utilization": 40}})
        self.assertEqual(out["session"]["percent"], 3)
        self.assertEqual(out["weekly"]["hours_left"], -1)
        self.assertIsNone(out["pace"])

    def test_empty_payload(self):
        out = usage.parse({})
        self.assertIsNone(out["session"])
        self.assertIsNone(out["pace"])
        self.assertEqual(out["models"], [])


if __name__ == "__main__":
    unittest.main()
