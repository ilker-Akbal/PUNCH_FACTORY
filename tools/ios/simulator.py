"""Exercise the simulator build through the game's UI methods on disposable devices."""
from contextlib import contextmanager
import argparse
import json
import os
from pathlib import Path
import signal
import subprocess
import tempfile
import time
import re
import struct
import hashlib

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / 'build/ios/evidence'
APP = ROOT / 'build/ios/simulator/Derived/Build/Products/Release-iphonesimulator/PunchFactory.app'
BUNDLE = json.loads((ROOT / 'native/ios/application.json').read_text())['bundle_id']
BOOT_TIMEOUT = 720
INSTALL_TIMEOUT = 600
FIRST_CHECK_TIMEOUT = 900
CHECK_TIMEOUT = 420


class SimError(RuntimeError):
    pass


def diagnostic(output):
    # Only boot, installation and cleanup commands are traced. Never log the environment, app list or command line.
    safe = []
    for line in output.splitlines():
        if re.search(r'(?i)password|token|secret|private key|authkey|base64|\.p(?:8|12)\b|[a-z0-9+/_=-]{48,}', line):
            continue
        safe.append(line.replace(str(Path.home()), '~'))
    return '\n'.join(safe)[-16384:]


def sim(*args, check=True, timeout=150, trace=None, audience=None):
    start = time.monotonic()
    timed_out = False
    # Separate process group for this invocation only. Files keep partial output
    # even on timeout, without waiting for inherited pipes to close.
    with tempfile.TemporaryFile() as out, tempfile.TemporaryFile() as err:
        env = os.environ.copy()
        env.pop('SIMCTL_CHILD_PF_IOS_AUDIENCE',None)
        if audience is not None:
            if args[0]!='launch' or audience not in ('child','teen','unknown'):
                raise SimError('Unexpected simulator launch variant')
            env['SIMCTL_CHILD_PF_IOS_AUDIENCE']=audience
        proc = subprocess.Popen(['xcrun', 'simctl', *map(str, args)], stdout=out, stderr=err,
                                stdin=subprocess.DEVNULL, start_new_session=True, env=env)
        try:
            proc.wait(timeout=timeout)
        except subprocess.TimeoutExpired:
            timed_out = True
            try:
                if os.name == 'posix':
                    os.killpg(proc.pid, signal.SIGKILL)
                else:
                    proc.kill()
            except ProcessLookupError:
                pass
            proc.wait(timeout=10)
        out.seek(0)
        err.seek(0)
        stdout = out.read().decode(errors='replace').strip()
        if trace is not None:
            trace.append(dict(command=args[0], seconds=round(time.monotonic()-start, 2),
                              exit_code=proc.returncode, timeout=timed_out, limit=timeout,
                              stdout=diagnostic(stdout), stderr=diagnostic(err.read().decode(errors='replace'))))
    if check and (timed_out or proc.returncode):
        reason = f'timeout after {timeout}s' if timed_out else f'exit {proc.returncode}'
        raise SimError(f'simctl {args[0]}: {reason}')
    return stdout


def device_state(runtime, device, *, timeout=45):
    """Probe CoreSimulator via its API, retaining only our device's state."""
    try:
        devices = json.loads(sim('list', 'devices', '--json', timeout=timeout))['devices']
        row = next((d for d in devices.get(runtime, []) if d['udid'].lower() == device.lower()), {})
        return dict(responding=True, present=bool(row), state=row.get('state'),
                    available=row.get('isAvailable', False))
    except (SimError, ValueError, KeyError) as error:
        return dict(responding=False, error=str(error) if isinstance(error, SimError) else 'invalid device list')


@contextmanager
def ready_device(family, selection, retry_available):
    """Allow one fresh device across both families, only before installing the app."""
    attempts = (1, 2) if retry_available else (1,)
    for attempt in attempts:
        evidence = OUT / f'{family}-boot-{attempt}.json'
        report = dict(**selection, attempt=attempt, commands=[])

        def record(stage, **details):
            report.update(stage=stage, **details)
            evidence.write_text(json.dumps(report, indent=2))
            print(f'{family} boot {attempt}: {stage}', flush=True)

        record('create')
        device = sim('create', 'PF-'+family, selection['device_type'], selection['runtime'])
        if not re.fullmatch(r'(?i)[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}', device):
            raise SimError('Invalid device identifier from simctl create')
        trace = report['commands']
        try:
            try:
                record('preflight', udid=device, before=device_state(selection['runtime'], device))
                if not report['before'].get('available'):
                    raise SimError('New device unavailable in CoreSimulator')
                record('boot')
                sim('boot', device, trace=trace, timeout=180)
                record('bootstatus')
                sim('bootstatus', device, '-b', timeout=BOOT_TIMEOUT, trace=trace)
                record('readiness', after=device_state(selection['runtime'], device, timeout=150))
                state = report['after']
                if not state.get('available') or state.get('state') != 'Booted':
                    raise SimError('Device not booted after bootstatus')
                # Require the install service to respond, in addition to bootstatus.
                record('listapps')
                if not sim('listapps', device, timeout=240):
                    raise SimError('No response from application inventory')
            except SimError as error:
                record('failed', failed_stage=report['stage'], error=str(error),
                       failure_state=device_state(selection['runtime'], device))
                sim('io', device, 'screenshot', evidence.with_suffix('.png'), check=False, timeout=30)
                if attempt < attempts[-1]:
                    continue
                raise
            record('ready')
            # Installation, launch, assertions and screenshots must never trigger a boot retry.
            yield device, attempt
            return
        finally:
            try:
                sim('shutdown', device, check=False, timeout=60, trace=trace)
                sim('delete', device, timeout=60, trace=trace)
                report['deleted'] = True
            except SimError as error:
                report['cleanup_error'] = str(error)
                raise
            finally:
                evidence.write_text(json.dumps(report, indent=2))


# The 21 checkpoints span two actual launches. Supplemental screenshots
# exercise the new controls and late levels without replacing any checkpoint.
CORE = ('home','tutorial','result','factory','city','factory_after','collection',
        'shop_coins','shop_diamonds','level35','trial','rescue','milestone','puzzle',
        'pause','loss','hint','accessible','relaunch','restored','complete')
EXTRA = ('rescued','night_track','city_quote','city_upgraded','practice41','practice81','level201','level300')
STEPS = CORE[:9] + ('shop_remove',) + CORE[9:12] + EXTRA + CORE[12:]


def verify_records(records):
    if tuple(r['step'] for r in records) != STEPS:
        raise SimError("Unexpected simulator sequence")
    trial = ['trial', 0, 0, 1]
    rescue = ['rescue', 0, 0, 1]
    # Separate fixtures for level 35, the city build and late campaign.
    for i, row in enumerate(records):
        step = row['step']
        seq = i+1 if i <= STEPS.index('relaunch') else i-STEPS.index('relaunch')
        if (row['sequence'] != seq or row['schema'] != 7 or row['failed'] or row['obsolete']
                or not row['checks'] or not all(c['passed'] for c in row['checks'])):
            raise SimError(f'Failed check or obsolete UI at {step}')
        large = step in EXTRA[1:] + ('accessible','relaunch','restored','complete')
        completed = 0 if i < 2 else 1 if i < STEPS.index('level35') else 34 if i < STEPS.index('level201') else 5
        completed = {'night_track':15, 'practice41':40, 'practice81':80, 'level201':200, 'level300':299}.get(step, completed)
        ops = []
        if step in ('trial', 'rescue', 'rescued'):
            ops.append(trial)
        if step == 'rescued':
            ops.append(rescue)
        coins = completed*100 - {'night_track':1500, 'city_upgraded':300}.get(step,0)
        legacy = step in ('level35','trial','rescue','rescued')
        diamonds = 8 + (completed//5)*2
        if step in ('hint','accessible','relaunch','restored','complete'):
            diamonds -= 1 + 2  # One undo, free restart, one delivered hint, free reopening.
        earned_trial = int(legacy)*3 - int(trial in ops)
        earned_rescue = int(legacy)*3 - int(rescue in ops)
        if (row['journal'] != ops or row['belt'] != 0
                or row['completed'] != completed or row['coins'] != coins
                or row['diamonds'] != diamonds or row['trial'] != earned_trial
                or row['rescue'] != earned_rescue or row['large'] != large):
            raise SimError(f'Balance, journal or settings mismatch at {step}')
        if step in ('practice41','practice81') and row['screen'] != 'practice':
            raise SimError(f'Wrong tutorial at {step}')
        if step == 'night_track' and row['screen'] != 'factory':
            raise SimError('Wrong track preview')
        if step in ('level201','level300') and (row['level'] != int(step[5:]) or row['screen'] != 'game'):
            raise SimError(f'Wrong puzzle at {step}')
    if records[-1]['diamonds'] != 7:
        raise SimError('Unexpected final wallet')


def install_app(device, dest):
    # The app icon can appear before CoreSimulator reports completion.
    # Require the actual command to finish. Never reinstall on timeout.
    trace = []
    try:
        sim('install', device, APP, timeout=INSTALL_TIMEOUT, trace=trace)
    finally:
        (dest/'install.json').write_text(json.dumps(trace, indent=2))
    container = Path(sim('get_app_container', device, BUNDLE, 'data'))
    if not container.is_absolute() or not container.is_dir():
        raise SimError('No application data container after installation')
    return container


def wait_first_check(container, dest, index):
    # A cold Intel simulator can still be starting OpenGL after simctl returns.
    # Marker presence allows parsing only. No additional launch or skipped check.
    start = time.monotonic()
    deadline = start + (FIRST_CHECK_TIMEOUT if index == 0 else CHECK_TIMEOUT)
    report = dest / f'launch{index}.json'
    last = -60
    while time.monotonic() < deadline:
        marker = next(container.rglob('pf-ios-check.json'), None)
        elapsed = int(time.monotonic()-start)
        if marker or elapsed >= last + 60:
            err = dest / f'error{index}.log'
            gl = err.is_file() and b'Setting up an OpenGL ES' in err.read_bytes()[:8192]
            report.write_text(json.dumps(dict(elapsed=elapsed, open_gl_started=gl,
                                              marker_seen=bool(marker))))
            print(f'Launch {index}: {elapsed}s, OpenGL setup={gl}, marker={bool(marker)}', flush=True)
            last = elapsed
        if marker:
            return marker
        time.sleep(1)
    raise TimeoutError(f'Launch {index}: no game checkpoint after {int(deadline-start)}s')


def verify_protected(row, audience, locale, index):
    step=('protected_first','protected_reopen')[index]
    waiting = audience == 'unknown'
    expected = {'required','blocked','paused','resumed'} if waiting else {'home','store','paused','resumed','game'}
    if index==0:
        expected.add('undecided')
    if (row.get('step')!=step or row.get('audience')!=audience or row.get('language')!=locale
            or row.get('screen')!=('age' if waiting else 'game') or row.get('large') is not True or row.get('failed') is not False
            or not row.get('checks') or not all(c['passed'] for c in row['checks'])
            or set(row.get('probes',{}))!=expected or any(e[0]!='store' for e in row.get('events',[]))):
        raise SimError('Incomplete privacy sequence or unexpected early SDK callback')
    for counters in row['probes'].values():
        if counters!={'authStart':0,'adsStart':0,'adRequest':0,'consent':0}:
            raise SimError('Unexpected protected profile SDK activity')


def protected_session(device, locale, family, audience):
    dest = OUT / 'simulator' / family / locale / audience
    dest.mkdir(parents=True)
    sim('uninstall',device,BUNDLE,check=False)
    container=install_app(device,dest)
    for index in range(2):
        sim('launch','--terminate-running-process', '--stdout='+str(dest/f'run{index}.log'),
            '--stderr='+str(dest/f'error{index}.log'), device, BUNDLE, '-AppleLanguages',f'({locale})',
            '-AppleLocale','tr_TR' if locale=='tr' else 'en_US',audience=audience)
        path=wait_first_check(container,dest,index)
        deadline=time.monotonic()+10
        while True:
            try:
                row=json.loads(path.read_text())
                break
            except json.JSONDecodeError:
                if time.monotonic()>=deadline:raise
                time.sleep(.1)
        (dest/f'protected{index}.json').write_text(json.dumps(row,indent=2))
        verify_protected(row,audience,locale,index)
        sim('io',device,'screenshot','--type=png',dest/f'guest{index}.png')
        sim('terminate',device,BUNDLE)
        path.unlink()


def execute(device, locale, family):
    dest = OUT / 'simulator' / family / locale
    dest.mkdir(parents=True)
    sim('uninstall',device,BUNDLE,check=False)
    container = install_app(device, dest)
    records = []
    for index, until in enumerate(('relaunch','complete')):
        sim('launch','--terminate-running-process', '--stdout='+str(dest/f'run{index}.log'),
            '--stderr='+str(dest/f'error{index}.log'), device, BUNDLE,
            '-AppleLanguages', f'({locale})', '-AppleLocale', 'tr_TR' if locale=='tr' else 'en_US')
        status = wait_first_check(container, dest, index)
        deadline = time.monotonic()+CHECK_TIMEOUT
        last = 0
        while time.monotonic()<deadline:
            time.sleep(.25)
            if not status.exists(): continue
            try: row = json.loads(status.read_text())
            except json.JSONDecodeError: continue
            if row['sequence'] <= last: continue
            last = row['sequence']
            deadline = time.monotonic()+CHECK_TIMEOUT
            records.append(row)
            (dest/'checks.json').write_text(json.dumps(records,indent=2))
            print(f"{family} {locale} {row['step']} ({row['language']})",flush=True)
            if row['failed'] or row['language'] != locale:
                raise RuntimeError(f"Validation failed: {row['checks'][-2:]} / {row['language']}")
            if len(records)>len(STEPS) or row['step']!=STEPS[len(records)-1]:
                raise SimError('Unexpected checkpoint before capture')
            if row['step'] == until:
                status.unlink()
                break
            path = dest/(row['step']+'.png')
            sim('io',device,'screenshot','--type=png',path)
            pixels = path.read_bytes()
            width,height = struct.unpack('>II',pixels[16:24])
            assert width < height and len(pixels)>18000
            row.update(pixels=[width,height],sha256=hashlib.sha256(pixels).hexdigest())
            (dest/'checks.json').write_text(json.dumps(records,indent=2))
            status.with_name('pf-ios-next.txt').write_text(str(last))
        else:
            raise TimeoutError(f"{family} {locale} not at {until}")
        sim('terminate',device,BUNDLE)
    verify_records(records)
    for row in records:
        if row.get('audience')!='adult':
            raise SimError('Adult profile was not exercised')
    if records[0].get('probes',{}).get('undecided')!={'consent':0,'adRequest':0,'authStart':0,'adsStart':0}:
        raise SimError('SDK activity before age selection')


def run(*, family_filter=None, iphone_tr=False):
    if family_filter not in (None, 'iPhone', 'iPad') or (family_filter and iphone_tr):
        raise SimError('Invalid simulator selection')
    OUT.mkdir(parents=True, exist_ok=True)
    runtimes = json.loads(sim('list','runtimes','--json'))['runtimes']
    runtime = max([r for r in runtimes if r.get('isAvailable') and '.iOS-' in r['identifier'] and int(r['version'].split('.')[0])>=26],
                  key=lambda r: tuple(map(int,r['version'].split('.'))))
    types = runtime.get('supportedDeviceTypes') or json.loads(sim('list','devicetypes','-j'))['devicetypes']
    retry_available = True
    completed = []
    selected = 'iPhone' if iphone_tr else family_filter
    for family,pattern in [('iPhone',r'iPhone (?:1[6-9]|2[0-9]) Pro Max'),('iPad',r'iPad Pro 13-inch')]:
        if selected and family != selected:
            continue
        chosen = next(d for d in types if re.search(pattern,d['name']))
        print(runtime['name'],chosen['name'],flush=True)
        selection = {
            'simulator':chosen['name'],'device_type':chosen['identifier'],
            'runtime':runtime['identifier'],'version':runtime['version'],
            'build':runtime.get('buildversion'),'architectures':runtime.get('supportedArchitectures'),
        }
        (OUT/f'{family}.json').write_text(json.dumps(selection, indent=2))
        with ready_device(family, selection, retry_available) as (device, attempt):
            if attempt == 2:
                retry_available = False
            try:
                sim('status_bar',device,'override','--time','9:41','--batteryState','charged','--batteryLevel','100', check=False)
                for locale in (('tr',) if iphone_tr else ('tr', 'en')):
                    execute(device,locale,family)
                    completed.append((family, locale, 'adult'))
                    for audience in ('unknown','child','teen'):
                        protected_session(device,locale,family,audience)
                        completed.append((family, locale, audience))
            except Exception:
                sim('io',device,'screenshot',OUT/f'{family}-failure.png',check=False,timeout=120)
                for report in (Path.home()/'Library/Logs/DiagnosticReports').glob('PunchFactory*.ips'):
                    data = json.loads(report.read_text().split('\n', 1)[-1])
                    summary = {k:data.get(k) for k in ['cpuType','translated','exception','termination','faultingThread']}
                    summary['frames'] = [t['frames'][:18] for t in data.get('threads',[]) if t.get('triggered')]
                    (OUT/(family+'-'+report.stem+'.json')).write_text(json.dumps(summary,indent=2))
                # Do not echo application logs. They may contain SDK or user data.
                print(f"{family}: see the last sanitized checkpoint")
                raise
    return completed


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    group = parser.add_mutually_exclusive_group()
    group.add_argument('--family', choices=('iPhone', 'iPad'))
    group.add_argument('--iphone-tr', action='store_true')
    args = parser.parse_args(argv)
    done = run(family_filter=args.family, iphone_tr=args.iphone_tr)
    # Only a complete, single-family TR + EN run may unlock the device job.
    if args.family:
        expected = [(args.family, lang, profile) for lang in ('tr', 'en')
                    for profile in ('adult', 'unknown', 'child', 'teen')]
        if done != expected:
            raise SimError('Incomplete simulator coverage')
        if 'GITHUB_OUTPUT' in os.environ:
            revision = os.environ['GITHUB_SHA']
            if not re.fullmatch('[0-9a-f]{40}', revision):
                raise SimError('Invalid revision')
            with open(os.environ['GITHUB_OUTPUT'], 'a', encoding='utf-8') as output:
                print(f'coverage={args.family}-tr-en-{revision}', file=output)


if __name__ == '__main__':
    main()
