#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
MACOS_DIR="$ROOT_DIR"
DIST_DIR="$ROOT_DIR/dist"
BUILD_TMP="/tmp/folio-macos-build"
APP_BUNDLE="$BUILD_TMP/Folio.app"
FINAL_APP_BUNDLE="$DIST_DIR/Folio.app"
WIDGET_BUNDLE="$APP_BUNDLE/Contents/PlugIns/FolioWidget.appex"

mkdir -p "$BUILD_TMP" "$DIST_DIR"

SDK_PATH="$(xcrun --show-sdk-path)"
SDK_VER="$(xcrun --show-sdk-version | cut -d. -f1)"

echo "=== 1. Compiling Folio macOS App (Release) ==="
cd "$MACOS_DIR"
APP_BIN="$BUILD_TMP/Folio"
if xcrun --sdk macosx --show-sdk-platform-path >/dev/null 2>&1; then
    swift build -c release --scratch-path "$BUILD_TMP/spm"
    APP_BIN="$BUILD_TMP/spm/release/Folio"
    if [[ ! -f "$APP_BIN" ]]; then
        APP_BIN="$(find "$BUILD_TMP/spm" -type f -name Folio -perm +111 | head -n 1)"
    fi
else
    swiftc -O -parse-as-library \
        -target arm64-apple-macos13.0 \
        -sdk "$SDK_PATH" \
        -lsqlite3 -framework WidgetKit -framework Network -framework AppKit \
        $(find Sources/FolioApp -name '*.swift') \
        -o "$APP_BIN"
fi
echo "Built binary: $APP_BIN"

echo "=== 2. Compiling FolioWidget.appex (WidgetKit) ==="
mkdir -p "$BUILD_TMP/widget"
if [[ "${SDK_VER:-13}" -ge 14 ]]; then
    swiftc -O -parse-as-library \
        -target arm64-apple-macos14.0 \
        -Xlinker -e -Xlinker _NSExtensionMain \
        -application-extension \
        "$MACOS_DIR/Sources/FolioWidget/FolioWidget.swift" \
        -o "$BUILD_TMP/widget/FolioWidget"
elif [[ -f "$FINAL_APP_BUNDLE/Contents/PlugIns/FolioWidget.appex/Contents/MacOS/FolioWidget" ]]; then
    cp "$FINAL_APP_BUNDLE/Contents/PlugIns/FolioWidget.appex/Contents/MacOS/FolioWidget" "$BUILD_TMP/widget/FolioWidget"
fi

echo "=== 3. Generating Retina AppIcon.icns ==="
cat << 'SWIFT_ICON' > "$BUILD_TMP/gen_icon.swift"
import AppKit
import CoreGraphics

let iconsetPath = CommandLine.arguments[1]
let fm = FileManager.default
try? fm.createDirectory(atPath: iconsetPath, withIntermediateDirectories: true)

func renderIcon(px: Int) -> NSImage {
    let size = NSSize(width: px, height: px)
    let img = NSImage(size: size)
    img.lockFocus()
    let ctx = NSGraphicsContext.current!.cgContext
    let w = CGFloat(px)
    let s = w / 108.0

    let pad = w * 0.08
    let cardRect = CGRect(x: pad, y: pad, width: w - pad * 2, height: w - pad * 2)
    let radius = w * 0.215
    let cardPath = CGPath(roundedRect: cardRect, cornerWidth: radius, cornerHeight: radius, transform: nil)

    ctx.saveGState()
    ctx.addPath(cardPath)
    ctx.clip()

    let bgColors = [
        CGColor(srgbRed: 0.878, green: 0.388, blue: 0.216, alpha: 1.0),
        CGColor(srgbRed: 0.686, green: 0.231, blue: 0.098, alpha: 1.0)
    ] as CFArray
    let bgGrad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: bgColors, locations: [0, 1])!
    ctx.drawLinearGradient(bgGrad, start: CGPoint(x: w * 0.18, y: w), end: CGPoint(x: w * 0.82, y: 0), options: [])

    let glowColors = [
        CGColor(srgbRed: 0.98, green: 0.62, blue: 0.42, alpha: 0.24),
        CGColor(srgbRed: 0.98, green: 0.62, blue: 0.42, alpha: 0.0)
    ] as CFArray
    let glowGrad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: glowColors, locations: [0, 1])!
    ctx.drawRadialGradient(glowGrad, startCenter: CGPoint(x: w * 0.32, y: w * 0.78), startRadius: 0, endCenter: CGPoint(x: w * 0.32, y: w * 0.78), endRadius: w * 0.58, options: [])

    ctx.translateBy(x: 0, y: w)
    ctx.scaleBy(x: s, y: -s)

    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -2.6 * s), blur: 7.0 * s, color: CGColor(srgbRed: 0.20, green: 0.04, blue: 0.01, alpha: 0.34))
    let page = CGMutablePath()
    page.move(to: CGPoint(x: 40.0, y: 30.0))
    page.addLine(to: CGPoint(x: 61.5, y: 30.0))
    page.addLine(to: CGPoint(x: 73.5, y: 42.0))
    page.addLine(to: CGPoint(x: 73.5, y: 72.5))
    page.addQuadCurve(to: CGPoint(x: 68.0, y: 78.0), control: CGPoint(x: 73.5, y: 78.0))
    page.addLine(to: CGPoint(x: 40.0, y: 78.0))
    page.addQuadCurve(to: CGPoint(x: 34.5, y: 72.5), control: CGPoint(x: 34.5, y: 78.0))
    page.addLine(to: CGPoint(x: 34.5, y: 35.5))
    page.addQuadCurve(to: CGPoint(x: 40.0, y: 30.0), control: CGPoint(x: 34.5, y: 30.0))
    page.closeSubpath()
    ctx.addPath(page)
    ctx.clip()
    let paperColors = [
        CGColor(srgbRed: 1.0, green: 0.992, blue: 0.976, alpha: 1.0),
        CGColor(srgbRed: 0.961, green: 0.937, blue: 0.898, alpha: 1.0)
    ] as CFArray
    let paperGrad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: paperColors, locations: [0, 1])!
    ctx.drawLinearGradient(paperGrad, start: CGPoint(x: 34.5, y: 30), end: CGPoint(x: 73.5, y: 78), options: [])
    ctx.restoreGState()

    let foldShadow = CGMutablePath()
    foldShadow.move(to: CGPoint(x: 61.5, y: 30.0))
    foldShadow.addLine(to: CGPoint(x: 73.5, y: 42.0))
    foldShadow.addLine(to: CGPoint(x: 63.0, y: 44.8))
    foldShadow.closeSubpath()
    ctx.setFillColor(CGColor(srgbRed: 0.45, green: 0.35, blue: 0.28, alpha: 0.12))
    ctx.addPath(foldShadow)
    ctx.fillPath()

    let foldFlap = CGMutablePath()
    foldFlap.move(to: CGPoint(x: 61.5, y: 30.0))
    foldFlap.addLine(to: CGPoint(x: 61.5, y: 39.0))
    foldFlap.addQuadCurve(to: CGPoint(x: 64.5, y: 42.0), control: CGPoint(x: 61.5, y: 42.0))
    foldFlap.addLine(to: CGPoint(x: 73.5, y: 42.0))
    foldFlap.closeSubpath()
    ctx.setFillColor(CGColor(srgbRed: 0.918, green: 0.875, blue: 0.808, alpha: 1.0))
    ctx.addPath(foldFlap)
    ctx.fillPath()

    ctx.setLineCap(.round)
    ctx.setStrokeColor(CGColor(srgbRed: 0.145, green: 0.125, blue: 0.114, alpha: 0.90))
    ctx.setLineWidth(3.0)
    ctx.move(to: CGPoint(x: 42.5, y: 39.5))
    ctx.addLine(to: CGPoint(x: 56.0, y: 39.5))
    ctx.strokePath()

    ctx.setStrokeColor(CGColor(srgbRed: 0.50, green: 0.46, blue: 0.42, alpha: 0.62))
    ctx.setLineWidth(2.6)
    ctx.move(to: CGPoint(x: 42.5, y: 45.5))
    ctx.addLine(to: CGPoint(x: 52.0, y: 45.5))
    ctx.strokePath()

    let rssColor = CGColor(srgbRed: 0.776, green: 0.271, blue: 0.122, alpha: 1.0)
    ctx.setFillColor(rssColor)
    ctx.fillEllipse(in: CGRect(x: 40.9, y: 64.9, width: 5.4, height: 5.4))
    ctx.setStrokeColor(rssColor)
    ctx.setLineWidth(3.1)
    let arc1 = CGMutablePath()
    arc1.addArc(center: CGPoint(x: 43.6, y: 67.6), radius: 9.6, startAngle: -.pi * 0.5, endAngle: 0, clockwise: false)
    ctx.addPath(arc1)
    ctx.strokePath()
    ctx.setStrokeColor(CGColor(srgbRed: 0.776, green: 0.271, blue: 0.122, alpha: 0.92))
    let arc2 = CGMutablePath()
    arc2.addArc(center: CGPoint(x: 43.6, y: 67.6), radius: 16.0, startAngle: -.pi * 0.5, endAngle: 0, clockwise: false)
    ctx.addPath(arc2)
    ctx.strokePath()

    ctx.restoreGState()

    ctx.setStrokeColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.18))
    ctx.setLineWidth(max(1.0, w * 0.007))
    ctx.addPath(cardPath)
    ctx.strokePath()

    img.unlockFocus()
    return img
}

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
    ("icon_512x512@2x.png", 1024)
]

for (name, px) in sizes {
    let img = renderIcon(px: px)
    if let tiff = img.tiffRepresentation,
       let rep = NSBitmapImageRep(data: tiff),
       let png = rep.representation(using: .png, properties: [:]) {
        try png.write(to: URL(fileURLWithPath: "\(iconsetPath)/\(name)"))
    }
}
SWIFT_ICON

swift "$BUILD_TMP/gen_icon.swift" "$BUILD_TMP/AppIcon.iconset"
iconutil -c icns "$BUILD_TMP/AppIcon.iconset" -o "$BUILD_TMP/AppIcon.icns"

echo "=== 4. Assembling dist/Folio.app Bundle ==="
rm -rf "$APP_BUNDLE"
mkdir -p "$APP_BUNDLE/Contents/MacOS"
mkdir -p "$APP_BUNDLE/Contents/Resources"
mkdir -p "$WIDGET_BUNDLE/Contents/MacOS"

cp "$APP_BIN" "$APP_BUNDLE/Contents/MacOS/Folio"
cp "$BUILD_TMP/AppIcon.icns" "$APP_BUNDLE/Contents/Resources/AppIcon.icns"
cp "$BUILD_TMP/widget/FolioWidget" "$WIDGET_BUNDLE/Contents/MacOS/FolioWidget"

cat << 'PLIST_APP' > "$APP_BUNDLE/Contents/Info.plist"
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>zh_CN</string>
    <key>CFBundleDisplayName</key>
    <string>Folio 阅笺</string>
    <key>CFBundleExecutable</key>
    <string>Folio</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundleIdentifier</key>
    <string>com.folio.reader</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>Folio</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>1.2.0</string>
    <key>CFBundleVersion</key>
    <string>3</string>
    <key>LSMinimumSystemVersion</key>
    <string>13.0</string>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>CFBundleURLTypes</key>
    <array>
        <dict>
            <key>CFBundleURLName</key>
            <string>com.folio.reader.url</string>
            <key>CFBundleURLSchemes</key>
            <array>
                <string>folio</string>
            </array>
        </dict>
    </array>
</dict>
</plist>
PLIST_APP

cat << 'PLIST_WIDGET' > "$WIDGET_BUNDLE/Contents/Info.plist"
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>zh_CN</string>
    <key>CFBundleDisplayName</key>
    <string>Folio 阅笺小组件</string>
    <key>CFBundleExecutable</key>
    <string>FolioWidget</string>
    <key>CFBundleIdentifier</key>
    <string>com.folio.reader.widget</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>FolioWidget</string>
    <key>CFBundlePackageType</key>
    <string>XPC!</string>
    <key>CFBundleShortVersionString</key>
    <string>1.2.0</string>
    <key>CFBundleVersion</key>
    <string>3</string>
    <key>LSMinimumSystemVersion</key>
    <string>13.0</string>
    <key>NSExtension</key>
    <dict>
        <key>NSExtensionPointIdentifier</key>
        <string>com.apple.widgetkit-extension</string>
    </dict>
</dict>
</plist>
PLIST_WIDGET

echo "=== 5. Signing App & Widget Extension ==="
xattr -cr "$APP_BUNDLE"
SIGN_ID="${FOLIO_SIGN_IDENTITY:--}"
if [[ "$SIGN_ID" != "-" ]] && ! security find-identity -v -p codesigning | grep -q "$SIGN_ID"; then
    SIGN_ID="-"
fi
echo "Using signing identity: $SIGN_ID"
codesign --force --sign "$SIGN_ID" --timestamp=none "$WIDGET_BUNDLE"
codesign --force --sign "$SIGN_ID" --timestamp=none "$APP_BUNDLE"
codesign --verify --deep --strict "$APP_BUNDLE"

echo "=== 6. Copying Signed Bundle to dist/Folio.app ==="
rm -rf "$FINAL_APP_BUNDLE"
ditto "$APP_BUNDLE" "$FINAL_APP_BUNDLE"

echo "=== Done! Built: $FINAL_APP_BUNDLE ==="
ls -lh "$FINAL_APP_BUNDLE/Contents/MacOS/Folio" "$FINAL_APP_BUNDLE/Contents/PlugIns/FolioWidget.appex/Contents/MacOS/FolioWidget"
