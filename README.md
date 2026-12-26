# Mesa-Build

repo สำหรับ build AMD-only Mesa 26.3.2 + libdrm 2.4.134 + wayland-protocols 1.49 สำหรับ TMOS/TM-Forge บน GitHub Actions เท่านั้น

## asset ของ release

- `mesa-linux-x64-mesa-26.3.2.tar.gz`
- `mesa-linux-x64-mesa-26.3.2.tar.gz.sha256`

ภายในมี `usr/` (Mesa stage), `configuration.txt` และ `libdrm/lib64/` สำหรับให้แอปที่ต้องใช้ เช่น TMB-Linux และ TMS-Linux ดึงไปประกอบ runtime

`usr/lib64/` มี runtime libraries ที่ Mesa ต้องใช้ฝังมาให้ครบตาม build environment เช่น `libLLVM.so.*` (build ด้วย LLVM 22.1.x ซึ่งเป็นเวอร์ชันล่าสุดที่ Mesa 26.3.2 รองรับ), `libdisplay-info.so.*`, `libedit.so.*`, `libbsd.so.*` และ `libz3.so.*` โดยเก็บเป็นไฟล์จริงตาม SONAME (ไม่เป็น symlink ที่ชี้ไปไฟล์นอก archive) เพื่อให้ bundle ทำงานได้เองบนเครื่องที่ไม่มี compatibility package เวอร์ชันเก่า

## การตั้งค่าเวอร์ชัน

แก้ `mesa-build.conf` เพื่อเปลี่ยนเวอร์ชันที่ build:

- `FEDORA_RELEASE` — Fedora container ที่ใช้ build และดึง runtime libs
- `LLVM_VERSION` — เวอร์ชัน `llvm-devel`/`llvm-libs` ของ Fedora (ปัจจุบัน 22.1.8)
- `LIBDISPLAY_INFO_VERSION` — เวอร์ชัน `libdisplay-info` (ปัจจุบัน 0.3.0)
- `LIBEDIT_VERSION` — เวอร์ชัน `libedit` (ปัจจุบัน 3.1)
- `MESA_TAG`, `MESA_COMMIT`, `LIBDRM_VERSION`, `WAYLAND_PROTOCOLS_VERSION`

## การ build

ใช้ workflow `.github/workflows/build-release.yml` ผ่าน `workflow_dispatch` โดย build Mesa ใน Fedora container (`fedora:${FEDORA_RELEASE}`) บน GitHub-hosted runner

## สัญญาอนุญาต

GPL-3.0-or-later ดูรายละเอียดได้ที่ [LICENSE](LICENSE)
