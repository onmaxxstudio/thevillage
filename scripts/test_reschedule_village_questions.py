import unittest
from datetime import datetime, timezone
from reschedule_village_questions import ROOT, COLLECTION, plan, slots, utcstamp
def doc(day, ts, text, **fields):
    return {"name":f"{ROOT}/{COLLECTION}/{day}", "updateTime":"2026-12-26T00:00:00Z",
    "fields":{"status":{"stringValue":"published"}, "publishAt":{"timestampValue":ts}, "question":{"stringValue":text}, **fields}}
class Cadence(unittest.TestCase):
    def test_rebank_and_preserve_ids(self):
        now = datetime(2026,12,26,18,tzinfo=timezone.utc)
        docs = [doc("2026-12-25","2026-12-25T05:00:00Z","Old question"),
                doc("2026-12-26","2026-12-26T05:00:00Z","Current question"),
                doc("2026-12-27","2026-12-27T05:00:00Z","Next question"),
                doc("2026-12-28","2026-12-28T05:00:00Z","Other question")]
        writes, info = plan(docs, now)
        self.assertEqual(info["first_scheduled_dates"],["2026-12-28","2026-12-30","2027-01-01"])
        self.assertEqual(info["old_prompts_rebanked_at_end"],1)
        self.assertEqual(writes[0]["update"]["name"],docs[2]["name"])
        self.assertEqual(writes[0]["updateMask"]["fieldPaths"],["publishAt","scheduledDate","cadenceMigration"])
        self.assertEqual(writes[-1]["update"]["fields"]["question"]["stringValue"],"Old question")
        self.assertFalse(writes[-1]["currentDocument"]["exists"])
        self.assertTrue(all(w["update"]["name"] not in [d["name"] for d in docs[:2]] for w in writes))
    def test_duplicate_old_prompt_not_rebanked(self):
        now = datetime(2026,12,26,18,tzinfo=timezone.utc)
        docs=[doc("2026-12-25","2026-12-25T05:00:00Z","Old"),
              doc("2026-12-26","2026-12-26T05:00:00Z","Current"),
              doc("2026-12-27","2026-12-27T05:00:00Z"," old ")]
        self.assertEqual(plan(docs,now)[1]["old_prompts_rebanked_at_end"],0)
    def test_dst(self):
        g=slots(datetime(2027,3,12,18,tzinfo=timezone.utc))
        self.assertEqual(utcstamp(next(g)),"2027-03-15T04:00:00Z")
    def test_refuse_repeat(self):
        now = datetime(2026,12,26,18,tzinfo=timezone.utc)
        docs=[doc("2026-12-26","2026-12-26T05:00:00Z","Current"),
              doc("2026-12-28","2026-12-28T05:00:00Z","Next",cadenceMigration={"stringValue":"mwf-v1"})]
        with self.assertRaises(ValueError): plan(docs,now)

if __name__ == "__main__": unittest.main()
