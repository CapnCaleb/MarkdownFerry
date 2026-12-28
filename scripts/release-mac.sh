#!/bin/bash
# Archive MarkdownFerryServer with Developer ID signing, notarize it, staple the ticket, and zip the app.
#
# Required environment:
#   MARKDOWNFERRY_TEAM_ID          Apple Developer Team ID for the release. Overrides the project's team.
#   MARKDOWNFERRY_NOTARY_PROFILE   Keychain profile name for notarytool. Not a password.
#
# Create the profile once, on this Mac:
#   xcrun notarytool store-credentials PROFILE --apple-id YOUR_APPLE_ID --team-id YOUR_TEAM_ID
# The Apple ID and app-specific password stay in the keychain. This script never reads them.

set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"

if [[ -z "${MARKDOWNFERRY_TEAM_ID:-}" ]]; then
  echo "error: MARKDOWNFERRY_TEAM_ID is not set." >&2
  echo "Set it to your Apple Developer Team ID. It overrides the development team in the project." >&2
  exit 1
fi

if [[ ! "${MARKDOWNFERRY_TEAM_ID}" =~ ^[A-Za-z0-9]+$ ]]; then
  echo "error: MARKDOWNFERRY_TEAM_ID must contain only letters and digits." >&2
  exit 1
fi

if [[ -z "${MARKDOWNFERRY_NOTARY_PROFILE:-}" ]]; then
  echo "error: MARKDOWNFERRY_NOTARY_PROFILE is not set." >&2
  echo "Set it to the keychain profile name created with:" >&2
  echo "  xcrun notarytool store-credentials PROFILE --apple-id YOUR_APPLE_ID --team-id YOUR_TEAM_ID" >&2
  echo "This script passes that name to notarytool. It does not read the Apple ID or the password." >&2
  exit 1
fi

if [[ "${MARKDOWNFERRY_NOTARY_PROFILE}" == *$'\n'* ]]; then
  echo "error: MARKDOWNFERRY_NOTARY_PROFILE must be a single line." >&2
  exit 1
fi

out="${root}/build/release"
rm -rf "${out}"
mkdir -p "${out}"

archive="${out}/MarkdownFerryServer.xcarchive"
export_dir="${out}/export"
plist="${out}/ExportOptions.plist"

cat > "${plist}" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>method</key>
	<string>developer-id</string>
	<key>teamID</key>
	<string>${MARKDOWNFERRY_TEAM_ID}</string>
	<key>signingStyle</key>
	<string>automatic</string>
	<key>signingCertificate</key>
	<string>Developer ID Application</string>
</dict>
</plist>
EOF

xcodebuild \
  -project "${root}/MarkdownFerry.xcodeproj" \
  -scheme MarkdownFerryServer \
  -configuration Release \
  -destination "generic/platform=macOS" \
  -archivePath "${archive}" \
  archive \
  DEVELOPMENT_TEAM="${MARKDOWNFERRY_TEAM_ID}" \
  CODE_SIGN_STYLE=Automatic

xcodebuild \
  -exportArchive \
  -archivePath "${archive}" \
  -exportPath "${export_dir}" \
  -exportOptionsPlist "${plist}"

app="${export_dir}/MarkdownFerryServer.app"
if [[ ! -d "${app}" ]]; then
  echo "error: The export did not produce MarkdownFerryServer.app." >&2
  exit 1
fi

upload_zip="${out}/MarkdownFerryServer-upload.zip"
ditto -c -k --keepParent "${app}" "${upload_zip}"

xcrun notarytool submit "${upload_zip}" \
  --keychain-profile "${MARKDOWNFERRY_NOTARY_PROFILE}" \
  --wait

xcrun stapler staple "${app}"

release_zip="${out}/MarkdownFerryServer.zip"
ditto -c -k --keepParent "${app}" "${release_zip}"
rm -f "${upload_zip}"

echo "Notarized app: ${release_zip}"
