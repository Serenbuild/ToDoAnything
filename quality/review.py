"""Compare generated specifications. Deltas require review, never grant it."""
from pathlib import Path
import json
import hashlib
import sys

def baseline(p):
    return dict(spec_id=p['spec_id'], policy=p['policy'],scope=p['scope'],
                profiles=p['profiles'],rules=p['rules'],cases={c['id']:c for c in p['cases']})

def changes(old,new):
    result=[]
    if not old:
        return ['无历史对照，需审阅完整规格']
    for k in ('profiles','scope'):
        for item in sorted(set(old[k])-set(new[k])):
            result.append('减少 '+k+' · '+item)
        for item in sorted(set(new[k])-set(old[k])):
            result.append('新增 '+k+' · '+item)
    for k in ('policy','rules','cases'):
        for item in sorted(set(old[k])|set(new[k])):
            if item not in new[k]:
                result.append('移除 '+k+' · '+item)
            elif item not in old[k]:
                result.append('新增 '+k+' · '+item)
            elif old[k][item]!=new[k][item]:
                label='修改 '+k+' · '+item
                if k=='policy':
                    label+='　'+str(old[k][item])+' → '+str(new[k][item])
                result.append(label)
    if old['spec_id']!=new['spec_id'] and not result:
        result.append('规格版本或顺序变化')
    return result

def file_hash(path):
    h=hashlib.sha256()
    with path.open('rb') as f:
        for b in iter(lambda:f.read(1024*1024),b''):
            h.update(b)
    return h.hexdigest()

if __name__=='__main__':
    if len(sys.argv)!=3:
        raise SystemExit('python3 review.py OLD_PLAN.json NEW_PLAN.json')
    old,new=(baseline(json.loads(Path(x).read_text())) for x in sys.argv[1:])
    print('\n'.join(changes(old,new)) or '规格无变化')
