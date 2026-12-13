"""Light, bounded span tracing inserted in measurement copies only."""
import re
from pathlib import Path

SPANS = {
 'scripts/main.gd': {'_new_page':'ui.new_page', 'show_factory':'ui.show_factory', 'make_product':'resources.product', 'show_game':'ui.show_game'},
 'scripts/ui/factory_screen.gd': {'refresh':'ui.factory_refresh'},
 'scripts/ui/adaptive_layout.gd': {'adapt':'ui.layout'},
 'scripts/ui/palette.gd': {'_make_material_tile':'resources.material_tile'},
 'scripts/ui/factory_room_view.gd': {'_process':'decor.room_update', '_draw':'render.room_draw'},
 'scripts/ui/factory_object_art.gd': {'_process':'decor.object_update', '_draw':'render.object_draw'},
 'scripts/services/save_store.gd': {'save_profile':'profile.save', '_write_document':'profile.serialize_write', '_read_document':'profile.read_verify', '_sanitize_profile':'profile.sanitize'},
 'scripts/services/sound_bank.gd': {'play':'audio.play_request'},
 'scripts/core/solver.gd': {'step':'hint.search_slice'},
}

def instrument(destination: Path):
    rows=[]
    for relative, methods in SPANS.items():
        path=destination/relative
        text=path.read_text(encoding='utf-8')
        text=re.sub(r'(extends [^\n]+\n)',r'\1const PFTrace=preload("res://phase6_perf_trace.gd")\n',text,count=1)
        for method,label in methods.items():
            pattern=re.compile(r'^(static )?func '+re.escape(method)+r'\(([^\n]*)\)([^\n]*):\n',re.M)
            match=pattern.search(text)
            if not match: raise RuntimeError('Missing trace method: '+relative+':'+method)
            static,args,returns=match.groups(); static=static or ''
            parameters=[arg.split(':')[0].split('=')[0].strip() for arg in args.split(',') if arg.strip()]
            call='_pf_'+method+'('+','.join(parameters)+')'
            is_void='-> void' in returns
            wrapper=match.group(0)+'\tvar pf_started=Time.get_ticks_usec()\n'
            wrapper+='\t'+(call if is_void else 'var pf_result='+call)+'\n'
            wrapper+='\tPFTrace.record("'+label+'",pf_started)\n'
            if not is_void: wrapper+='\treturn pf_result\n'
            wrapper+='\n'+static+'func _pf_'+method+'('+args+')'+returns+':\n'
            text=text[:match.start()]+wrapper+text[match.end():]
            rows.append({'file':relative,'method':method,'event':label})
        path.write_text(text,encoding='utf-8')
    return rows
