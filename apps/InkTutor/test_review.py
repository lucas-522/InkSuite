"""Checks with synthetic strokes and an isolated inbox."""
import base64
from contextlib import redirect_stdout
import hashlib
import io
import json
from pathlib import Path
import sys
from tempfile import TemporaryDirectory
import time
import unittest
from unittest.mock import patch

import bridge
import observe


class Reviews(unittest.TestCase):
    def setUp(self):
        temp = TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.base = b = Path(temp.name)
        self.draft = b/'scratch.json'
        (b/'questions').mkdir()
        (b/'reviews').mkdir()
        self.put_stroke(100)
        for module, overrides in [
            (bridge, dict(p=b)), (observe, dict(p=b, src=self.draft, last=b/'.ink-state'))
        ]:
            patcher=patch.multiple(module, **overrides)
            patcher.start()
            self.addCleanup(patcher.stop)
        (b/'notes.json').write_text('{"items":[{"title":"old","body":"history"}]}')

    def put_stroke(self, x):
        self.draft.write_text(json.dumps({'strokes':[{'p':[[x,77],[x+2,79]],'w':2}]}))

    def observe(self, *opts):
        output = io.StringIO()
        with redirect_stdout(output), patch.object(sys, 'argv', ['observe.py','0']+list(opts)):
            observe.run()
        return output.getvalue()

    def tap(self, millis, latest=True, suffix='AB12AA12'):
        ident='look-'+str(millis)+'-'+suffix
        file=self.base/'reviews'/(ident+'.png')
        if latest:
            file.with_suffix('.stamp').write_text(hashlib.sha256(self.draft.read_bytes()).hexdigest())
        file.write_bytes(b'frozen')
        return ident

    def auto_ms(self):
        self.assertIn('INK_PNG',self.observe())
        return json.loads((self.base/'.ink-auto').read_text())['ms']

    def notes(self):
        return json.loads((self.base/'notes.json').read_text())['items']

    def test_auto_then_tap_silent(self):
        ident = self.tap(self.auto_ms()+499)
        msg = self.observe()
        self.assertIn('已合并',msg)
        self.assertNotIn('INK_PNG',msg)
        self.assertIn('INK_PNG',self.observe('--force'))
        self.assertEqual(len(self.notes()),1)
        bridge.reply('review',bridge.ACK,[ident])
        self.assertEqual(self.notes()[-1]['body'],'看过了，继续。')
        self.assertFalse(list((self.base/'reviews').iterdir()))
        self.assertFalse(self.observe())

    def test_auto_then_tap_with_comment(self):
        ident=self.tap(self.auto_ms()+110)
        bridge.reply('note','check sign',[])
        self.assertEqual(self.notes()[-1]['request_id'],ident)
        self.assertFalse(bridge.check())

    def test_changed_stroke_within_window(self):
        ms=self.auto_ms()
        self.put_stroke(130)
        ident=self.tap(ms+20)
        self.assertFalse(bridge.check()[0]['reuse_auto'])
        self.assertIn('INK_PNG',self.observe())
        bridge.reply('review',bridge.ACK,[ident])
        self.assertFalse(self.observe())

    def test_tap_then_auto(self):
        ident=self.tap(int(time.time()*1000))
        self.assertIn('INK_PNG',self.observe())
        bridge.reply('review',bridge.ACK,[ident])
        self.assertFalse(self.observe())
        self.put_stroke(250)
        self.assertIn('INK_PNG',self.observe())

    def test_no_merge_at_half_second_and_separate_ids(self):
        ms=self.auto_ms()
        for delay in (500,1020):
            ident=self.tap(ms+delay)
            self.assertIn('INK_PNG',self.observe())
            self.assertTrue(bridge.reply('review',bridge.ACK,[ident]))
        self.assertEqual([i['body'] for i in self.notes()],[ 'history',bridge.ACK,bridge.ACK ])
        with self.assertRaises(ValueError):
            bridge.reply('retry',bridge.ACK,[ident])

    def test_scroll_to_old_proof_leaves_new_ink_for_auto(self):
        ident=self.tap(int(time.time()*1000),latest=False)
        msg=self.observe()
        self.assertEqual(base64.b64decode(msg.split('INK_PNG ')[-1]),b'frozen')
        bridge.reply('review',bridge.ACK,[ident])
        self.assertIn('INK_PNG',self.observe())

    def test_new_draft_does_not_replace_saved_snapshot(self):
        ident=self.tap(int(time.time()*1000))
        self.put_stroke(70)
        self.assertIn(base64.b64encode(b'frozen').decode(), self.observe())
        bridge.reply('review',bridge.ACK,[ident])
        self.assertIn('INK_PNG',self.observe())

    def test_question_and_manual_are_independent(self):
        question=self.base/'questions'/'question.txt'
        question.write_text('why?')
        ident=self.tap(int(time.time()*1000))
        self.assertIn('INK_PNG',self.observe())
        bridge.reply('review',bridge.ACK,[ident])
        self.assertIn('why?',self.observe())
        bridge.reply('reply','because',['question'])
        self.assertTrue(question.with_suffix('.answered').exists())
        self.assertFalse(bridge.check())

    def test_manual_text_never_reads_draft(self):
        (self.base/'questions'/'text.txt').write_text('hint?')
        with patch.object(observe, 'snapshot', side_effect=AssertionError('unexpected draft access')):
            output = self.observe('--manual')
        self.assertIn('hint?', output)
        self.assertNotIn('INK_PNG', output)

    def test_keep_pending_if_reply_cannot_be_saved(self):
        ident=self.tap(int(time.time()*1000))
        with patch.object(bridge,'publish',side_effect=OSError('write')):
            with self.assertRaises(OSError):
                bridge.reply('review',bridge.ACK,[ident])
        self.assertEqual(bridge.check()[0]['id'],ident)
        self.assertEqual(len(self.notes()),1)

    def test_no_automatic_receipts(self):
        self.assertIn('INK_PNG',self.observe())
        self.assertEqual(self.notes(),[{'title':'old','body':'history'}])
        self.assertEqual(self.observe(),'')
        bridge.reply('m','a',[])
        self.assertFalse(bridge.reply('m','a',[]))
        self.assertEqual(len(self.notes()),2)

if __name__ == '__main__':
    unittest.main()
