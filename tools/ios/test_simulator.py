"""Exercise real boot orchestration without Xcode, credentials or user devices."""
from contextlib import redirect_stdout
import io
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch
import uuid

import simulator as sim


class BootChecks(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.out = Path(folder.name)
        self.devices = []
        self.calls = []
        self.failures = set()
        self.runtime = 'com.apple.CoreSimulator.SimRuntime.iOS-26-5'

    def invoke(self, *args, **kwargs):
        self.calls.append(args)
        if args[:2] == ('list', 'runtimes'):
            types = [dict(name=n, identifier=n) for n in ('iPhone 17 Pro Max', 'iPad Pro 13-inch')]
            return json.dumps(dict(runtimes=[dict(identifier=self.runtime, name='iOS 26.5',
                              version='26.5', isAvailable=True, supportedDeviceTypes=types)]))
        if args[0] == 'create':
            self.devices.append(str(uuid.uuid4()))
            return self.devices[-1]
        if args[:2] == ('list', 'devices'):
            row = dict(udid=self.devices[-1], state='Booted', isAvailable=True)
            return json.dumps(dict(devices={self.runtime: [row]}))
        if args[0] in ('shutdown', 'delete', 'boot', 'bootstatus', 'listapps', 'io'):
            self.assertEqual(args[1], self.devices[-1])
        if (len(self.devices), args[0]) in self.failures:
            raise sim.SimError('simulated timeout')
        return 'inventory' if args[0] == 'listapps' else ''

    def exercise(self, failure=None, argv=()):
        with patch.object(sim, 'OUT', self.out), patch.object(sim, 'sim', self.invoke), \
                patch.object(sim, 'execute', side_effect=failure) as execute, \
                patch.object(sim, 'protected_session') as protected, redirect_stdout(io.StringIO()):
            self.protected = protected
            self.execute = execute
            self.result = self.out / 'result.txt'
            with patch.dict(os.environ, GITHUB_OUTPUT=str(self.result), GITHUB_SHA='a' * 40):
                sim.main(argv)

    def test_tr_is_focused_and_cannot_unlock_signing(self):
        self.exercise(argv=['--iphone-tr'])
        self.assertEqual(len(self.devices), 1)
        self.execute.assert_called_once_with(self.devices[0], 'tr', 'iPhone')
        self.assertEqual([call.args for call in self.protected.call_args_list],
                         [(self.devices[0], 'tr', 'iPhone', age) for age in ('unknown', 'child', 'teen')])
        self.assertFalse(self.result.exists())

    def test_two_jobs_cover_the_original_matrix(self):
        records = []
        for family in ('iPhone', 'iPad'):
            self.exercise(argv=['--family', family])
            self.assertEqual(self.result.read_text().splitlines(), ['coverage=' + family + '-tr-en-' + 'a' * 40])
            self.result.unlink()
            device = self.devices[-1]
            self.assertEqual([c.args for c in self.execute.call_args_list],
                             [(device, locale, family) for locale in ('tr', 'en')])
            records += [c.args[1:] for c in self.protected.call_args_list]
        self.assertEqual(records, [(locale, family, age) for family in ('iPhone', 'iPad')
                                   for locale in ('tr', 'en') for age in ('unknown', 'child', 'teen')])
        self.assertEqual(len(self.devices), 2)

    def test_partial_failure_has_no_coverage_output(self):
        with self.assertRaises(sim.SimError):
            self.exercise([None, sim.SimError('second locale')], ['--family', 'iPad'])
        self.assertFalse(self.result.exists())

    def test_missing_protected_profile_cannot_unlock_device(self):
        with patch.object(sim, 'run', return_value=[('iPhone', 'tr', 'adult')]), \
                self.assertRaisesRegex(sim.SimError, 'Incomplete simulator coverage'):
            sim.main(['--family', 'iPhone'])

    def record(self, family, attempt):
        return json.loads((self.out / f'{family}-boot-{attempt}.json').read_text())

    def test_recover_once_and_preserve_order_and_evidence(self):
        self.failures = {(1, 'bootstatus')}
        self.exercise()
        first, second, ipad = self.devices
        self.assertEqual([c.args for c in self.execute.call_args_list], [
            (second, 'tr', 'iPhone'), (second, 'en', 'iPhone'), (ipad, 'tr', 'iPad'), (ipad, 'en', 'iPad')])
        self.assertEqual([c.args for c in self.protected.call_args_list],
                         [(*c.args,group) for c in self.execute.call_args_list for group in ('unknown','child','teen')])
        failed = self.record('iPhone', 1)
        self.assertEqual(failed['failed_stage'], 'bootstatus')
        self.assertTrue(failed['failure_state']['responding'] and failed['deleted'])
        self.assertEqual(self.record('iPhone', 2)['stage'], 'ready')
        i = self.calls.index(('bootstatus', first, '-b'))
        self.assertEqual(self.calls[i+1][:2], ('list', 'devices'))
        self.assertEqual([c for c in self.calls if c[0] == 'delete'], [('delete', d) for d in self.devices])
        self.assertLess(self.calls.index(('delete', first)), self.calls.index(('boot', second)))

    def test_stop_after_two_timeouts(self):
        self.failures = {(1, 'bootstatus'), (2, 'bootstatus')}
        with self.assertRaises(sim.SimError):
            self.exercise()
        self.assertEqual(len(self.devices), 2)
        self.execute.assert_not_called()
        for n in (1, 2):
            self.assertEqual(self.record('iPhone', n)['failed_stage'], 'bootstatus')

    def test_booted_is_insufficient_and_retry_is_shared(self):
        self.failures = {(1, 'listapps'), (3, 'bootstatus')}
        with self.assertRaises(sim.SimError):
            self.exercise()
        self.assertEqual(self.record('iPhone', 1)['failed_stage'], 'listapps')
        self.assertEqual(len(self.devices), 3)
        self.assertEqual(self.execute.call_count, 2)

    def test_ipad_can_use_an_unused_retry(self):
        self.failures = {(2, 'bootstatus')}
        self.exercise()
        self.assertEqual(self.record('iPad', 1)['failed_stage'], 'bootstatus')
        self.assertEqual(self.record('iPad', 2)['stage'], 'ready')
        self.assertEqual(self.execute.call_count, 4)

    def test_refuse_unscoped_cleanup(self):
        with patch.object(sim, 'OUT', self.out), patch.object(sim, 'sim', return_value='all') as call, \
                redirect_stdout(io.StringIO()), self.assertRaisesRegex(sim.SimError, 'identifier'):
            with sim.ready_device('iPhone', dict(device_type='phone', runtime=self.runtime), True):
                self.fail('invalid UDID was accepted')
        call.assert_called_once_with('create', 'PF-iPhone', 'phone', self.runtime)

    def test_failed_cleanup_blocks_recreation(self):
        self.failures = {(1, 'bootstatus'), (1, 'delete')}
        with self.assertRaises(sim.SimError):
            self.exercise()
        self.assertEqual(len(self.devices), 1)
        self.assertIn('cleanup_error', self.record('iPhone', 1))

    def test_failed_install_is_not_a_boot_retry(self):
        with self.assertRaisesRegex(sim.SimError, 'install'):
            self.exercise(sim.SimError('install failed'))
        self.assertEqual(len(self.devices), 1)
        self.assertEqual(self.calls[-1], ('delete', self.devices[0]))

    def test_timeout_keeps_partial_output_and_reaps_process(self):
        # Replace xcrun only, exercising the production timeout and log filtering.
        popen = subprocess.Popen
        children = []

        def start(cmd, **kwargs):
            self.assertTrue(kwargs['start_new_session'])
            script = "import time; print('Waiting on System App', flush=True); print('password=hidden', flush=True); time.sleep(45)"
            children.append(popen([sys.executable, '-c', script], **kwargs))
            return children[0]

        trace = []
        with patch.object(sim.subprocess, 'Popen', start), self.assertRaisesRegex(sim.SimError, 'timeout'):
            sim.sim('bootstatus', 'synthetic', '-b', timeout=2, trace=trace)
        self.assertTrue(trace[0]['timeout'])
        self.assertEqual(trace[0]['stdout'], 'Waiting on System App')
        self.assertIsNotNone(children[0].poll())


class LaunchChecks(unittest.TestCase):
    def test_slow_gl_start_waits_for_real_game_marker(self):
        with tempfile.TemporaryDirectory() as d:
            dest = Path(d)
            marker = dest/'pf-ios-check.json'
            (dest/'error0.log').write_text('Setting up an OpenGL ES 3.0 context.')
            with patch.object(sim.time,'monotonic',side_effect=[0,1,1,465,465]), \
                    patch.object(sim.time,'sleep',side_effect=lambda _: marker.write_text('{}')), redirect_stdout(io.StringIO()):
                self.assertEqual(sim.wait_first_check(dest,dest,0),marker)
            data = json.loads((dest/'launch0.json').read_text())
            self.assertTrue(data['open_gl_started'] and data['marker_seen'] and data['elapsed']==465)

    def test_no_marker_cannot_succeed(self):
        with tempfile.TemporaryDirectory() as d, redirect_stdout(io.StringIO()):
            for index,limit in [(0,900),(1,420)]:
                with patch.object(sim.time,'monotonic',side_effect=[0,1,1,limit]), \
                        patch.object(sim.time,'sleep'), self.assertRaises(TimeoutError):
                    sim.wait_first_check(Path(d),Path(d),index)
                self.assertFalse(json.loads((Path(d)/f'launch{index}.json').read_text())['marker_seen'])


class InstallChecks(unittest.TestCase):
    def test_slow_install_must_finish_and_provide_a_container(self):
        with tempfile.TemporaryDirectory() as d:
            dest = Path(d)
            with patch.object(sim,'sim',side_effect=['',d]) as command:
                self.assertEqual(sim.install_app('ours',dest),dest)
                self.assertEqual(command.call_args_list[0].args,('install','ours',sim.APP))
                self.assertEqual(command.call_args_list[0].kwargs['timeout'],600)
                self.assertEqual(command.call_args_list[1].args,('get_app_container','ours',sim.BUNDLE,'data'))
            with patch.object(sim,'sim',side_effect=['','']), self.assertRaises(sim.SimError):
                sim.install_app('ours',dest)

    def test_timed_out_install_records_once_and_stops(self):
        def timeout(*args, **kwargs):
            kwargs['trace'].append({'command':'install','timeout':True})
            raise sim.SimError('install timeout')
        with tempfile.TemporaryDirectory() as d, patch.object(sim,'sim',side_effect=timeout) as command:
            with self.assertRaisesRegex(sim.SimError,'install timeout'):
                sim.install_app('ours',Path(d))
            self.assertEqual(command.call_count,1)
            self.assertEqual(json.loads((Path(d)/'install.json').read_text()),[{'command':'install','timeout':True}])


class CheckpointTests(unittest.TestCase):
    def records(self):
        # Independent checkpoints for the simulator-only profile branches.
        steps = ('home tutorial result factory city factory_after collection shop_coins '
                 'shop_diamonds level35 trial rescue rescued night_track city_quote city_upgraded practice41 practice81 level201 '
                 'level300 milestone puzzle pause loss hint accessible relaunch restored complete').split()
        records = []
        for i, step in enumerate(steps):
            completed = [0,0,1,1,1,1,1,1,1,34,34,34,34,15,34,34,40,80,200,299][i] if i<20 else 5
            coins = completed*100 - {'city_upgraded':300,'night_track':1500}.get(step,0)
            diamonds = {0:8,1:8,15:14,34:20,40:24,80:40,200:88,299:126,5:10}[completed] if i<24 else 7
            stock = (3,3) if 9<=i<=12 else (0,0)
            journal = []
            if 10<=i<=12:
                journal.append(['trial',0,0,1])
                stock = (2,3)
            if step=='rescued':
                journal.append(['rescue',0,0,1])
                stock = (2,2)
            records.append(dict(step=step, sequence=i+1 if i<27 else i-26, schema=7, failed=False,
                checks=[dict(passed=True)], obsolete=[], completed=completed, journal=journal,
                large=13<=i<=19 or i>=25, belt=0, coins=coins,
                trial=stock[0],rescue=stock[1],diamonds=diamonds,level=completed+1,
                screen='practice' if step.startswith('practice') else 'factory' if step=='night_track' else 'game'))
        records.insert(9, dict(records[8],step='shop_remove',sequence=10))
        for r in records[10:28]:
            r['sequence']+=1
        return records

    def test_contract(self):
        self.assertEqual(len(sim.CORE),21)
        records=self.records()
        sim.verify_records(records)
        for invalid in [records[:18],records[1:],records[:-1],records[:12]+records[17:]]:
            with self.assertRaises(sim.SimError):
                sim.verify_records(invalid)

    def test_wrong_currency_stock_and_unverified_steps(self):
        for index,key,value in [(2,'coins',0),(11,'trial',3),(12,'rescue',3),(13,'coins',500),(13,'screen','home'),(15,'coins',3400),
                                (16,'screen','game'),(19,'level',301),(24,'diamonds',9),(27,'sequence',28),
                                (3,'obsolete',['Info']),(0,'checks',[dict(passed=False)])]:
            rows=self.records()
            if index>=9:index+=1
            rows[index][key]=value
            with self.subTest(step=rows[index]['step']), self.assertRaises(sim.SimError):
                sim.verify_records(rows)


class PrivacyChecks(unittest.TestCase):
    def test_early_requests_and_missing_relaunch_probe(self):
        for i in range(2):
            for audience in ("child","teen","unknown"):
                waiting = audience == "unknown"
                taps = ["required","blocked","paused","resumed"] if waiting else ["home","store","paused","resumed","game"]
                if not i:
                    taps.append("undecided")
                row=dict(step="protected_reopen" if i else "protected_first",screen="age" if waiting else "game",language="tr",
                         audience=audience,large=True,failed=False,checks=[{"passed":True}],
                         events=[["store","ready"]],probes={k:dict(authStart=0,adsStart=0,adRequest=0,consent=0) for k in taps})
                sim.verify_protected(row,audience,"tr",i)
                with self.assertRaises(sim.SimError):
                    sim.verify_protected(dict(row,screen="game" if waiting else "age"),audience,"tr",i)
                for counts in row['probes'].values():
                    for key in counts:
                        counts[key]=1
                        with self.assertRaises(sim.SimError):sim.verify_protected(row,audience,"tr",i)
                        counts[key]=0
                with self.assertRaises(sim.SimError):
                    sim.verify_protected(dict(row,events=[['ads','initialized']]),audience,'tr',i)
                del row['probes']['resumed']
                with self.assertRaises(sim.SimError):sim.verify_protected(row,audience,"tr",i)


if __name__ == '__main__':
    unittest.main(verbosity=2)
