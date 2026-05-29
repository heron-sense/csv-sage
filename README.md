# CSV 表格编辑器

使用 [V 语言](https://vlang.io) 与内置 `gg` 图形库实现的桌面 CSV 编辑器：打开文件、表格展示、单元格编辑、保存。

## 功能

- 打开 CSV / 文本文件（系统文件对话框，macOS / Linux）
- 表格展示，支持滚动
- 点击单元格编辑，Enter 下移，Tab 右移，方向键切换
- 保存 / 另存为（标准 CSV 格式，含引号转义）
- 添加行、添加列
- 点击列标题（A/B/C 行）按该列对**整行**升序/降序排序（再次点击切换方向）
- 快捷键：⌘O / Ctrl+O 打开，⌘S / Ctrl+S 保存

## 环境要求

- V 0.5.1 或更高版本（[安装说明](https://github.com/vlang/v#installing-v-from-source)）

## 编译与运行

**macOS（推荐，支持中文拼音输入）：**

```bash
cd csv_table_viewer
./build.sh
./csv_editor
```

其他平台：

```bash
v -o csv_editor .
./csv_editor
```

### macOS 中文输入说明

- 须使用 `./build.sh` 编译（内部为 `v -gc none`），不要用普通 `v -o` 编译，否则可能崩溃或无法输入中文。
- 点击单元格后，用系统输入法输入并**选词确认**，汉字会显示在单元格中。
- 也可用 **⌘V** 粘贴中文；英文请切到 **ABC** 输入法。

带文件路径启动：

```bash
./csv_editor assets/sample.csv
```

或直接：

```bash
v run .
```

## 项目结构

```
csv_table_viewer/
├── v.mod
├── src/
│   ├── main.v         # GUI 主程序
│   ├── csv_util.v     # CSV 读写（encoding.csv）
│   ├── file_dialog.v  # 系统文件对话框
│   └── icon.v         # 图标与滚动条尺寸
├── assets/
│   ├── icon.png       # 应用图标（可替换）
│   ├── icon.conf      # 图标路径配置
│   └── sample.csv     # 示例数据
└── alt/               # 其他版本（控制台、Web），不参与主程序编译
```

## 使用说明

1. 点击 **打开** 或按 ⌘O 选择 CSV 文件。
2. 点击任意单元格，直接输入修改内容。
3. 点击 **保存** 或按 ⌘S 写回当前文件；**另存为** 可选择新路径。
4. **+行** / **+列** 可扩展表格。
5. 点击表头列标（A、B、C…）按该列排序；同一列再点一次切换升序 ▲ / 降序 ▼。

## 说明

- 第一行与数据行一样，均为可编辑内容（不单独剥离“表头”逻辑，便于通用 CSV 编辑）。
- Linux 文件对话框依赖 `zenity`（`sudo apt install zenity`）。
- 中文界面自动使用系统 CJK 字体（macOS: 冬青黑体；Windows: 微软雅黑）。也可设置 `CSV_EDITOR_FONT=/path/to/font.ttc`。
- **应用图标**：默认 `assets/icon.png`，可在 `assets/icon.conf` 中设置 `icon_path=`，或用环境变量 `CSV_EDITOR_ICON=/path/to/icon.png`（支持 PNG，自动生成 32/64/128/256 多尺寸，用于窗口、任务栏与 macOS 程序坞）。
- 垂直/水平滚动条滑块最小高度为 **2 个单元格**（56px）。
- 原基于 `vlang/ui` 的 `main.v` 需额外 `macos` 模块，当前环境未安装；本实现使用 V 标准库 `gg`，无需第三方 UI 依赖。

## 许可证

MIT License
