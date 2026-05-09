# Em68030-Guest-NetBSD

[English documentation (README.md)](README.md)

Em68030 MC68030/MVME147 エミュレータ
([Em68030_WinUI3Cpp](https://github.com/hha0x617/Em68030_WinUI3Cpp),
[Em68030_CsWPF](https://github.com/hha0x617/Em68030_CsWPF))
用の NetBSD ゲスト側カーネルパッチ、ドライバ、設定ファイルです。

*リポジトリ固有のアセット (`drivers/` 以下の `em68030fb` /
`em68030input` ドライバ、`patches/` のカーネルパッチ、`configs/` の
カーネル設定、`xorg/` の Xorg ビルドスクリプト、`docker/` および
`build.sh` / `build.ps1` のビルドスクリプト、GitHub Actions
ワークフロー) は [Claude Code](https://docs.anthropic.com/en/docs/claude-code)
との vibe coding で開発しています。上流の NetBSD ソース (カーネル
および `xsrc`) は AI 生成ではありません — ビルド時に
cdn.netbsd.org からそのまま取得しています。*

## ライセンス

本リポジトリは 2-clause BSD ライセンスでライセンスされています。詳細は [LICENSE](LICENSE) を参照してください。

エミュレータ本体は別リポジトリで Apache License 2.0 のもとライセンスされています
([Em68030_WinUI3Cpp](https://github.com/hha0x617/Em68030_WinUI3Cpp),
[Em68030_CsWPF](https://github.com/hha0x617/Em68030_CsWPF))。

リリース成果物 `xserver-wsfb-mvme68k-*.tgz` には NetBSD 上流の
`xsrc` ツリーからビルドされた Xorg バイナリが含まれます。これら
のコンポーネントは元の MIT / Xorg ライセンスを維持しています。
正式なライセンス本文は、ビルドスクリプトが取得元としている上流
NetBSD `xsrc` 配布
([cdn.netbsd.org/.../xsrc.tgz](https://cdn.netbsd.org/pub/NetBSD/NetBSD-10.1/source/sets/xsrc.tgz))
を参照してください。現時点ではバイナリ tarball 内に `COPYING` /
license ファイルは同梱されていません — 同梱対応は follow-up と
して扱います。

## ビルド済みバイナリ

ビルド済みカーネルイメージは
[Releases](https://github.com/hha0x617/Em68030-Guest-NetBSD/releases) ページで入手できます。

`netbsd-*` をダウンロードし、エミュレータの **File > Open ELF** でロードしてください。

## 機能

- **フレームバッファディスプレイ** — `genfb(4)` / `wsdisplay(4)` による 1024x768x16bpp グラフィカルコンソール
- **キーボード入力** — `wskbd(4)` による wscons キーボード（US キーマップ、AT Set 1 互換）
- **マウス入力** — X Window System 用の絶対座標 + gpm 用の相対座標
- **デュアルコンソール** — シリアルコンソール（メイン）とフレームバッファコンソール（サブ）が独立動作

## 内容

### drivers/

| ディレクトリ | ファイル | 説明 |
|-------------|---------|------|
| `em68030fb/` | `em68030fb.c` | フレームバッファドライバ — EMFB レジスタ (`$FFFE8000`) を読み取り、VRAM をマップし、`genfb(4)` をアタッチ |
| `em68030input/` | `em68030kbd.c` | キーボードドライバ — EMKM イベント FIFO (`$FFFE9000`) をポーリングし、Linux KEY_* を AT スキャンコードに変換 |
| `em68030input/` | `em68030mouse.c` | マウスドライバ — 絶対座標ポーリング + `wsmouse(4)` 経由の相対デルタ配信 |

### patches/

| ファイル | 説明 |
|---------|------|
| `01-files-mvme68k.patch` | em68030fb, emkbd, emmouse デバイスを `files.mvme68k` に登録 |
| `02-mainbus-emfb.patch` | MVME147 メインバスデバイスリストに emkbd, emmouse, genfb を追加 |
| `03-intiotop147-extend.patch` | INTIOTOP147 を `0xFFFE5000` から `0xFFFEA000` に拡張（EMFB/EMKM I/O 範囲を含む） |
| `04-majors-ws.patch` | mvme68k に wscons デバイスメジャー番号 (`majors.ws`) を追加 |

### configs/

**MVME147_FB** — GENERIC をベースに Em68030 固有の追加を行ったカーネル設定です。

**GENERIC からの主な差分:**

| カテゴリ | オプション | 説明 |
|---------|----------|------|
| ターゲットボード | `options MVME147` のみ | GENERIC は全 mvme68k ボードを含むが、MVME147_FB は MVME147 のみ |
| フレームバッファ | `genfb0 at mainbus0` | `genfb(4)` 経由の Em68030 仮想フレームバッファ |
| キーボード | `emkbd0 at mainbus0`, `wskbd* at emkbd?` | `wskbd(4)` 経由の Em68030 仮想キーボード |
| マウス | `emmouse0 at mainbus0`, `wsmouse* at emmouse?` | `wsmouse(4)` 経由の Em68030 仮想マウス |
| wscons | `wsdisplay* at genfb?`, `pseudo-device wsmux` | フレームバッファコンソールと入力マルチプレクサ |
| wscons オプション | `WSEMUL_VT100`, `WSDISPLAY_COMPAT_USL`, `PCKBD_LAYOUT="KB_US"` | VT100 エミュレーション、VT ハンドリング、US キーボードレイアウト |
| wscons カラー | `WS_DEFAULT_FG=WHITE`, `WS_DEFAULT_BG=BLACK`, `WS_KERNEL_FG=GREEN` | コンソールカラースキーム |
| ファイルシステム | `PROCFS`, `TMPFS`, `PTYFS`, `CD9660`, `KERNFS`, `MFS`, `NFS` | GENERIC はこれら以外も含む。MVME147_FB は最も一般的に必要なセットを含む |

**GENERIC から維持されているオプション:**
- `FPSP` — MC68040/68881 浮動小数点サポート
- `INET`, `INET6` — IPv4/IPv6 ネットワーク
- `WAPBL` — Write-ahead physical block logging（FFS ジャーナリング）
- `COMPAT_AOUT_M68K` + `compat_netbsd09.config` — バイナリ互換性
- SCSI サブシステム (`wdsc0`, `sd*`, `cd*`) — MVME147 WD33C93 SCSI コントローラ
- ネットワーク (`le0 at pcc?`) — MVME147 AMD LANCE Ethernet
- シリアル (`zsc*`, `zstty*`) — Z8530 SCC シリアルコンソール

## ドキュメント

| ガイド | 説明 |
|--------|------|
| [ゲストセットアップ](#ゲストセットアップ) | procfs およびその他の初回ゲスト設定 |
| [フレームバッファディスプレイ セットアップ](docs/setup_framebuffer_ja.md) | デバイスノード、フレームバッファコンソール、X Window System のセットアップ |
| [Framebuffer Display Setup](docs/setup_framebuffer.md) | English version |

## ゲストセットアップ

### procfs の有効化

MVME147_FB カーネルには `PROCFS` サポートが含まれています。マウントするには:

```sh
mkdir -p /proc
mount -t procfs procfs /proc
```

起動時に自動マウントするには `/etc/fstab` に追加:

```
procfs  /proc  procfs  rw  0  0
```

一部のツール（例: `top`, `ps aux`, 一部の pkgsrc パッケージ）は `/proc` のマウントが必要です。

## Xorg のビルド

`xorg/` ディレクトリには `wsfb` ドライバ付き Xorg サーバーのビルドスクリプトが含まれています。
公式の NetBSD/mvme68k リリースには Xorg が含まれていないため、このプラットフォーム向けに
パッチを適用してクロスコンパイルします。

ビルド済みバイナリは
[Releases](https://github.com/hha0x617/Em68030-Guest-NetBSD/releases) ページで入手できます。

NetBSD ソース (`src-netbsd-10.zip`) と X11 ソース (`xsrc.tgz`) が同じディレクトリに必要です。
ビルドはハイブリッドアプローチを使用: ライブラリにはビルド済みバイナリセット、
Xorg サーバーはクロスコンパイルします。

```bash
./xorg/build-xorg.sh /path/to/src-netbsd-10.zip
```

出力: `xorg/output/xserver-wsfb-mvme68k.tgz`

## ビルド

### Docker による簡易ビルド（推奨）

Docker と NetBSD ソース zip (`src-netbsd-10.zip`) が必要です。

**Linux / macOS / WSL:**
```bash
./build.sh /path/to/src-netbsd-10.zip
```

**Windows (PowerShell):**
```powershell
.\build.ps1 D:\path\to\src-netbsd-10.zip
```

カーネルイメージは `output/netbsd` に出力されます。

### 手動ビルド

**前提条件:**
- NetBSD ソースツリー (netbsd-10 ブランチ)
- m68k クロスコンパイラ (`m68k--netbsd-gcc`)

### パッチの適用

```bash
cd /path/to/netbsd-10/src
for patch in /path/to/Em68030-Guest-NetBSD/patches/*.patch; do
    patch -p1 < "$patch"
done
```

### ドライバソースのコピー

```bash
cp /path/to/Em68030-Guest-NetBSD/drivers/em68030fb/em68030fb.c \
   /path/to/Em68030-Guest-NetBSD/drivers/em68030input/em68030kbd.c \
   /path/to/Em68030-Guest-NetBSD/drivers/em68030input/em68030mouse.c \
   /path/to/netbsd-10/src/sys/arch/mvme68k/dev/
```

### カーネル設定のコピー

```bash
cp /path/to/Em68030-Guest-NetBSD/configs/MVME147_FB \
   /path/to/netbsd-10/src/sys/arch/mvme68k/conf/
```

### カーネルのビルド

```bash
cd /path/to/netbsd-10/src
./build.sh -m mvme68k -u tools
./build.sh -m mvme68k -u kernel=MVME147_FB
```

生成されたカーネルは `obj/sys/arch/mvme68k/compile/MVME147_FB/netbsd` にあります。
エミュレータの **File > Open ELF** でロードしてください。

## 関連プロジェクト

- [Em68030_WinUI3Cpp](https://github.com/hha0x617/Em68030_WinUI3Cpp) — エミュレータ (C++/WinUI3)
- [Em68030_CsWPF](https://github.com/hha0x617/Em68030_CsWPF) — エミュレータ (C#/WPF)
- [Em68030-Guest-Linux](https://github.com/hha0x617/Em68030-Guest-Linux) — Linux ゲストコンポーネント

## 謝辞

このプロジェクトは、NetBSD/mvme68k を現代のシステム上で使用可能に保ち続けている
NetBSD コミュニティの継続的な活動に依存しています。以下のプロジェクトとその
メンテナーの方々に、心より感謝申し上げます:

- **The NetBSD Project** — 「もちろん NetBSD は動きます (Of course it runs NetBSD)」
  という長年の姿勢と、NetBSD/mvme68k をビルド・テスト・リリースし続けて
  いただいていることに感謝します。このリポジトリの NetBSD カーネルドライバ
  (`em68030fb`, `em68030kbd`, `em68030mouse`) は、NetBSD の `wsdisplay` / `wsfb` /
  `wskbd` / `wsmouse` フレームワーク上に実装されていますが、これらのフレームワーク自体も
  NetBSD ドライバコミュニティの長年の共同作業の成果です。
  https://www.netbsd.org/ports/mvme68k/

- **`port-mvme68k` のメンテナーの方々** — カーネルの継続的な変更、pkgsrc の更新、
  ツールチェインの進化に対応しつつ mvme68k ポートを機能させ続けていただいていることに
  感謝します。皆様の活動なしには、このエミュレータの NetBSD ゲストは存在しません。

- **X.Org Foundation** — Xorg サーバおよび wsfb ドライバに感謝します。このリポジトリは
  `xorg/` 以下の設定ファイルに加えて、NetBSD/mvme68k 用にビルドした Xorg バイナリを
  Releases ページで配布しています。エミュレート環境の m68k マシン上で X Window System
  を動作させられるのは、Xorg コミュニティが珍しいアーキテクチャやフレームバッファ
  デバイスをサポート対象として扱ってくださっているからです。
  https://www.x.org/wiki/

皆様の継続的な活動によって、このプロジェクトが成立しています。

## 貢献とポリシー

- 貢献ワークフロー: [`CONTRIBUTING.md`](CONTRIBUTING.md)
- 行動規範: [`CODE_OF_CONDUCT.md`](CODE_OF_CONDUCT.md)（Contributor Covenant 2.1 準拠）
- セキュリティ: [`SECURITY.md`](SECURITY.md)
