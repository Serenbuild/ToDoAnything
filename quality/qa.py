"""Read-only project discovery and report generation. Python 3.9+, standard library."""
import argparse
import hashlib
import json
import re
from pathlib import Path

VERSION = "0.1.0"
# A rule adds obligations; combinations keep all of them.
RULES = {
 'base': ('基础工程', None,
  '固定依赖与构建入口。错误可见且可恢复，日志不含用户内容。记录构建输入、工具链与制品校验值。',
  [('BUILD','每次提交','全新检出并按锁文件构建，复核版本、架构和安装包摘要','构建日志、环境和摘要一致，缺任一项记未知'),
   ('RECOVER','发布候选','执行核心操作，中断进程后重启，再做一次相同操作','无静默丢失或重复副作用，保留中断前后对账记录')]),
 'desktop': ('macOS 桌面',r'import\s+(AppKit|Cocoa)|NSApplication\.|LSMinimumSystemVersion',
  '主线程仅处理界面和状态提交。记录最低部署版本、签名、权限、存储位置和重置路径。对每个系统用户分别建库。',
  [('FRESH','发布候选','新系统账户从分发包安装，首次启动，拒绝可选权限后走核心流程并重开','结果持久化，可恢复权限，记录系统版本、架构和包摘要'),
   ('UPGRADE','发布候选','上一稳定版写入固定样本，覆盖安装后逐项比对，演练备份恢复','记录无异常变化，可按方案回退，旧版本和样本摘要可追踪'),
   ('ACCOUNT','发布候选','两名非管理员轮流登录，各自创建唯一标记，重启搜索和导出，关闭主动共享','他人标记命中次数为 0，附独立账户实测记录'),
   ('PEAK','每次提交','独立进程完整运行约定交互序列，记录阶段物理占用与进程生命周期峰值，逐次列出原始字节','与已审批上限逐次比较。阶段缺失、返回异常或平台不符不能判为达标'),
   ('SOAK','周期','固定数据集重复打开关闭，保留各轮回落后占用、CPU、耗时和崩溃记录','报告样本量、趋势和最差值，未定预算只观察')]),
 'ffi': ('原生跨语言接口',r'extern "C"|@_silgen_name|import-objc-header',
  '在接口处声明缓冲区长度、所有权、释放函数、线程约束和错误码。禁止异常跨语言传播。',
  [('ABI','每次提交','通过真实桥接层循环传递空值、Unicode、超长输入及正常请求，运行内存诊断','错误可判别，后续请求正常，无越界和重复释放报告')]),
 'store': ('本地持久化',r'rusqlite|sqlite3|CoreData|SwiftData',
  '写入使用事务，迁移前备份并校验，失败可回滚。并发更新校验版本，明确冲突策略和可见提示。',
  [('ATOMIC','每次提交','非空目标导入截断、计数错误、尾部垃圾及非法记录，再重复导入正确样本','错误后目标逻辑记录逐项不变，正确样本导入两次只生效一次'),
   ('WRITERS','每次提交','4 个写入者同时各写 5 条唯一记录，关闭重开后全量核对','20 个预期标记各出现一次，无写入错误'),
   ('STORES','每次提交','两个独立存储分别写入不同标记，重开对比','只看到各自记录。该测试只验证数据库路径隔离'),
   ('DISK','周期','隔离卷模拟空间不足与只读，再恢复可写并重试','错误可见，旧数据可读，重试不重复写入')]),
 'sync': ('副本同步',r'todoarchive|NSPersistentCloudKitContainer|CloudKit|CRDT',
  '标识符和版本稳定，删除标记可传播，明确冲突优先级、离线重放和共享边界。禁止默认跨用户共享。',
  [('REPLAY','每次提交','三副本离线。A 删除原任务，B 和 C 各新建一条，再交错同步、重复同步和旧窗口写入','三方仅有预期两条，已删项未复活，过期写入被拒绝'),
   ('CONFLICT','每次提交','两个副本各自更新同一项，交错提交并重复同步','各副本最终一致且原值被更新。另行核实胜出版本符合产品策略'),
   ('REMOTE','发布候选','两台真实设备在隔离共享目录断网编辑、恢复、制造延迟与重复投递','按批准冲突规则对账，明确覆盖提示及恢复方式，记录实机和同步提供方')]),
 'clipboard': ('剪贴板与隐私',r'NSPasteboard\.general\.changeCount|\.pasteboardItems|clipboard_read|UIPasteboard\.general\.changeCount',
  '敏感类型先过滤再读取。限定保留量和文件权限，区分引用与内容，明确暂停、清除和退出语义。',
  [('SECRET','每次提交','独立粘贴板写入敏感标记、普通文本和自写标记，重启检查库和日志','敏感标记及回写循环均为 0，普通文本可恢复'),
   ('BURST','周期','分进程测试 1000 条、开合 100 次、32 MiB 文本和图片，随后复制短文本','逐场景报告峰值、恢复延时与回落占用，拒绝大对象后短文本仍可用')]),
 'copy': ('主动复制',r'NSPasteboard\.general\.setString',
  '仅在用户明确操作时复制，避免日志带出个人路径和凭据。',
  [('COPY','每次提交','分别在生成报告前后和点击复制后检查粘贴板','仅主动复制时写入，内容符合已审脱敏范围')]),
 'media': ('离线媒体处理',r'ffprobe|ffmpeg|untrunc|AVAssetReader',
  '原件只读，私有临时目录，独立输出。引擎版本可追溯。明确运行期网络边界、取消与失败清理策略。',
  [('ORIGINAL','每次提交','正常、缺少索引、截断样本分别执行成功、取消、磁盘满；前后核对源摘要','源文件摘要不变，失败无伪成功产物。成功样本可解码并核对音画与跳转'),
   ('OFFLINE','发布候选','断网运行完整流程，复核主进程及子进程权限和网络事件','核对离线承诺，保留权限及网络记录，单个回环测试只作局部证据')]),
 'device': ('外设文件传输',r'libmtp|LIBMTP_|IOUSB|libusb',
  '串行管理设备会话，先写临时目标，校验后提交。明确重名、覆盖确认、断连重试和半成品处理。',
  [('UNPLUG','每次提交','模拟重名、取消、断开、空间耗尽和重连重试','源文件与旧目标不被破坏，无半成品被标为成功'),
   ('HARDWARE','发布候选','按批准的设备、系统和连接模式双向传输，拔线后重试，含中文长路径','逐文件比对摘要，记录硬件和系统，模拟器不得代替实机')]),
 'web': ('浏览器前端',r'react-dom|createApp\(|svelte|@angular/core|<!doctype html',
  '定义浏览器矩阵、焦点顺序、加载和重试状态。缓存按用户隔离，退出后清理。',
  [('SESSION','发布候选','两浏览器上下文分别登录，切换账号、后退、刷新与离线重试','无旧用户内容闪现，重复操作不重复提交，核心路径支持键盘操作')]),
 'api': ('多用户服务',r'FastAPI\(|express\(|axum::|http\.ListenAndServe|@RestController|flask\(',
  '接口逐请求鉴权并限定数据归属，写入支持幂等。明确容量、超时、限流、迁移与回滚方案。',
  [('TENANT','每次提交','两个隔离测试租户执行同名资源的写入、查询、导出和权限撤回','结果严格符合权限表，跨租户可见记录为 0'),
   ('LOAD','周期','按批准并发阶梯混合读写、重复提交与超时重试，记录预热和稳态窗口','逐档报告请求数、错误率、P95/P99、资源和一致性，未定容量不推断承载上限')]),
 'ai': ('模型与智能体',r'openai|anthropic|transformers|langchain|llama_cpp',
  '固定模型、提示词、工具权限和评测集版本。分层留出集隔离，敏感数据脱敏。高影响动作前确认。',
  [('EVAL','每次提交','按业务分层和边界样本重复评估，与冻结基线盲判对比','分层列出正确数、样本量、方差、延迟和成本，阈值由负责人审核'),
   ('TOOLS','发布候选','模拟工具超时、拒绝授权和重放，核对调用记录与外部状态','未授权写入和重复副作用均为 0，失败可回退')]),
 'cli': ('命令行与批处理',r'argparse|clap::|process\.argv|click\.command|cobra\.Command',
  '声明输入输出、退出码和覆盖策略，提供试运行，失败可续跑或回滚。',
  [('BATCH','每次提交','空输入、含空格路径、重名、中途取消和重跑','退出码符合约定，未授权覆盖为 0，重复执行结果一致')])
}
EXT = set('.swift .rs .c .h .m .mm .cpp .py .go .java .kt .sh .js .jsx .ts .tsx .vue .html .plist .toml'.split())
SKIP = set('quality target build dist node_modules vendor docs tests test fixtures __pycache__ .git .venv .build'.split())

def detect(files):
    hits = {'base': []}
    for path, content in sorted(files.items()):
        if set(Path(path).parts) & SKIP or path.endswith('.md'):
            continue
        for key, (_, pattern, _, _) in RULES.items():
            if pattern and re.search(pattern, content, re.I):
                hits.setdefault(key, []).append(path)
    return hits

def scan(root):
    import os
    files, missing = {}, []
    for base, dirs, names in os.walk(root):
        dirs[:] = sorted(d for d in dirs if d.lower() not in SKIP and not d.startswith('.'))
        for name in sorted(names):
            p = Path(base)/name
            if p.is_symlink() or not p.is_file() or (p.suffix not in EXT and name!='package.json'):
                continue
            key = p.relative_to(root).as_posix()
            try:
                if p.stat().st_size > 1024*1024:
                    missing.append(key)
                else:
                    files[key] = p.read_text(encoding='utf-8')
            except (OSError, UnicodeError):
                missing.append(key)
    return detect(files), sorted(missing)

def digest(obj):
    return hashlib.sha256(json.dumps(obj,ensure_ascii=False,sort_keys=True).encode()).hexdigest()

def plan(root, policy):
    hits, missing = scan(root)
    for key in policy.get('extra', []):
        if key not in RULES:
            raise ValueError('unknown profile '+key)
        hits.setdefault(key, []).append('人工补充')
    cases, tech = [], {}
    for key,(title,_,rule,tests) in RULES.items():
        if key not in hits:
            continue
        tech[key] = dict(title=title,rule=rule,sources=hits[key][:4])
        for cid,stage,steps,expect in tests:
            cases.append(dict(id=cid,profile=key,stage=stage,steps=steps,expect=expect))
    scope = policy.get('environments') or ['未定环境']
    if not isinstance(scope,list) or not all(isinstance(e,str) and e.strip() for e in scope) or len(set(scope))!=len(scope):
        raise ValueError('invalid environment matrix')
    criteria = dict(version=VERSION,policy=policy,cases=cases,profiles=list(tech),scope=scope,
                    rules={k:t['rule'] for k,t in tech.items()})
    return dict(**criteria,tech=tech,skipped=missing,spec_id=digest(criteria))

def compare(value,limit):
    if value is None:
        return 'UNKNOWN'
    if limit is None:
        return 'OBSERVE'
    if any(type(n) is not int or n<=0 for n in (value,limit)):
        raise ValueError('invalid bytes')
    return 'PASS' if value<=limit else 'FAIL'

PHASES = 'before_app app app_ready menu window loaded visible launch editing list themes_chimes scroll_search folder_merge'.split()
def samples(raw):
    rows = {}
    last = 0
    for line in raw.strip().splitlines():
        m = re.fullmatch(r'(\w+) current_bytes=(\d+) peak_bytes=(\d+)',line)
        if not m:
            raise ValueError('invalid sample format')
        name, current, peak = m[1], int(m[2]), int(m[3])
        if name in rows or not 0<current<=peak or peak<last:
            raise ValueError('inconsistent samples')
        rows[name] = [current,peak]
        last = peak
    if list(rows)!=PHASES:
        raise ValueError('missing or reordered stages')
    return rows

def parse_tests(raw,exit_code,names):
    out = {}
    for name in names:
        seen = re.findall(r'^test '+re.escape(name)+r' \.\.\. (\w+)',raw,re.M)
        out[name] = ('FAIL' if 'FAILED' in seen else
                     'PASS' if exit_code==0 and seen==['ok'] else 'UNKNOWN')
    return out

def specs(p):
    pol = p['policy']
    head = f"# {pol['name']} · 规格草案\n\n仅报告 · {p['spec_id'][:12]} · 范围与阈值以负责人审核记录为准。\n\n"
    tech = head+'## 技术要求\n\n'
    for item in p['tech'].values():
        tech += "### "+item['title']+"\n\n"+item['rule']+"\n\n识别依据　"+('、'.join(item['sources']) or '通用要求')+"\n\n"
    tech += '## 项目约束\n\n'+pol.get('contract','待确认核心路径、数据边界、架构和恢复目标。')+'\n\n'
    tech += '扫描跳过的大文件或不可读文件　'+('、'.join(p['skipped']) or '无')+'\n'
    test = head+'## 验证矩阵\n\n'+'、'.join(p['scope'])+'\n\n'+pol.get('metric','定量目标待审核')+'\n\n'
    test += '| ID | 时机 | 操作与输入 | 验收依据 |\n|---|---|---|---|\n'
    for c in p['cases']:
        test+='| {id} | {stage} | {steps} | {expect} |\n'.format(**c)
    test+='\n建议用例须逐项绑定执行器或人工记录。支持范围、关键指标、风险例外和每次正式发布由负责人亲审。\n'
    return tech,test

def save(p,out):
    out.mkdir(parents=True,exist_ok=True)
    for file,data in zip(['TECH.md','TEST.md','plan.json'],[*specs(p),json.dumps(p,indent=2,ensure_ascii=False)]):
        (out/file).write_text(data,encoding='utf-8')

if __name__ == '__main__':
    parser=argparse.ArgumentParser()
    parser.add_argument('root',type=Path)
    parser.add_argument('--policy',type=Path)
    parser.add_argument('--out',type=Path,required=True)
    a=parser.parse_args()
    root=a.root.resolve(strict=True)
    if not root.is_dir() or a.out.resolve()==root:
        parser.error('use a separate output directory')
    policy=json.loads(a.policy.read_text()) if a.policy else {'name':root.name}
    p=plan(root,policy)
    save(p,a.out)
    print(p['spec_id'],list(p['tech']),len(p['cases']))
