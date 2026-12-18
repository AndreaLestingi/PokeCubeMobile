import datetime as dt
import importlib.util
import pathlib
import unittest
from unittest.mock import patch

p = pathlib.Path(__file__).parents[1] / "scripts" / "team.py"
spec = importlib.util.spec_from_file_location("team", p)
team = importlib.util.module_from_spec(spec)
spec.loader.exec_module(team)

class TestBudget(unittest.TestCase):
    def setUp(self):
        _, self.budget = team.config()
        self.now = dt.datetime(2026, 12, 18, tzinfo=dt.timezone.utc)
        self.usage = {"codex":{"session":20,"weekly":5,"day":1,"recorded":self.now.isoformat()}}
    def test_allowed(self):
        self.assertIsNone(team.usage_problem("codex",self.usage,self.budget,self.now))
    def test_missing(self):
        self.assertIsNotNone(team.usage_problem("claude",self.usage,self.budget,self.now))
    def test_session(self):
        self.usage["codex"]["session"]=60
        self.assertIn("session",team.usage_problem("codex",self.usage,self.budget,self.now))
    def test_weekly(self):
        self.usage["codex"]["weekly"]=15
        self.assertIn("weekly",team.usage_problem("codex",self.usage,self.budget,self.now))
    def test_stale(self):
        self.assertIn("stale",team.usage_problem("codex",self.usage,self.budget,self.now+dt.timedelta(minutes=16)))
    def test_readonly(self):
        with patch.object(team, "cli_prefix", return_value=["codex"]):
            self.assertIn("read-only",team.command("codex","gpt-6-astra","hello",True))
    def test_id(self):
        with self.assertRaises(SystemExit):
            team.checked_id("../escape")

if __name__ == "__main__":
    unittest.main()
