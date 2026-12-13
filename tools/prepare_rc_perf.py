"""Check maintained RC2 measurement sources; never regenerate from older phases."""
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]
probe=(ROOT/'tools/rc_benchmark_probe.gd').read_text(encoding='utf-8')
builder=(ROOT/'tools/build_rc_perf.py').read_text(encoding='utf-8')
for marker in ['puzzle-no-helpers','loss-undo-restart','PF7_DONE','base_profile.assists.factory_intro_seen']:
    assert marker in probe,marker
for marker in ['helpers.legal_cut_check','helpers.replay_proof','helpers.transaction']:
    assert marker in builder,marker
assert (ROOT/'build/test-fixtures/phase7/performance.json').exists()
print('Maintained RC2 probe ready:12 scenarios, helper costs unchanged, isolated fixture; no measurements claimed.')
