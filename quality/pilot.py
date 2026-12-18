"""ToDoAnything adapter. Run on a trusted checkout after scripts/check.sh."""
import json
import os
import platform
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path
import qa
import review

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent
BIND = dict(ATOMIC='damaged_import_preserves_existing_rows',
            STORES='separate_stores_do_not_mix',
            REPLAY='three_replicas_deletion_and_replay',
            WRITERS='concurrent_writers_keep_every_distinct_task',
            CONFLICT='simultaneous_versions_converge')

def execute():
    with tempfile.TemporaryDirectory() as d:
        tmp = Path(d)
        for name in ('src','tests'):
            shutil.copytree(ROOT/name,tmp/name)
        for name in ('Cargo.toml','Cargo.lock'):
            shutil.copy2(ROOT/name,tmp/name)
        shutil.copy2(HERE/'scenarios.rs',tmp/'tests/quality.rs')
        result = subprocess.run(['cargo','test','--locked','--offline','--test','storage',
                                 '--test','quality','--','--test-threads=1'],
                                cwd=tmp,timeout=150,stderr=subprocess.STDOUT,
                                stdout=subprocess.PIPE,text=True)
        print(result.stdout)
        return result.stdout,result.returncode

def report(p,rev,env,log,rc,mem):
    rows = {c['id']:{e:'UNKNOWN' for e in p['scope']} for c in p['cases']}
    for row in rows.values():
        row.setdefault(env,'UNKNOWN')
    results = qa.parse_tests(log,rc,BIND.values())
    for key,name in BIND.items():
        if key in rows:
            rows[key][env] = results[name]
    policy=p['policy']
    try:
        phases = qa.samples(mem)
        peak = max(v[1] for v in phases.values())
    except ValueError:
        phases,peak = {},None
    ref=policy.get('reference_bytes')
    observed=qa.compare(peak,ref)
    rows['PEAK'][env]=qa.compare(peak,policy.get('approved_bytes'))
    return dict(revision=rev,environment=env,spec_id=p['spec_id'],mode='report-only',
                cargo_exit=rc,peak_bytes=peak,reference=observed,phases=phases,
                cells=rows,release='OWNER_REVIEW_REQUIRED')

def markdown(p,r):
    envs=list(r['cells']['PEAK'])
    amount=r['peak_bytes']
    label='缺少有效全程记录' if amount is None else f"{amount:,} B"
    m=['## ToDoAnything · 质量观察', '',
       f"提交 `{r['revision']}` · 规格 `{p['spec_id'][:12]}` · 仅报告，正式发布须本人审核。",'',
       p['policy']['scope_state'], '', p['policy']['metric'],'',
       f"**峰值 {label}** · 对照参考值 {r['reference']} · Rust 测试进程退出码 {r['cargo_exit']}",'',
       '| 场景 | '+' | '.join(envs)+' |','|---|'+'---|'*len(envs)]
    for c in p['cases']:
        cid=c['id']
        m.append('| '+cid+' · '+c['steps']+' | '+' | '.join(r['cells'][cid].values())+' |')
    m+=['','UNKNOWN 表示缺证、跳过或执行不完整。OBSERVE 表示有测量但阈值待审。数据库隔离和多副本用例不能替代真实账户与设备。','',
        '本次独立测试在临时目录运行。详细结果和阶段字节数见本步骤日志。','']
    m+=['### 规格差异与追溯','']
    m+=['- '+x for x in r.get('delta',[])] or ['与试点对照规格一致。对照文件不代表审批。']
    m+=['', '安装包 SHA-256　'+str(r.get('dmg_sha256') or '缺失或不唯一'),'',
        '执行器 SHA-256　'+str(r.get('adapter_sha256') or '未采集'),'']
    return '\n'.join(m)

def main():
    env='macOS-'+platform.mac_ver()[0].split('.')[0]+'-'+platform.machine() if sys.platform=='darwin' else platform.system()+'-'+platform.machine()
    rev=os.getenv('GITHUB_SHA','local-unverified')
    p=qa.plan(ROOT,json.loads((HERE/'project.json').read_text()))
    out=ROOT/'build/quality'
    qa.save(p,out)
    try:
        log,rc=execute()
    except (OSError,subprocess.TimeoutExpired) as e:
        print('Collector unavailable:', type(e).__name__)
        log,rc='',-1
    memfile=ROOT/'dist/ToDoAnything-memory.txt'
    # Only use samples from the immediately preceding successful invocation.
    mem=memfile.read_text() if '--fresh-measure' in sys.argv and memfile.is_file() else ''
    r=report(p,rev,env,log,rc,mem)
    r['os_version']=platform.mac_ver()[0]
    r['run']=os.getenv('GITHUB_RUN_ID','local')
    r['attempt']=os.getenv('GITHUB_RUN_ATTEMPT','local')
    initial=HERE/'baseline.json'
    old=json.loads(initial.read_text()) if initial.exists() else None
    r['delta']=review.changes(old,review.baseline(p))
    r['adapter_sha256']=qa.digest({name:review.file_hash(HERE/name) for name in
                                  ['pilot.py','qa.py','scenarios.rs','review.py']})
    dmgs=list((ROOT/'dist').glob('ToDoAnything-*.dmg'))
    r['dmg_sha256']=review.file_hash(dmgs[0]) if len(dmgs)==1 and '--fresh-measure' in sys.argv else None
    r['source_tests_sha256']=review.file_hash(ROOT/'tests/storage.rs')
    msg=markdown(p,r)
    if r['delta']:
        print('::warning::Quality specification changed. Owner review required for reserved decisions.')
    data=json.dumps(r,indent=2,ensure_ascii=False)
    (out/'evidence.json').write_text(data)
    (out/'REPORT.md').write_text(msg)
    print(data)
    print(msg)
    if os.getenv('GITHUB_STEP_SUMMARY'):
        with open(os.environ['GITHUB_STEP_SUMMARY'],'a',encoding='utf-8') as f:
            f.write(msg+'\n')
    if rc!=0 or r['reference']!='PASS' or any('FAIL' in x.values() for x in r['cells'].values()):
        print('::warning::Quality observation requires attention. See job summary (report only).')

if __name__=='__main__':
    main()
