# Vista Image

คำสั่ง build และ push image ของ `vista-app` กำหนดไว้ใน `vista.package.json` โดยใช้ค่า `version` เป็น tag ของ image บน GitHub Container Registry (GHCR)

## เปลี่ยนเวอร์ชัน

แก้ค่า `version` ใน `vista.package.json` เป็นเวอร์ชันใหม่ก่อน build หรือ push เช่น:

```json
{
  "version": "1.0.2"
}
```

เลือก tag ใหม่ทุกครั้งที่ต้องการปล่อย image เวอร์ชันใหม่ เพื่อไม่ให้ image เก่าถูกเขียนทับ

ทุกครั้งที่ออกเวอร์ชันใหม่ ให้แก้ให้ตรงกันใน:

- `vista.package.json` → `version`
- `vista.app.yml` และ `vista.yml` → `image: ghcr.io/techflowasia/vista-app:<version>`
- [CHANGELOG-VISTA.md](CHANGELOG-VISTA.md) → เพิ่มหัวข้อเวอร์ชันใหม่พร้อมการเปลี่ยนแปลงและ deploy notes

## Build image

สั่ง build image สำหรับ architecture ปัจจุบัน:

```bash
node run.mjs vista:build
```

script `vista:*` อยู่ใน `vista.package.json` จึงต้องสั่งผ่าน `node run.mjs` (`pnpm run vista:build` จะขึ้น `Missing script`)

คำสั่งจะ tag image เป็น `ghcr.io/techflowasia/vista-app:<version>` ตาม `version` ใน `vista.package.json` และโหลดเข้า local Docker image store

## Push multi-platform image

ต้องติดตั้งและเปิดใช้ Docker Buildx พร้อม builder ที่รองรับ multi-platform build และ login เข้า GHCR ก่อน:

```bash
echo "$GHCR_TOKEN" | docker login ghcr.io -u <github-username> --password-stdin
```

ใช้ GitHub token ที่มีสิทธิ์เขียน package (`write:packages`) แล้ว push สำหรับ `linux/amd64` และ `linux/arm64`:

```bash
node run.mjs vista:push
```

`docker login` ผ่านได้แม้ token ไม่มี `write:packages` แต่ push จะล้มด้วย `permission_denied: The token provided does not match expected scopes` ถ้าใช้ token ของ `gh` ให้เพิ่ม scope ก่อนด้วย `gh auth refresh -h github.com -s write:packages` แล้วตรวจด้วย `gh auth status`

Image จะถูก push เป็น `ghcr.io/techflowasia/vista-app:<version>` โดย `<version>` มาจาก `vista.package.json` เช่น `1.0.2`

`vista:push` build ทีละ platform เพื่อให้พอกับ memory ของ Docker Desktop VM 8 GiB: build และ push `linux/arm64` เป็น tag `<version>-arm64` ก่อน ตามด้วย `linux/amd64` เป็น `<version>-amd64` แล้วรวมเป็น `<version>` ด้วย `docker buildx imagetools create` ถ้า build ทั้งสอง platform พร้อมกัน (`--platform linux/arm64,linux/amd64`) `pnpm build` จะถูก kill ด้วย `cannot allocate memory` Tag `-arm64` และ `-amd64` ชี้ไปที่ image เดียวกับ `<version>` ลบทิ้งในหน้า package บน GitHub ได้หลัง push เสร็จ

Image ไม่รัน type check ของ `next build` (Dockerfile ตั้ง `NEXT_SKIP_TYPECHECK=1`) เพราะใช้ memory มากเกินไปใน VM นี้ ให้ปล่อย image จาก commit ที่ผ่าน CI (`tsc --noEmit`) แล้วเท่านั้น

## Model configuration

Provider, model และ slot default อยู่ใน [`vista.openmaic.yml`](vista.openmaic.yml) ส่วน key และ endpoint อยู่ใน `.env.local` (อ้างเป็น `${VAR}`) `vista.yml` และ `vista.app.yml` mount ไฟล์นี้และตั้ง `OPENMAIC_CONFIG` ให้แล้ว สำหรับ `pnpm dev` ให้เพิ่ม `OPENMAIC_CONFIG=./vista.openmaic.yml` ใน `.env.local` รายละเอียดอยู่ใน [vista.env.flow.md](vista.env.flow.md)

ก่อน deploy เวอร์ชันที่มีไฟล์นี้ ให้ตรวจว่า `.env.local` บน server มีทุกตัวแปรที่ไฟล์อ้างถึงและไม่ว่าง ไม่เช่นนั้น app จะหยุดตอน start

## ตรวจคอมมิตใหม่จาก upstream (`main` → `develop`)

แต่ละรอบให้ merge `origin/main` ตามปกติผ่าน PR เข้า `develop` ตรวจทั้ง conflict และไฟล์ที่ Git รวมให้อัตโนมัติ แล้วเลือก **Create a merge commit** เพื่อเก็บประวัติทั้งสองฝั่ง ใช้ cherry-pick เฉพาะ hotfix ด่วน และตรวจ patch ก่อน sync ด้วย:

```bash
scripts/check-upstream-sync.sh --fetch     # fetch origin แล้วตรวจ
scripts/check-upstream-sync.sh --verbose   # แสดงรายละเอียดของ PORTED และ SAME
```

สคริปต์จัดกลุ่มทุกคอมมิตของ `origin/main` (ไม่รวม merge commit) ที่ไม่อยู่ใน `origin/develop`:

| สถานะ | ความหมาย | ต้องทำอะไร |
|---|---|---|
| `SAME` | `develop` มีคอมมิตที่ patch เหมือนกัน (เทียบด้วย `git patch-id`) | ไม่ต้องทำ |
| `PORTED` | patch ไม่ตรง แต่ `develop` มีเลข PR `(#1234)` หรือ subject เดียวกัน **และเทียบเนื้อหาแล้วเหมือนกันทุกบรรทัด** (ignoring whitespace) มักเป็น cherry-pick ที่แก้ conflict | ไม่ต้องทำ |
| `DRIFT` | พบบน `develop` แล้ว แต่เวอร์ชันของ `develop` แก้เพิ่มมากกว่าที่ upstream ทำ (มีบรรทัดที่ upstream เพิ่มครบ) | ไม่ต้องทำ ดู `--verbose` ได้ |
| `GAP` | พบบน `develop` แล้ว แต่เวอร์ชันของ `develop` **ตกบรรทัดที่ upstream เพิ่มไว้** | ต้องตัดสินใจว่าจะ port ส่วนที่ตกหรือไม่ |
| `MISSING` | `develop` ไม่มีเนื้อหาเทียบเท่าเลย | ตัดสินใจว่าจะ cherry-pick เข้ามาหรือไม่ |

การยืนยัน `PORTED` ไม่ได้ดูแค่เลข PR หรือ subject: สคริปต์เทียบบรรทัดที่แต่ละ patch เพิ่ม/ลบ (`git show` แล้วตัดเฉพาะบรรทัด `+`/`-` และ normalize whitespace) ถ้าเหมือนกันทุกบรรทัดจึงนับเป็น `PORTED` ถ้า `develop` มีครบแต่เพิ่มกว่า → `DRIFT` ถ้า `develop` ตกไป → `GAP`

Exit code: `0` ไม่มี `MISSING` และไม่มี `GAP`, `1` มี `MISSING` หรือ `GAP` อย่างน้อยหนึ่งรายการ, `2` ใช้ผิดหรือ ref/fetch ผิดพลาด จึงนำไปใช้ใน CI หรือ cron ได้ เปลี่ยน branch ที่เทียบด้วย `--upstream <ref>` และ `--target <ref>` (ค่าเริ่มต้น `origin/main` และ `origin/develop`)

หลัง [PR #24](https://github.com/techflowasia/vista/pull/24) ที่ `develop` `eabf36f0` มี `main` `09ea0282` เป็น ancestor แล้ว ผลตรวจเป็น 0 ทุกหมวด (exit 0) เพราะไม่มีคอมมิตค้างในประวัติ ความต่างที่ตั้งใจไว้ทั้งสองรายการยังอยู่:

- `773a2fd7` (#2182): `develop` ไม่ bump version ของ `packages/@openmaic/generation/package.json` เพราะ release ต่อจากนั้น (#2209, #2210) bump ไปที่ 0.3.31 แล้ว
- `2a5147cf` (#2151): `develop` ใช้ hook `afterFirstScene ?? beforeSecondScene` ซึ่งครอบคลุมกว่าของ `main` ที่ใช้ `afterFirstScene` อย่างเดียว และใช้ `ubuntu-latest` ตาม #2171 ที่ถอด pin `ubuntu-24.04` ออกแล้ว

ข้อจำกัด: การจับคู่ candidate ยังใช้เลข PR หรือ subject เท่านั้น ถ้า upstream เปลี่ยน subject และไม่มีเลข PR จะถูกนับเป็น `MISSING` (false positive ที่ปลอดภัยกว่าการพลาด)

ดู [เหตุผลและนโยบาย sync](vista.upstream-merge.spec.md) โดย `-s ours` ใช้บันทึกประวัติเฉพาะรอบ #24 เท่านั้น

## AWS
```bash
docker compose --env-file .env.local -f vista.db.yml up -d
```

```bash
docker compose --env-file .env.local -f vista.app.yml up -d
or
docker compose --env-file .env.local -f vista.app.yml up -d --build
```

```bash
docker compose -f vista.app.yml logs -f vista
```

```bash
docker compose -f vista.app.yml ps
docker compose -f vista.app.yml down
```
