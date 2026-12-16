<div align="center">

<img src="assets/branding/logo.png" alt="Celestial logo" width="112" />

# Celestial

**A fast, local-first desktop API client. Design, test and document HTTP APIs in a workspace you own, version-controlled with Git and shared with your team.**

Folder-based workspaces · Built-in Git and terminal · Every auth type · Every body format · Dart pre/post scripts · Response history · Custom themes

<br />

![Flutter](https://img.shields.io/badge/Flutter-3.44-02569B?style=for-the-badge&logo=flutter&logoColor=white)
![Dart](https://img.shields.io/badge/Dart-3.12-0175C2?style=for-the-badge&logo=dart&logoColor=white)
![Riverpod](https://img.shields.io/badge/Riverpod-3.5-00B4AB?style=for-the-badge&logo=flutter&logoColor=white)
![go_router](https://img.shields.io/badge/go__router-18-02569B?style=for-the-badge&logo=flutter&logoColor=white)
<br />
![dart_eval](https://img.shields.io/badge/dart__eval-scripting-0175C2?style=for-the-badge&logo=dart&logoColor=white)
![Git](https://img.shields.io/badge/Git-built--in-F05032?style=for-the-badge&logo=git&logoColor=white)
![PowerShell](https://img.shields.io/badge/PowerShell-terminal-5391FE?style=for-the-badge&logo=powershell&logoColor=white)
![C++](https://img.shields.io/badge/Win32-C++_runner-00599C?style=for-the-badge&logo=cplusplus&logoColor=white)
![License](https://img.shields.io/badge/License-MIT-yellow?style=for-the-badge)
<br />
![Windows](https://img.shields.io/badge/Windows-10_|_11-0078D4?style=flat-square&logo=windows11&logoColor=white)
![Version](https://img.shields.io/badge/version-0.1.0-8A5CF6?style=flat-square)
![Status](https://img.shields.io/badge/status-active_development-22C55E?style=flat-square)

[Why Celestial](#-why-celestial) · [Get Started](#-get-started) · [Features](#-features) · [Workspace Format](#-workspace-format) · [Scripting](#-scripting) · [Shortcuts](#%EF%B8%8F-keyboard-shortcuts) · [Architecture](#%EF%B8%8F-architecture) · [Project Structure](#-project-structure)

</div>

---

## 💡 Why Celestial

Most API clients keep your collections in a cloud account or an opaque database. Celestial does the opposite: **your workspace is just a folder**.

- 📂 **Open any folder** and it becomes a workspace. Each request is one readable `*.request.json` file.
- 🌿 **Git is first-class.** Branch, stage, commit, pull and push without leaving the app, and review API changes in normal pull requests.
- 🤝 **Share by committing.** Teammates clone the repo and get the same requests, environments and saved example responses.
- 🔒 **Local by default.** No account, no sync service, no telemetry. Response history stays in a git-ignored `.celestial/` folder.

---

## 🚀 Get Started

### Requirements

| Tool | Version | Needed for |
|---|---|---|
| 🐦 [Flutter](https://docs.flutter.dev/get-started/install/windows/desktop) | 3.44+ (Dart 3.12+) | Building and running the app |
| 🛠️ Visual Studio 2022 | "Desktop development with C++" workload | The Windows runner |
| 🌿 [Git](https://git-scm.com) | any recent (optional) | The Source Control panel |

> 💡 Celestial needs **no native Flutter plugins and no external runtimes**. Window chrome, file drag-and-drop, the clipboard and file dialogs live in the Win32 runner, and scripts run on an interpreter built into the app. Windows Developer Mode is not required, and end users do not need Node.js, Dart or anything else installed.

### ▶️ Run from source

```bash
git clone <your-repo-url> celestial
cd celestial
flutter pub get
flutter run -d windows
```

### 📦 Build a release

```bash
flutter build windows --release
```

The app is written to `build/windows/x64/runner/Release/`. Ship the whole folder: `celestial.exe` and its `data/` directory and DLLs.

### 🧭 First launch

1. Click **Open Folder** and pick any directory, empty or an existing repo.
2. Celestial adds a `celestial.workspace.json` manifest, a `Local` environment and a `.gitignore` entry for `.celestial/`.
3. Press **Ctrl + N** to create a request, then **Ctrl + Enter** to send it.

---

## ✨ Features

### 📡 Requests

| | Feature | Description |
|---|---|---|
| 🧾 | **Methods & params** | All HTTP methods, a query-param table synced with the URL, and headers with per-row toggles. |
| 🔐 | **Authentication** | None, Basic, Bearer, API Key, JWT (signed in-app), Digest, OAuth 1.0, OAuth 2.0 and AWS Signature v4. |
| 🎟️ | **OAuth 2.0 flows** | Client credentials, password, and authorization code with PKCE. The app opens a browser and listens on a loopback redirect. Tokens refresh with one click. |
| 📦 | **Body formats** | `none`, `form-data` (text **and file** fields), `x-www-form-urlencoded`, `raw` (JSON · JavaScript · Text · HTML · XML) and `binary` file uploads. |
| 🧩 | **Variables** | `{{variable}}` everywhere. Type `{{` in any field for autocomplete with arrow keys, mouse and Tab. |
| 🌍 | **Environments** | Multiple environments per workspace, stored in `environments/*.env.json` and switchable in one click. |

### 📥 Responses

| | Feature | Description |
|---|---|---|
| 🎨 | **Body viewer** | Syntax-highlighted, pretty-printed JSON with a raw toggle. |
| 🧾 | **Raw tab** | The exact HTTP request and response on the wire: request line, every header and body. |
| ✅ | **Tests tab** | PASS / FAIL / SKIP results from scripts, script errors with line numbers and console output. |
| 🕘 | **History** | The last 50 responses per request are recorded automatically and survive restarts. |
| 🔖 | **Saved responses** | Pin any response with a name. It is stored next to the request so the team sees it in git. |

### 🧰 Workspace & tools

| | Feature | Description |
|---|---|---|
| 🗂️ | **Explorer** | Drag and drop, Ctrl/Alt to copy, cut/copy/paste with the Windows clipboard, and dropping files in from File Explorer. |
| ✏️ | **Inline rename** | Click the request name in the breadcrumb to rename the file in place. |
| 🌿 | **Source control** | Branch status, staged and unstaged changes, discard, commit, pull, push and recent commits. |
| 💻 | **Terminal** | A built-in PowerShell (`pwsh` if installed) terminal rooted at the workspace. |
| 🪟 | **Resizable layout** | Explorer, request, response and inspector panels that resize, close and remember their sizes. |
| 🎨 | **Themes** | Dark (**Nebula**, **Matrix**) and light (**Lunar**, **Daybreak**) presets, plus a theme editor for your own. Your choice is saved across restarts. |
| 🪟 | **Custom window chrome** | A frameless title bar with native snap, resize and maximize behaviour. |

---

## 📁 Workspace Format

Everything is plain, diff-friendly JSON:

```
my-api/
├── celestial.workspace.json          # workspace manifest
├── .gitignore                        # contains .celestial/
├── environments/
│   ├── Local.env.json
│   └── Production.env.json
├── users/
│   ├── Get user.request.json         # one file per request
│   ├── Get user.responses.json       # saved example responses (committed)
│   └── Create user.request.json
└── .celestial/                       # local only, never committed
    └── history/
        └── users/
            └── Get user.history.json # automatic response history
```

<details>
<summary><b>Example <code>*.request.json</code></b></summary>

```json
{
  "schema": 1,
  "name": "Create user",
  "method": "POST",
  "url": "{{baseUrl}}/users",
  "params": [],
  "headers": [
    { "key": "Accept", "value": "application/json", "enabled": true }
  ],
  "body": {
    "type": "raw",
    "language": "json",
    "content": "{\n  \"name\": \"{{userName}}\"\n}",
    "form": []
  },
  "auth": { "type": "bearer", "token": "{{token}}" },
  "scripts": {
    "post": "cel.test('Created', () {\n  expect(cel.response.code).toBe(201);\n});"
  }
}
```

</details>

Renaming, moving, duplicating or deleting a request in the explorer carries its saved responses and history along with it.

---

## 🧪 Scripting

Each request can have a **pre-request** and a **post-response** script, written in **Dart**. Scripts run on [dart_eval](https://pub.dev/packages/dart_eval), a Dart interpreter bundled with the app, so they work on any machine with nothing extra installed. Each script can be switched on or off without deleting it.

```dart
// Pre-request: sign the payload and stamp the request
final secret = cel.environment.get('secret') ?? '';
final signature = cel.crypto.hmacSha256(secret, cel.request.body);
cel.request.headers.upsert('X-Signature', signature);
cel.variables.set('requestId', cel.crypto.uuid());
```

```dart
// Post-response: test and chain
final data = cel.response.json();

cel.test('Status is 200', () {
  expect(cel.response.code).toBe(200);
});

cel.test('Returns the user', () {
  expect(data).toHaveKey('id');
  expect(data['roles']).toContain('admin');
});

cel.environment.set('userId', data['id']);
```

| API | What it does |
|---|---|
| `cel.request` | Read or change `method`, `url`, `headers` (`get`, `upsert`, `remove`) and `body` before sending. `json()` and `setJson()` work with JSON bodies. |
| `cel.response` | `code`, `status`, `headers`, `header(name)`, `text()`, `json()`, `time`, `size`, `ok` |
| `cel.environment` / `cel.variables` | `get`, `set`, `unset`, `has`, `toMap`. Environment changes are saved to the active environment. |
| `cel.replaceIn(text)` | Resolve `{{variables}}` in any string |
| `cel.test(name, body)` | A named test, sync or `async`. `cel.skip(name)` marks a test as skipped. |
| `expect(value)` | `toBe`, `toEqual` (deep), `toContain`, `toHaveKey`, `toHaveLength`, `toBeGreaterThan`, `toBeLessThan`, `toBeBetween`, `toMatch`, `toBeA`, `toBeNull`, `toBeTrue`, `toBeEmpty`, with `.not` to negate |
| `cel.crypto` | `hmac` / `hmacSha256`, `hash` / `sha256` / `md5`, `base64Encode` / `base64Decode`, `uuid`, `randomHex` |
| `await cel.sendRequest(url, ...)` | Send another HTTP request (`method`, `headers` and `body` are optional) |
| `print` / `cel.log` · `info` · `warn` · `error` | Output shown in the response's Tests tab |

Scripts can use the usual Dart language features: `dart:core` and `dart:convert`, collections, closures, `async`/`await` and `try`/`catch`. Each run is isolated and stopped after 15 seconds. Scripts are compiled in the background when a request is opened or edited and then cached, so a script usually runs in a few milliseconds.

---

## ⌨️ Keyboard Shortcuts

Shortcuts work wherever the focus is, including inside text fields.

| Shortcut | Action |
|---|---|
| `Ctrl` + `Enter` | Send the active request (press again to cancel) |
| `Ctrl` + `S` | Save **everything**: all unsaved requests and environments |
| `Ctrl` + `N` | New request |
| `Ctrl` + `O` | Open a workspace folder |
| `Ctrl` + `W` | Close the active tab |
| `Ctrl` + `B` | Toggle the explorer |
| `Ctrl` + `J` | Toggle the response panel |
| `Ctrl` + `` ` `` | Open the terminal |
| `Ctrl` + `C` / `X` / `V` | Copy, cut and paste in the explorer |
| `F2` / `Del` | Rename or delete in the explorer |
| `{{` then `↑` `↓` `Tab` | Insert an environment variable |

---

## 🏗️ Architecture

```mermaid
flowchart LR
    UI([🖥️ Flutter UI<br/>custom widget kit]) --> APP[Application<br/>Riverpod notifiers]
    APP --> DATA[Data layer<br/>repositories · services]

    DATA --> FS[(📂 Workspace folder<br/>*.request.json · *.env.json)]
    DATA --> LOCAL[(🗄️ .celestial/<br/>response history)]
    DATA --> NET{{🌐 HTTP client<br/>auth signer · body builder}}
    DATA --> EVAL[[🎯 dart_eval<br/>script interpreter · isolate]]
    DATA --> GIT[[🌿 git CLI]]
    DATA --> PS[[💻 PowerShell]]

    UI <-->|MethodChannels| RUNNER[🪟 Win32 runner · C++<br/>frame · drag & drop · clipboard · file dialog]
```

**Key design decisions**

- **Feature-first clean architecture.** Each feature in `lib/features/<feature>/` is split into `domain`, `data`, `application` and `presentation`. Shared building blocks live in `lib/core`.
- **The file system is the database.** Repositories read and write plain JSON, and a file watcher keeps the explorer in sync with changes made outside the app, such as `git pull`.
- **Plugin-free native layer.** Windows features are implemented directly in the C++ runner and exposed over two MethodChannels, `celestial/window` and `celestial/files`.
- **Sandboxed scripts.** Dart scripts are compiled and run by an embedded interpreter in a separate isolate with a 15-second limit, so a bad script can never freeze the UI, and nothing needs to be installed.

---

## 🧱 Project Structure

```
celestial/
├── assets/branding/            # logo
├── lib/
│   ├── app/                    # app root, theming bootstrap
│   ├── router/                 # go_router configuration
│   ├── pages/home/             # welcome & workspace entry
│   ├── core/
│   │   ├── models/             # shared value types (KeyValue)
│   │   ├── platform/           # native file bridge (drop, clipboard, dialogs)
│   │   ├── settings/ storage/  # persisted app settings (%APPDATA%\celestial)
│   │   ├── theme/              # palettes and typography
│   │   ├── ui/                 # widget kit: panels, chips, editors, autocomplete
│   │   └── window/             # custom title bar and window controls
│   └── features/
│       ├── workspace/          # folder model, requests, environments, auth model
│       ├── explorer/           # tree, drag & drop, clipboard
│       ├── editor/             # request tabs, params, auth, body, scripts
│       ├── http/               # sending, auth signing, OAuth 2, response viewer
│       ├── scripting/          # Dart script runtime, host bridge and cel API
│       ├── history/            # response history and saved responses
│       ├── vcs/                # git integration
│       ├── terminal/           # PowerShell terminal
│       ├── appearance/         # theme picker and editor
│       └── layout/             # shell, panels, status bar, global shortcuts
└── windows/runner/             # Win32 host: frame, file bridge, OLE drag & drop
```

---

## 🛠️ Tech Stack

<table>
<tr>
<td valign="top" width="50%">

**App**
- Flutter 3.44, Dart 3.12
- Riverpod 3 (Notifier API)
- go_router 18
- `http`, `crypto`, `path`, `dart_eval`
- Custom design system, no third-party UI kit

</td>
<td valign="top" width="50%">

**Platform**
- Win32 C++ runner with DWM custom frame
- OLE `IDropTarget` and `CF_HDROP` clipboard
- `IFileOpenDialog` native file picker
- dart_eval interpreter for Dart scripts
- Git CLI and PowerShell integration

</td>
</tr>
</table>

---

## 🗺️ Roadmap

- [ ] macOS and Linux runners
- [ ] Collection runner with data files
- [ ] Import from Postman and OpenAPI
- [ ] WebSocket, GraphQL and gRPC requests
- [ ] Code generation (cURL, fetch, Dart, Python)

---

## 📄 License

Released under the [MIT License](LICENSE). © 2026 Varshit Tyagi.

<div align="center">
<br />

Made with 💜 by **Varshit Tyagi**

⭐ Star this repo if you find it useful!

</div>
