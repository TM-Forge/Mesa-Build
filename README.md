# Mesa-Build

repo สำหรับ build AMD-only Mesa 26.3.2 + libdrm 2.4.134 + wayland-protocols 1.49 สำหรับ TMOS/TM-Forge บน GitHub Actions เท่านั้น

## asset ของ release

- `mesa-linux-x64-mesa-26.3.2.tar.gz`
- `mesa-linux-x64-mesa-26.3.2.tar.gz.sha256`

ภายในมี `usr/` (Mesa stage), `configuration.txt` และ `libdrm/lib64/` สำหรับให้แอปที่ต้องใช้ เช่น TMB-Linux และ TMS-Linux ดึงไปประกอบ runtime

`usr/lib64/` มี runtime libraries ที่ Mesa ต้องใช้ฝังมาให้ครบตาม build environment ของ Fedora (เช่น `libLLVM.so.23.1` จาก Fedora 45 LLVM 23.1.2, `libdisplay-info.so.3` 0.3.0, `libedit.so.0` 3.1) โดยเก็บเป็นไฟล์จริงตาม SONAME (ไม่เป็น symlink ที่ชี้ไปไฟล์นอก archive) เพื่อให้ bundle ทำงานได้เองบนเครื่องที่ไม่มี compatibility package เวอร์ชันเก่า

## การตั้งค่าเวอร์ชัน

แก้ `mesa-build.conf` เพื่อเปลี่ยนเวอร์ชันที่ build:

- `FEDORA_RELEASE` — Fedora container ที่ใช้ build และดึง runtime libs (ปัจจุบัน 45) ส่วนเวอร์ชัน `llvm-devel`/`libdisplay-info`/`libedit` สคริปต์ตรวจจากแพ็กเกจที่ติดตั้งใน Fedora release นี้เองตอน build (ไม่ต้องระบุใน `mesa-build.conf`) และบันทึกผลไว้ใน `configuration.txt`
- `MESA_TAG` — tag ของ Mesa source ที่ใช้ build และเป็นชื่อ release asset
- `MESA_COMMIT` — full commit SHA ของ `MESA_TAG` ใช้ตรวจว่า tag ที่ checkout ตรงกับ commit ที่ล็อกไว้ก่อน build (ถ้าไม่ตรงจะหยุดด้วย error) และเขียนลง `configuration.txt` คู่กับ tag
- `LIBDRM_VERSION` — เวอร์ชัน libdrm ที่ build
- `WAYLAND_PROTOCOLS_VERSION` — เวอร์ชัน wayland-protocols ที่ใช้ build

## การ build

ใช้ workflow `.github/workflows/build-release.yml` ผ่าน `workflow_dispatch` โดย build Mesa ใน Fedora container (`fedora:${FEDORA_RELEASE}`) บน GitHub-hosted runner

## สัญญาอนุญาต

GPL-3.0-or-later ดูรายละเอียดได้ที่ [LICENSE](LICENSE)
