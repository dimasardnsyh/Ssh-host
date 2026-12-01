# Djie Shell untuk iOS (awal)

SwiftUI di atas core Rust yang sama dengan macOS & Windows. Terminal memakai `SshShell` dari core (russh, PTY) dan SwiftTerm, karena iOS tidak punya `ssh` sistem.

**Sudah ada:** vault terenkripsi (master password + Face ID), Hosts (grup, cari, edit, duplikat), terminal SSH (password / key, perintah saat login, tombol Esc/Ctrl/Tab/panah, sambung ulang otomatis saat app kembali dari latar belakang), Keychain (buat Ed25519, impor OpenSSH), Snippets (kirim ke terminal aktif), impor host dari file PuTTY/WinSCP/MobaXterm/ssh config/CSV.

**Menyusul:** sync Google Drive & Tim, SFTP, jump host & port forwarding, Dashboard / Kelola Server, Docker, Database.

**Tidak bisa di iOS:** Server Lokal dan terminal lokal (iOS melarang app menjalankan program lain), pemantauan di latar belakang.

## Build & pasang ke iPhone

```bash
./scripts/build-core-ios.sh          # core Rust → apps/ios/Frameworks + binding Swift
cd apps/ios && xcodegen generate
open DjieShell.xcodeproj             # pilih iPhone → Run
```

Atau tanpa Xcode GUI:

```bash
xcodebuild -project DjieShell.xcodeproj -scheme DjieShell -destination "id=<UDID iPhone>" \
  -allowProvisioningUpdates -allowProvisioningDeviceRegistration -derivedDataPath build build
xcrun devicectl device install app --device <ID devicectl> "build/Build/Products/Debug-iphoneos/Djie Shell.app"
```

Tim pengembang diatur di `project.yml` (`DEVELOPMENT_TEAM`). Pertama kali dipasang, percayai sertifikatnya di iPhone: Settings → General → VPN & Device Management.

SwiftTerm dikunci ke 1.11.2 di iOS: 1.11.0 gagal dikompilasi untuk iOS, versi ≥ 1.12 butuh Metal Toolchain.
