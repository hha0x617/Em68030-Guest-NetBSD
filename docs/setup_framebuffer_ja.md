# フレームバッファディスプレイ セットアップガイド (NetBSD)

本ガイドでは、Em68030 エミュレータの NetBSD ゲスト上でフレームバッファディスプレイ、
フレームバッファコンソール、および X Window System を設定する方法を説明します。

## 前提条件

- エミュレータのフレームバッファが設定 → Framebuffer で有効化されていること（[Em68030_WinUI3Cpp](https://github.com/hha0x617/Em68030_WinUI3Cpp) または [Em68030_CsWPF](https://github.com/hha0x617/Em68030_CsWPF) を参照）
- **カーネル**: MVME147_FB（genfb, wskbd, wsmouse ドライバ付き）— [リリース](https://github.com/hha0x617/Em68030-Guest-NetBSD/releases)またはソースからビルド（[README](../README.md) を参照）
- **ディスク容量**: 2 GB 以上（必要に応じて `expand-netbsd-disk` で拡張）

## パート 1: デバイスノードとフレームバッファコンソール

MVME147_FB カーネルで起動後、wscons デバイスノードの作成とフレームバッファ
ログインターミナルの有効化が初回のみ必要です。

### デバイスノードの作成

```sh
cd /dev
mknod ttyE0 c 210 0
mknod wskbd0 c 211 0
mknod wsmouse0 c 212 0
mknod wsmouse1 c 212 1
mknod wsmux0 c 213 0
mknod wsmux1 c 213 1
chmod 666 ttyE0 wskbd0 wsmouse0 wsmouse1 wsmux0 wsmux1
```

| デバイス | メジャー | マイナー | 説明 |
|---------|---------|---------|------|
| `/dev/ttyE0` | 210 | 0 | フレームバッファターミナル (wsdisplay) |
| `/dev/wskbd0` | 211 | 0 | キーボード |
| `/dev/wsmouse0` | 212 | 0 | マウス — 絶対座標 (X Window System) |
| `/dev/wsmouse1` | 212 | 1 | マウス — 相対座標 |
| `/dev/wsmux0` | 213 | 0 | キーボードマルチプレクサ |
| `/dev/wsmux1` | 213 | 1 | マウスマルチプレクサ |

### フレームバッファログインターミナルの有効化

`/etc/ttys` に以下の行を追加:

```
ttyE0   "/usr/libexec/getty Pc"   vt100   on  secure
```

リロード:

```sh
kill -HUP 1
```

フレームバッファウィンドウにログインプロンプトが表示されます。

### コンソールアーキテクチャ

- **シリアル (zstty0)** — メインコンソール。カーネルブートメッセージを受信。プライマリアクセスに使用。
- **フレームバッファ (ttyE0)** — サブコンソール。wscons/wsdisplay 経由の独立したログインターミナル。
  カーネルメッセージは受信しません（設計上 — シリアルがカーネルコンソールのまま）。

NetBSD は単一のカーネルコンソールデバイスのみをサポートします。フレームバッファをコンソールに
設定するとシリアルポートが完全に無効化されます。現在の設計では、フレームバッファを非コンソールの
wsdisplay ターミナルにすることで、両方を使用可能にしています。

## パート 2: X Window System

X Window System はフレームバッファ上にグラフィカルデスクトップ環境を提供します。
公式の NetBSD/mvme68k リリースには Xorg が含まれていないため、`wsfb` ドライバ付きの
カスタムビルド Xorg サーバーが必要です。

### 前提条件

- デバイスノード作成済み（パート 1）
- **X11 ベースセット**: NetBSD リリースの xbase, xcomp, xetc, xfont, xserver
- **Xorg サーバー**: [リリース](https://github.com/hha0x617/Em68030-Guest-NetBSD/releases)の `xserver-wsfb-mvme68k-<hash>.tgz`、またはローカルビルドの `xserver-wsfb-mvme68k.tgz`（[xorg/](../xorg/) を参照）

### 手順 1: X11 ベースセットのインストール

CD-ROM 経由でセットをゲストに転送:

```sh
mount -t cd9660 /dev/cd0a /mnt
cd /
for set in xbase xcomp xetc xfont xserver; do
    tar xpzf /mnt/${set}.tgz
    echo "${set} done"
done
umount /mnt
```

### 手順 2: wsfb ドライバ付き Xorg サーバーのインストール

Xorg サーバーパッケージを CD-ROM 経由で転送して展開:

```sh
mount -t cd9660 /dev/cd0a /mnt
cd /
tar xpzf /mnt/xserver-wsfb-mvme68k*.tgz
umount /mnt
ln -s /usr/X11R7/bin/Xorg /usr/X11R7/bin/X
```

> **注**: ファイル名はローカルビルドでは `xserver-wsfb-mvme68k.tgz`、リリースダウンロードでは `xserver-wsfb-mvme68k-<hash>.tgz` です。ワイルドカード `*` でどちらにも対応します。

### 手順 3: xorg.conf の作成

```sh
cat > /etc/X11/xorg.conf << 'EOF'
Section "ServerFlags"
    Option "AutoAddDevices" "false"
EndSection

Section "ServerLayout"
    Identifier   "Layout0"
    Screen       "Screen0"
    InputDevice  "Keyboard0" "CoreKeyboard"
    InputDevice  "Mouse0"    "CorePointer"
EndSection

Section "InputDevice"
    Identifier  "Keyboard0"
    Driver      "kbd"
    Option      "Protocol" "wskbd"
    Option      "Device"   "/dev/wskbd0"
EndSection

Section "InputDevice"
    Identifier  "Mouse0"
    Driver      "mouse"
    Option      "Protocol" "wsmouse"
    Option      "Device"   "/dev/wsmouse0"
EndSection

Section "Device"
    Identifier  "Card0"
    Driver      "wsfb"
    Option      "device"   "/dev/ttyE0"
    Option      "HWCursor" "false"
EndSection

Section "Screen"
    Identifier  "Screen0"
    Device      "Card0"
    DefaultDepth 16
    SubSection "Display"
        Depth   16
        Modes   "1024x768"
    EndSubSection
EndSection
EOF
```

主要な設定:
- **`AutoAddDevices false`** — ホットプラグによる kbd/mouse ドライバの無効化を防止
- **`HWCursor false`** — Em68030 の仮想フレームバッファに必要
- **`/dev/ttyE0`** — wsdisplay デバイスパスを明示指定

### 手順 4: X の起動

```sh
startx
```

フレームバッファウィンドウに X カーソルが表示されれば成功です。

## キーボード入力

フレームバッファウィンドウがフォーカスされているとき、キーボードイベントが
キャプチャされます。すべての標準キーがサポートされています（US キーボードレイアウト）。
特殊なショートカット:

- **Ctrl+Shift+V** — ホストクリップボードのテキストをキーイベントとして貼り付け

### 非 US の X11 キーボードレイアウト

emfe のフレームバッファ貼り付けは **US キーボードレイアウト** を前提として
Linux `KEY_*` スキャンコードを送信します。NetBSD の `em68030kbd` wscons ドライバは
Linux KEY_* コードを内部で AT Set 1 に変換しますが、レイアウト解釈は X の
xkb 層で行われます。`setxkbmap -query` で非 US レイアウトが表示される場合、
X アプリケーションでは文字が置換されます（JIS レイアウトでは Shift+9 が `(` ではなく
`)` に、Shift+0 が `)` ではなく `~` に、等）。

フレームバッファのログインターミナル（`ttyE0`/wsdisplay）はカーネルの wscons keymap を
使用しており通常は US 配列のため、テキストターミナルでの貼り付けは回避策なしで動作します。

**一時的な回避策** (現在の X セッションのみ):

```sh
setxkbmap us
```

**恒久的な対応**: `/etc/X11/xorg.conf.d/00-keyboard.conf` を作成 (ディレクトリが
なければ先に作成)。最小形はレイアウトのみを変更し、キーボードモデルは自動検出値を保持します:

```
Section "InputClass"
    Identifier "system-keyboard"
    MatchIsKeyboard "on"
    Option "XkbLayout" "us"
EndSection
```

キーボードモデルを明示的に指定したい場合、`setxkbmap -query` で現在のモデルを確認し、
対応する `Option "XkbModel" "<model>"` を追記してください。代表的な値:
`pc105` (欧州)、`pc106` (日本)、`pc104` (US)、`apple`。

## トラブルシューティング

### フレームバッファウィンドウに何も表示されない

- エミュレータの設定 → Framebuffer でフレームバッファが有効になっていることを確認
- MVME147_FB カーネル（GENERIC ではない）を使用していることを確認
- `dmesg | grep genfb` でフレームバッファの検出を確認

### フレームバッファにログインプロンプトが表示されない

- `/etc/ttys` に `ttyE0` エントリがあることを確認
- デバイスノードが存在することを確認: `ls -la /dev/ttyE0 /dev/wskbd0`
- `kill -HUP 1` で ttys をリロード

### X サーバが起動しない

- ログを確認: `cat /var/log/Xorg.0.log | grep EE`
- X11 ベースセットがインストールされていることを確認: `ls /usr/X11R7/bin/xterm`
- Xorg サーバーがインストールされていることを確認: `ls /usr/X11R7/bin/Xorg`
- シンボリックリンクが存在することを確認: `ls -la /usr/X11R7/bin/X`

### X でキーボード/マウスが動作しない

- xorg.conf に `AutoAddDevices false` が設定されていることを確認
- デバイスノードが存在することを確認: `ls -la /dev/wskbd0 /dev/wsmouse0`
- Xorg.0.log で入力デバイスエラーを確認
