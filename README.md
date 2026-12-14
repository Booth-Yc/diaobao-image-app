# 碉堡了 · AI 生图桌面助手

> 一个用 AppleScript + Shell 写的 macOS 桌面生图小工具：单窗口输入文字描述或粘贴参考图，一键调用图像生成 API，自动保存并打开图片。

这是我在探索 AI 应用落地时做的一个本地小工具。它把「调用大模型 API」这件原本要在终端敲命令的事，包装成一个普通用户双击就能用的 macOS 应用——**这正是一个最小可用的 AI 产品雏形：把技术能力封装成用户体验。**

## 功能

- **文生图**：输入提示词，调用 `/images/generations` 生成图片
- **参考图编辑**：粘贴或指定一张参考图 + 修改要求，调用 `/images/edits` 做局部编辑
- **剪贴板图片粘贴**：窗口内 ⌘V 直接粘贴剪贴板里的图片作为参考图
- **自动生成并打开**：生成完成后自动保存到本地并打开预览
- **原生 macOS 界面**：AppleScriptObjC 构建的原生窗口，无需浏览器

## 技术构成

| 文件 | 作用 |
|---|---|
| `main.applescript` | macOS 原生窗口界面（AppleScriptObjC + AppKit） |
| `hangzhale-image.sh` | 文生图脚本（构造请求、解析 b64/url 响应） |
| `hangzhale-image-edit.sh` | 参考图编辑脚本（multipart 上传图片） |

- **界面层**：AppleScriptObjC，用 `NSWindow` / `NSTextField` / `NSImageView` 搭原生 UI
- **shell 层**：zsh 薄封装，只做参数解析与输入校验
- **调用层**：`image_client.py`，Python 标准库 `urllib` 发请求，带指数退避重试、超时、分层错误处理、原子写入，处理 base64 与 URL 两种返回
- **集成层**：AppleScript 调用 shell 脚本，解析输出、自动打开结果

> 工程化说明：网络逻辑从 shell heredoc 抽成独立可测试模块，13 个单元测试用 mock 拦截 HTTP，无需真实密钥即可验证全部路径。设计细节见 `ARCHITECTURE.md`。

## 安全设计（重要）

项目最初把 API Key 硬编码在脚本里——这是**绝对不能公开**的做法（会被爬虫扫走盗刷）。本版本已改为：

```bash
export HANGZHALE_API_KEY="你的密钥"
```

密钥只从环境变量读取，代码里不再包含任何真实凭据。同时支持自定义 API 地址与模型：

```bash
export HANGZHALE_BASE_URL="https://your-api-endpoint/v1"
export HANGZHALE_MODEL="gpt-image-2"
```

## 使用

```bash
# 1. 设置密钥
export HANGZHALE_API_KEY="你的密钥"

# 2. 命令行文生图
./hangzhale-image.sh "一只戴墨镜的猫，赛博朋克风格"

# 3. 参考图编辑
./hangzhale-image-edit.sh ~/Pictures/photo.png "把背景换成蓝天"

# 4. macOS 应用
# 用 osacompile 编译 main.applescript 为 .app，并把两个 .sh 和 image_client.py
# 一起放进 Contents/Resources/ 目录（源码中路径已按应用包位置动态解析）
```

生成的图片保存在 `~/Pictures/HangzhaleImage/`。

**测试**（无需密钥和网络）：
```bash
python3 -m unittest discover -s tests -v   # 13 个单元测试，mock HTTP
zsh -n hangzhale-image.sh                   # shell 语法检查
```

## 这个作品说明了什么

- **工程落地能力**：不是停留在「我会调 API」，而是做成一个别人也能用的完整工具
- **问题拆解能力**：界面、请求、响应解析、异常处理分层处理
- **安全意识**：懂得密钥管理、凭据不入库这些工程常识
- **快速原型**：从想法到可用工具，用最轻的技术栈实现闭环

---

*注：本项目为个人学习作品。API 接口与密钥需自行配置，仓库不含任何真实凭据。*
