#!/bin/zsh
# Builds VIctory Launcher.app and the preload splash helper cleanly using only
# macOS Command Line Tools (swiftc, iconutil, codesign — zero Xcode needed).
set -eu

SCRIPT_DIR="${0:A:h}"
ROOT="${SCRIPT_DIR:h:h}"
cd "$ROOT"

command -v swiftc >/dev/null 2>&1 || {
  echo "error: swiftc not found. Install Xcode Command Line Tools (xcode-select --install)." >&2
  exit 1
}

APP_DIR="$ROOT/VIctory Launcher.app"
CONTENTS="$APP_DIR/Contents"
MACOS_DIR="$CONTENTS/MacOS"
RES_DIR="$CONTENTS/Resources"

mkdir -p "$MACOS_DIR" "$RES_DIR" "$ROOT/target/macos"

echo "==> Compiling VIctory Launcher..."
swiftc -O -framework AppKit -framework QuartzCore \
  "$ROOT/tools/macos/launcher.swift" \
  -o "$MACOS_DIR/VIctoryLauncher"

echo "==> Compiling preload splash helper..."
swiftc -O -framework AppKit -framework QuartzCore \
  "$ROOT/tools/macos/preload-window.swift" \
  -o "$ROOT/target/macos/preload-window"

# Generate procedural squircle AppIcon.icns so zero binary assets live in git.
if command -v iconutil >/dev/null 2>&1; then
  tmp_dir="$(mktemp -d "${TMPDIR:-/tmp}/victory-icon.XXXXXX")"
  iconset="$tmp_dir/AppIcon.iconset"
  mkdir -p "$iconset"
  /usr/bin/swift - "$iconset" <<'SWIFT'
import AppKit
import Foundation

let outDir = URL(fileURLWithPath: CommandLine.arguments[1])
let sizes: [(String, Int)] = [
    ("icon_16x16.png", 16),
    ("icon_16x16@2x.png", 32),
    ("icon_32x32.png", 32),
    ("icon_32x32@2x.png", 64),
    ("icon_128x128.png", 128),
    ("icon_128x128@2x.png", 256),
    ("icon_256x256.png", 256),
    ("icon_256x256@2x.png", 512),
    ("icon_512x512.png", 512),
    ("icon_512x512@2x.png", 1024),
]

for (name, px) in sizes {
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: px,
        pixelsHigh: px,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    )!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let ctx = NSGraphicsContext.current!.cgContext
    let s = CGFloat(px)
    let rect = CGRect(x: s * 0.06, y: s * 0.06, width: s * 0.88, height: s * 0.88)
    let path = CGPath(roundedRect: rect, cornerWidth: s * 0.22, cornerHeight: s * 0.22, transform: nil)
    ctx.addPath(path)
    ctx.clip()

    let bgColors = [
        NSColor(calibratedRed: 0.16, green: 0.05, blue: 0.26, alpha: 1.0).cgColor,
        NSColor(calibratedRed: 0.06, green: 0.02, blue: 0.12, alpha: 1.0).cgColor,
    ] as CFArray
    if let bg = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: bgColors, locations: [0, 1]) {
        ctx.drawLinearGradient(bg, start: CGPoint(x: 0, y: s), end: CGPoint(x: s, y: 0), options: [])
    }

    let para = NSMutableParagraphStyle()
    para.alignment = .center
    let font = NSFont.systemFont(ofSize: s * 0.44, weight: .black)
    let text = NSAttributedString(
        string: "VI",
        attributes: [
            .font: font,
            .foregroundColor: NSColor(calibratedRed: 1.0, green: 0.44, blue: 0.58, alpha: 1.0),
            .paragraphStyle: para,
        ]
    )
    let textRect = CGRect(x: 0, y: s * 0.23, width: s, height: s * 0.56)
    text.draw(in: textRect)
    NSGraphicsContext.restoreGraphicsState()

    if let png = rep.representation(using: .png, properties: [:]) {
        try? png.write(to: outDir.appendingPathComponent(name))
    }
}
SWIFT
  iconutil -c icns "$iconset" -o "$RES_DIR/AppIcon.icns" || true
  rm -rf "$tmp_dir"
fi

printf '%s\n' "$ROOT" > "$RES_DIR/repo-root.txt"

cat > "$CONTENTS/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleDevelopmentRegion</key>
  <string>en</string>
  <key>CFBundleDisplayName</key>
  <string>VIctory Launcher</string>
  <key>CFBundleExecutable</key>
  <string>VIctoryLauncher</string>
  <key>CFBundleIconFile</key>
  <string>AppIcon</string>
  <key>CFBundleIdentifier</key>
  <string>dev.victory.macos.launcher</string>
  <key>CFBundleInfoDictionaryVersion</key>
  <string>6.0</string>
  <key>CFBundleName</key>
  <string>VIctory Launcher</string>
  <key>CFBundlePackageType</key>
  <string>APPL</string>
  <key>CFBundleShortVersionString</key>
  <string>0.1.0</string>
  <key>CFBundleVersion</key>
  <string>1</string>
  <key>LSMinimumSystemVersion</key>
  <string>15.0</string>
  <key>NSHighResolutionCapable</key>
  <true/>
</dict>
</plist>
PLIST

if command -v codesign >/dev/null 2>&1; then
  codesign --force --deep --sign - "$APP_DIR" >/dev/null 2>&1 || true
fi

echo "==> Built: $APP_DIR"
