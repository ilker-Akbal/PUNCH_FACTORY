"""Exercise real boot orchestration without Xcode, credentials or user devices."""
from contextlib import redirect_stdout
import io
import json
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

    def exercise(self, failure=None):
        with patch.object(sim, 'OUT', self.out), patch.object(sim, 'sim', self.invoke), \
                patch.object(sim, 'execute', side_effect=failure) as execute, redirect_stdout(io.StringIO()):
            self.execute = execute
            sim.run()

    def record(self, family, attempt):
        return json.loads((self.out / f'{family}-boot-{attempt}.json').read_text())

    def test_recover_once_and_preserve_order_and_evidence(self):
        self.failures = {(1, 'bootstatus')}
        self.exercise()
        first, second, ipad = self.devices
        self.assertEqual([c.args for c in self.execute.call_args_list], [
            (second, 'tr', 'iPhone'), (second, 'en', 'iPhone'), (ipad, 'tr', 'iPad'), (ipad, 'en', 'iPad')])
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
        steps = ('home tutorial result factory customize factory_after collection shop_coins '
                 'shop_diamonds level35 trial rescue rescued line_quote line_upgraded level201 '
                 'level300 shipment puzzle pause loss hint accessible relaunch restored complete').split()
        records = []
        for i, step in enumerate(steps):
            completed = [0,0,1,1,1,1,1,1,1,34,34,34,34,34,34,200,299][i] if i<17 else 5
            coins = [0,0,100,100,100,0,0,0,0,3300,3300,3300,3300,3300,3100,19900,29800][i] if i<17 else 400
            diamonds = {0:8,1:8,34:20,200:88,299:126,5:10}[completed] if i<21 else 7
            stock = {0:(0,0),1:(0,0),5:(1,0),34:(3,3),200:(20,20),299:(30,29)}[completed]
            journal = [['press',100,0,0]] if i>=5 else []
            if 10<=i<=12:
                journal.append(['trial',0,0,1])
                stock = (2,3)
            if step=='rescued':
                journal.append(['rescue',0,0,1])
                stock = (2,2)
            if step=='line_upgraded':
                journal.append(['upgrade',200,0,0])
            records.append(dict(step=step, sequence=i+1 if i<24 else i-23, schema=7, failed=False,
                checks=[dict(passed=True)], obsolete=[], completed=completed, journal=journal,
                large=13<=i<=16 or i>=22, belt=int(step=='line_upgraded'), coins=coins,
                trial=stock[0],rescue=stock[1],diamonds=diamonds,level=completed+1,screen='game'))
        return records

    def test_contract(self):
        self.assertEqual(len(sim.CORE),21)
        records=self.records()
        sim.verify_records(records)
        for invalid in [records[:18],records[1:],records[:-1],records[:12]+records[17:]]:
            with self.assertRaises(sim.SimError):
                sim.verify_records(invalid)

    def test_wrong_currency_stock_and_unverified_steps(self):
        for index,key,value in [(2,'coins',0),(11,'trial',3),(12,'rescue',3),(14,'journal',[]),
                                (16,'level',301),(21,'diamonds',9),(24,'sequence',25),
                                (3,'obsolete',['Info']),(0,'checks',[dict(passed=False)])]:
            rows=self.records()
            rows[index][key]=value
            with self.subTest(step=rows[index]['step']), self.assertRaises(sim.SimError):
                sim.verify_records(rows)


if __name__ == '__main__':
    unittest.main(verbosity=2)
