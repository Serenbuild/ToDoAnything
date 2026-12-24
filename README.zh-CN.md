<h1 align="center">ToDoAnything</h1>

<p align="center">
  <a href="https://github.com/Serenbuild/ToDoAnything/actions/workflows/mac.yml"><img alt="Mac CI" src="https://github.com/Serenbuild/ToDoAnything/actions/workflows/mac.yml/badge.svg?branch=main"></a>
  <a href="https://github.com/Serenbuild/ToDoAnything/releases"><img alt="Release" src="https://img.shields.io/github/v/release/Serenbuild/ToDoAnything?include_prereleases&amp;style=flat&amp;label=release"></a>
  <a href="LICENSE"><img alt="License: MIT" src="https://img.shields.io/badge/license-MIT-green?style=flat"></a>
  <img alt="Source version 0.6.0 preview" src="https://img.shields.io/badge/source-0.6.0_preview-d1244f?style=flat">
  <img alt="macOS 13+" src="https://img.shields.io/badge/macOS-13%2B-30383c?style=flat&amp;logo=apple&amp;logoColor=white">
  <img alt="Apple Silicon" src="https://img.shields.io/badge/Apple_Silicon-arm64-456a76?style=flat">
  <img alt="Swift · AppKit" src="https://img.shields.io/badge/Swift-AppKit-e05a35?style=flat&amp;logo=swift&amp;logoColor=white">
  <img alt="Rust · SQLite" src="https://img.shields.io/badge/Rust-SQLite-327b94?style=flat&amp;logo=rust&amp;logoColor=white">
</p>

<p align="center">
  为 Apple Silicon Mac 打造的原生待办应用。任务默认保存在本机，也可通过个人 iCloud Drive 在多台 Mac 间同步。
</p>

<p align="center">
  <a href="README.md">English</a> · <strong>简体中文</strong> · <a href="https://github.com/Serenbuild/ToDoAnything/actions/workflows/mac.yml">macOS 构建</a>
</p>

<p align="center">
  <img src="docs/images/task-board.png" width="812" alt="ToDoAnything 全部待办视图，展示清单、星标和截止日期">
  <br>
  <sub>macOS 实际运行截图 · 示例任务</sub>
</p>

**[⬇ 下载 ToDoAnything 0.6.0 预览版（DMG，Apple Silicon）](https://github.com/Serenbuild/ToDoAnything/releases/download/v0.6.0-preview/ToDoAnything-0.6.0-preview-arm64.dmg)** · [校验值与发布说明](https://github.com/Serenbuild/ToDoAnything/releases/tag/v0.6.0-preview)

> 这是开发预览版，未做 Apple 公证。首次打开若被 macOS 拦截，确认下载来源可信后，在 **系统设置 → 隐私与安全性** 中点 **仍要打开**。

### 界面语言

首次启动跟随系统语言：中文系统显示中文，其他系统显示英文。在 **设置** 页顶部可随时切换 **中文** / **English**，立即生效并保存在这台 Mac 上。任务、清单名和备注不会被翻译，只有内置的「收件箱」名称随语言变化。

### 打开就能记

在主界面底部输入任务，按 **回车** 保存。光标留在输入框，可以接着记下一条。输入框固定在底部。点击右侧清单名，向上展开清单选择器。连续录入时会沿用所选清单，点击侧栏可重新指定。

- 「全部待办」默认存入置顶的「收件箱」。旧版本未归类的任务和原有同名清单会一起显示，不改写原记录。
- 进入某个清单后，直接输入就存到该清单。在「今天」或「重要」中切换目标清单，仍会自动设置今天到期或加星。
- 点击清单左侧的小圆点或右键点击清单，选一种颜色。点「自动」恢复默认。圆点颜色按清单名称保存在本机，不随皮肤、排序或分页改变。

[查看清单配色](docs/images/colors.png)

### 外观与提示音

点左下角的「设置」或按 **⌘,**，选择「玫瑰轻语」「晴光漫野」「月下墨影」或「松林清泉」。默认皮肤是「玫瑰轻语」，默认提示音是「露珠」。两项设置都即时生效，保存在这台 Mac 上。

点播放键试听「露珠」「木语」「星轨」，点卡片选用，也可以选择「静音」。只有在本机勾选任务并保存成功时才会播放。取消完成、撤销和同步都不会发声。

[查看松林清泉](docs/images/pine.png) · [查看晴光漫野](docs/images/parasol.png) · [查看月下墨影](docs/images/monochrome.png)

<details>
<summary>查看设置界面</summary>

<img src="docs/images/settings.png" width="812" alt="设置页，上方是四套皮肤预览，下方是三个可试听的完成提示音和静音选项">

</details>

### 常用操作

- 按 ⌘N 回到输入框。输入框为空时按 ↓ 选中第一条任务。
- 点标题编辑清单、截止日期、备注。点左侧圆圈完成，点星号标记重要。在「已完成」里再点圆圈就能移回待办。
- 点击「我的清单」旁的加号，输入名称并回车，再保存第一条任务。除「收件箱」外，清单在最后一条任务被删除或移走后消失。
- 按 ⌘F 搜索当前视图的标题、备注和清单。⌘1 到 ⌘4 切换四个视图。上下键选择任务，空格切换完成状态。
- 右键或按住 Control 点任务，可置顶、切换完成状态、标记重要、编辑或删除。置顶优先于截止日期和星标排序。置顶随备份和文件夹同步保留。
- 删除提示在内容区下方停留 3.5 秒。点击「撤销」恢复。提示消失后，在下一次修改或退出前仍可从右上角菜单撤销，或在快速录入框为空时按 ⌘Z。
- 右上角菜单、任务菜单和清单选择器跟随皮肤。使用上下键选择，按回车执行或按 Esc 关闭。文件和文件夹选择仍由 macOS 处理。

[任务右键菜单](docs/images/task-menu.png) · [右上角菜单](docs/images/more-menu.png) · [删除与撤销](docs/images/deleted.png)

### 从 Microsoft To Do 迁移

在右上角的 **… → 导入 Microsoft To Do** 选择 CSV、TSV 或未加密的 Excel 工作簿（.xlsx）。每次处理一个工作表。第一行应为列名，可点击预览页中的下拉框调整对应关系。

<img src="docs/images/import.png" width="812" alt="导入预览，显示新增任务、其中已完成的任务、重复和异常记录，以及十三列的对应关系">

| 导出列 | 导入结果 |
| --- | --- |
| 清单、任务、状态、重要性 | 任务按清单名归类，已完成的任务进入「已完成」，高重要性加星 |
| 截止时间 | 使用表格中的日期，保留时间信息到备注。建议使用 YYYY-MM-DD，年在末尾时按月/日/年读取 |
| 备注、步骤、提醒时间、创建时间、完成时间、附件 | 合并为纯文本备注。不会触发系统提醒、下载附件或执行公式 |
| 清单 ID、任务 ID | 缺少清单名时用清单 ID 后缀区分，否则按名称合并。无清单信息的任务进入收件箱。任务 ID 用来去重 |

预览不写入任务。确认前检查新增、重复和异常数。「已完成」包含在新增数中。有异常时可返回修改表格，或只导入有效行。任务 ID 相同的记录只保留第一条，已有记录和本地删除标记优先。缺少 ID 时按清单、标题、截止日、创建时间及原备注匹配，同内容任务可能合并。

导入在本机进行，无需登录微软。首次写入前在本机数据库旁创建一份 `Before-ToDo-*.todoarchive` 明文备份，成功页可在访达中定位。备份合并不会移除新增任务。已启用同步时，导入的任务也会同步。单文件最多 16 MiB，单表最多 25,000 条任务、128 列和 400,000 个单元格。旧版 .xls 请先另存为 .xlsx 或 CSV UTF-8。

### 应用内升级

首次从 0.3.1 或更早版本升级时，请退出旧版，打开 DMG，将应用拖入有写入权限的「应用程序」文件夹并替换旧版。从该文件夹启动应用后，打开 **设置 → 应用更新**，也可以直接点右上角的 **检查更新**。

<img src="docs/images/updates.png" width="812" alt="松林清泉皮肤下的更新页，显示当前版本、检查更新和选择本地安装包">

- **在线更新** 仅在手动检查时查询最近 30 条 GitHub Releases，包含已发布的预览版。私有仓库需要在 Mac 上用 GitHub CLI 登录有读取权限的账号。应用不保存令牌。只有 Actions 构建产物时，请用本地升级。
- **本地升级** 点「选择本地安装包」，选中新版 DMG，粘贴从可信渠道独立取得的 64 位 SHA-256 校验码。项目构建日志的「Build Apple Silicon preview」步骤会输出此值。
- **安装并重启** 下载后先核对校验码、应用标识、版本和签名。可以返回继续工作，保存草稿、等同步完成后再确认安装。更新仅替换应用，保留任务和偏好。若系统拒绝启动新版，应用会尝试换回旧版。启动成功后，旧版会尝试移到废纸篓。

预览包使用临时签名，无法据此确认发布者身份。只使用可信仓库的发布包或经独立核验的本地镜像。发布新版时，请同时递增版本号和构建号，使用 `vX.Y.Z` 或 `vX.Y.Z-preview` 标签，并附带有 SHA-256 摘要的 `ToDoAnything-X.Y.Z-arm64.dmg` 或 `ToDoAnything-X.Y.Z-preview-arm64.dmg`。

### 本机、备份和同步

默认数据库在 `~/Library/Application Support/ToDoAnything/Tasks.sqlite`。关闭窗口退出应用。点击右上角的同步状态或更多菜单，选择「导出本地备份」。合并备份时保留其他任务，恢复已删除项，并按版本合并同一条任务。备份含明文任务和备注，请放在私人目录中。

在两台 Mac 上分别选择「启用 iCloud Drive / 文件夹同步」，指定自己 iCloud Drive 里的同一个文件夹。应用会在其中建立 `ToDoAnything Sync`。首次开启会将本机全部任务和该文件夹中的记录合并。每个本地数据库有自己的快照，日常编辑、重新激活应用和同步目录变化都会触发合并。选「立即同步」可手动检查。云端传输由系统完成，应用无法保证远端收到的具体时间。

同一任务的并发编辑按整条任务合并，时间版本较高者优先，同版本用设备标识确定顺序。请开启系统自动校时。删除标记会跨设备保留。停用同步保留本机数据和文件夹原有快照。首次跨设备使用前建议先各导出一次备份。

### 预览范围

- 这是临时签名的 Mac 预览包，未做 Apple 公证。支持本应用的备份和表格导入，尚不连接微软账号。
- 已用两个独立数据库模拟离线合并。真实 iCloud 网络延迟、冲突副本和两台 Mac 的联调还需验证。
- 10 MB 是待验收的进程峰值目标，当前预览版超出。运行 `STRICT_MEMORY=1 bash scripts/check.sh` 可在超出 10,000,000 字节时返回失败。报告使用 macOS 的进程生命周期物理内存峰值，覆盖启动、编辑、切换皮肤、试听提示音、打开更新页、任务菜单、删除与撤销、256 条模拟任务的滚动搜索和文件夹合并。另在独立进程中用 512 条各含 15,000 字节备注的任务测试深度滚动和全文编辑。两组测试分别取峰值，不含截图、真实 iCloud 传输、系统文件选择面板、表格导入、下载和安装过程。
