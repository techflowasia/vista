# Vista Changelog

บันทึกการเปลี่ยนแปลงของ image `ghcr.io/techflowasia/vista-app` แต่ละเวอร์ชัน (เลขเวอร์ชันมาจาก `vista.package.json`) การเปลี่ยนแปลงจาก OpenMAIC upstream ดูรายละเอียดใน [CHANGELOG.md](CHANGELOG.md)

## [1.0.5] - 2026-12-18

Build จาก `develop` ที่ `a1abe716` (บวก commit release นี้ที่แก้แค่เลขเวอร์ชันและ changelog) บน OpenMAIC upstream **v1.6.1** — รวม [1.4.2](CHANGELOG.md#142---2026-11-09), [1.5.0](CHANGELOG.md#150---2026-11-24) (รวม rc.1–rc.3), [1.6.0](CHANGELOG.md#160---2026-12-02) และ [1.6.1](CHANGELOG.md#161---2026-12-04) พร้อม sync เข้า develop ครบทุก phase (PR #20–#32)

### Upstream

- **Home ใหม่ (workbench)**: หน้าแรกคือ workspace — บทสนทนากับตัวอย่างคอร์สด้านข้าง, rail ไม่มี top bar, My courses (โฟลเดอร์ pin thumbnails), knowledge base และสถานะบทสนทนาแบบเห็นทันที เปิดด้วย `NEXT_PUBLIC_WORKBENCH_ENABLED` (ปิดอยู่เป็นค่าเริ่มต้น) (#2094)
- **Undo ระดับคอร์ส**: undo/redo หนึ่งเส้นต่อคอร์ส ครอบคลุมการแก้ไข manual, เพิ่ม/ลบ/สลับหน้า, narration, ชื่อเรื่อง และ agent run พร้อมปุ่มใน header และ Cmd/Ctrl+Z (#2159)
- **Agent runtime**: compaction บทสนทนายาวเป็นค่าเริ่มต้นเมื่อใกล้ถึง context window, shutdown แบบ graceful ให้ session ทำงานปัจจุบันจบก่อน handoff (`OPENMAIC_AGENT_RUNTIME_STOP_TIMEOUT_MS`), และ `fetch_url` tool สำหรับอ่านเว็บ (#2324, #2332, #2340)
- **PBL v3**: tutor companion พร้อม explanation boards, Java application preview, และ fix หลายรายการ (#2382, #2188)
- **Video export**: export queue ใน PostgreSQL ผ่าน `RENDER_DURABLE_QUEUE` (ปิดอยู่) และ export dialog แสดงลำดับคิว (#2410, #2381)
- **Provider configuration ใหม่ (breaking)**: env variables แบบเก่า (`DEFAULT_MODEL`, `<PREFIX>_API_KEY/_BASE_URL/_MODELS`, `server-providers.yml`) ถูกยกเลิกแล้ว — Vista ย้ายไปใช้ `vista.openmaic.yml` (#2423, PR #25)
- **Slides**: in-app canvas เก่าถูกเอาออกแล้ว การ playback และ editor ใช้ `@openmaic/renderer` และ `@openmaic/editor` เสมอ (#2442)
- **โมเดล**: ตัด image/video models ที่ปิดบริการออกจาก built-in catalog; Seedance และ Kling ตรวจ options รายโมเดลก่อนเรียก (#2461, #2459, #2480)
- **Workbench**: file attachments พร้อม thumbnail, paste/drag-and-drop, และ recovery เมื่อชน context limit (#2454, #2363)
- **Classroom**: layout มือถือทั้ง portrait และ landscape, closing card แทน completion page, interactive pages ย่อพอดี pane (#2313, #2094)
- **เอกสาร**: MinerU chunked parsing สำหรับ PDF ยาว, chapter tree, DeepSeek TTS/ASR/OCR และ MiniCPM-OCR (#2269, #2259, #2236)

### Changed

- **Vista ย้าย model config ไป `vista.openmaic.yml`**: compose files mount ไฟล์และตั้ง `OPENMAIC_CONFIG=/app/vista.openmaic.yml` secrets ยังอยู่ใน `.env.local` ผ่าน `${VAR}` — ทุกตัวแปรที่ไฟล์อ้างถึงต้อง set ไม่งั้น server จะ fail ตอน startup (PR #29)
- เพิ่ม `scripts/vista-check-model-env.mjs` ตรวจ env ของ server เทียบกับ `vista.openmaic.yml` (read-only) (PR #26)
- Merge conflict กับโค้ด Vista แก้โดยเก็บทั้งสองฝั่ง: provider registry ของ Vista, generation observability (`attempts`) ใน `lib/ai/llm.ts`, การขอ access code ใน `use-generation-run.ts`, และ `syncSessions` ใน `lib/utils/chat-storage.ts` (PR #20–#32)
- เพิ่ม sync tooling: `scripts/check-upstream-sync.sh` และนโยบาย sync ใน `vista.upstream-merge.spec.md` (PR #20, #23, #25)

### Deploy notes

- **`vista.openmaic.yml` จำเป็นต้อง mount และ env ครบ 12 ตัวแปร** (`OPENAI_API_KEY/BASE_URL`, `OPENROUTER_API_KEY/BASE_URL`, `TTS_OPENROUTER_API_KEY/BASE_URL`, `IMAGE_OPENROUTER_API_KEY/BASE_URL`, `VIDEO_OPENROUTER_API_KEY/BASE_URL`, `WEB_SEARCH_CLAUDE_API_KEY/BASE_URL`) ไม่งั้น server จะ fail ตอน startup — compose files ของ Vista mount ให้อยู่แล้ว ตรวจด้วย `scripts/vista-check-model-env.mjs` บน server ก่อน deploy (บรรทัดสุดท้ายควรเป็น `RESULT: matches vista.openmaic.yml`)
- **Asset migration v5 (`prefixed_bytes`)**: สร้างตารางใหม่ `asset_prefixed_bytes` (additive, `CREATE TABLE IF NOT EXISTS`) รันเองทุกครั้งที่ persistence เปิดใช้ — ไม่มีผลกับข้อมูลเดิม
- **Agent-session migration v4 (`open_question_seq`)**: เพิ่ม nullable column `open_question_seq` บน `agent_sessions` — รันเฉพาะเมื่อเปิด agent runtime (`OPENMAIC_AGENT_RUNTIME_ENABLED=true` + `DATABASE_URL`) ซึ่ง Vista ไม่ได้ตั้งไว้ ค่าเริ่มต้นจึงไม่รัน migration นี้
- **Migration ทั้งสองเป็น one-way**: หลังรันแล้ว 1.0.4 จะไม่ยอม start กับฐานข้อมูลนี้ (`SchemaVersionAheadError`) ถ้าต้อง rollback ให้ restore ฐานข้อมูล ไม่ใช่แค่สลับ image กลับ
- **Stop every 1.0.4 instance ก่อน start 1.0.5** อย่ารันสองเวอร์ชันพร้อมกัน
- Workbench ปิดอยู่เป็นค่าเริ่มต้น (`NEXT_PUBLIC_WORKBENCH_ENABLED` ไม่ถูก set ใน build args) ถ้าจะเปิดต้อง rebuild image
- `RENDER_DURABLE_QUEUE` ปิดอยู่ ค่าเดิมยังใช้ได้

## [1.0.4] - 2026-11-09

Build จาก `develop` ที่ `e1e1c641` (บวก commit release นี้ที่แก้แค่เลขเวอร์ชันและ changelog) บน OpenMAIC upstream **v1.4.1** พร้อม fix หลัง 1.4.1 จนถึง #2213

### Upstream

- Widget outline ส่งถึงตัวเขียนหน้าแบบครบ: ตัวแปรที่เป็น object แสดงเป็นข้อความที่อ่านได้ ส่ง design idea ต่อไปด้วย และ field ที่ไม่มีช่องใน prompt ไปอยู่ในหัวข้อ Additional Design Requirements (#2209)
- Library ของ interactive ที่อยู่ใน allowlist แต่ model พิมพ์เลขเวอร์ชันผิด จะ map ไปยัง build ที่ host ไว้แทนที่จะได้ 404 ทั้งตอน render และ export (#2209)
- Range ของ widget แบบ `{ min, max, step }` ส่ง `step` และ constraint อื่นถึงตัวเขียนหน้าแล้ว ก่อนหน้านี้เหลือแค่ min–max (#2210)
- Laser pointer ตอน playback อยู่ตำแหน่งเดียวกับที่เห็นใน editor (#2213)

### Deploy notes

- ไม่มี migration ของฐานข้อมูลและไม่มีค่า env ใหม่ อัปเกรดจาก 1.0.3 ได้ด้วยการเปลี่ยน image อย่างเดียว และสลับกลับไป 1.0.3 ได้

## [1.0.3] - 2026-11-08

Build จาก `develop` ที่ `a0c6a94e` บน OpenMAIC upstream **v1.4.1** (1.0.2 อยู่บน upstream 1.3.1)

### Upstream

- รวม OpenMAIC [1.4.0](CHANGELOG.md#140---2026-11-04) และ [1.4.1](CHANGELOG.md#141---2026-11-05) รวมถึง fix และ feature หลัง 1.4.1 จนถึง #2159 (PR #13)
- **PBL v3** และ **shared sandbox** (experimental): โปรเจกต์เขียนโปรแกรมที่รันได้จริงใน classroom พร้อม IDE, terminal และ AI tutor ปิดอยู่จนกว่าจะตั้ง sandbox provider (`/pbl-v3` ตอบ 404)
- Course-level undo timeline สำหรับการแก้ไขทั้งจากผู้ใช้และ agent (#2159)
- Provider เสียง Xiaomi MiMo TTS และ ASR (`TTS_XIAOMI_*`, `ASR_XIAOMI_*`) (#1976)
- เปลี่ยน Qwen voice cloning ไปใช้ CosyVoice (`cosyvoice-v3.5-plus`) (#1949)
- แก้ปัญหา background sync ทับการแก้ไขที่ยังไม่บันทึกและทำ progress ของ PBL หาย (#2168, #2184) และคอร์สเปิดช้ามากบนเน็ตช้า (#2185)

### Changed

- Merge conflict กับโค้ดของ Vista แก้โดยเก็บทั้งสองฝั่ง: provider registry ของ Vista, generation observability (`attempts`) ใน `lib/ai/llm.ts` และการขอ access code ใน `use-generation-run.ts`
- เพิ่ม Xiaomi TTS/ASR ใน test matrix ของ media provider ของ Vista
- Dockerfile ตั้ง `NODE_OPTIONS=--max-old-space-size=4096` ให้ `pnpm build` เพราะ type check ของ Next.js ใช้ heap เกิน ~2 GiB ที่ V8 ตั้งให้ใน Docker Desktop VM 8 GiB (PR #15, #16)

### Deploy notes

- **อัปเกรดแล้วย้อนกลับไม่ได้**: `@openmaic/storage` 0.39.2 เพิ่ม asset migration v4 ที่รันเองตอนเริ่ม persistence หลังจากนั้น 1.0.2 จะไม่ยอม start กับฐานข้อมูลนี้ (`SchemaVersionAheadError`)
  - Backup ฐานข้อมูลก่อนอัปเกรด ถ้าต้อง rollback ให้ restore ฐานข้อมูล ไม่ใช่แค่สลับ image กลับ
  - หยุด container 1.0.2 ทุกตัวก่อน start 1.0.3 อย่ารันสองเวอร์ชันพร้อมกัน
  - Migration lock ตาราง `document_asset_refs` ระหว่าง validate constraint ตารางใหญ่จะใช้เวลาสักพัก
- ตั้งแต่เวอร์ชันนี้ server เช็ก schema ทุก ~30 วินาที และ replica เก่าจะ exit เมื่อเวอร์ชันใหม่ migrate ฐานข้อมูล
- ถ้าใช้ Qwen voice cloning ต้องเพิ่ม `cosyvoice-v3.5-plus` ใน `TTS_QWEN_MODELS` คู่กับ `qwen3-tts-flash` (เช่น `TTS_QWEN_MODELS=qwen3-tts-flash,cosyvoice-v3.5-plus`) ไม่อย่างนั้นจะได้ HTTP 403 เสียงที่ clone ไว้แบบเดิมต้อง clone ใหม่
- PBL v3 และ sandbox ปิดอยู่ ไม่ต้องตั้งค่าเพิ่ม ถ้าจะเปิดใช้ ดู [PBL v3 guide](lib/pbl/v3/README.md#try-the-sample) และ [sandbox README](lib/server/sandbox/README.md) เมื่อเปิด sandbox แล้วทุก owner ที่เข้าระบบได้จะใช้ sandbox ได้ (รวม anonymous) จึงต้องมี `ACCESS_CODE` หรือระบบ sign-in และตั้ง cap ให้ต่ำ
- ค่า env จาก 1.0.2 ยังใช้ได้เหมือนเดิม Image ยังไม่มี `.env*` และอ่านค่าจาก `.env.local` บนเครื่อง deploy

## [1.0.2] - 2026-11-03

Build จาก `develop` ที่ `49f98630` บน OpenMAIC upstream **v1.3.1** (1.0.1 อยู่บน upstream 1.2.0-rc.2)

### Upstream

- รวม OpenMAIC [1.2.0](CHANGELOG.md#120---2026-10-16), [1.2.1](CHANGELOG.md#121---2026-10-18), [1.3.0](CHANGELOG.md#130---2026-10-29) และ [1.3.1](CHANGELOG.md#131---2026-11-02) รวมถึง fix หลัง 1.3.1: ยอด usage ข้ามหน่วยเมื่อปัดเศษ (#2126) และไม่ตัด emoji ใน prompt ของ PBL evaluator (#2124)

### Added

- เสียงพากย์ผ่าน OpenRouter: model Gemini TTS (`google/*`) และ Kokoro 82M (`hexgrad/*`) ใช้ endpoint `/audio/speech` โดย Gemini แปลง PCM เป็น WAV รวมถึงรองรับ streaming TTS
- Generation run observability: log แต่ละขั้น (research, outline, content, actions, narration) เป็น event `GenerationObservability`
- `vista.app.yml` สำหรับ deploy บน AWS ผ่าน Portainer (network `portainer_default` แบบ external)

### Changed

- จำกัด output tokens ของการสร้างคอร์สผ่าน OpenRouter
- แยกการเริ่ม instrumentation ของ Node.js ออกจาก Edge runtime และแยก config ของ capability provider
- Workspace ใหม่ได้ค่า model ตั้งต้นใหม่ ส่วน workspace เดิมคงค่าที่เลือกไว้

### Fixed

- ทิ้ง action type ที่ model แต่งขึ้นที่ parser ไม่ทำให้ทั้งหน้าล้ม และกลับไปใช้ action ตั้งต้นเมื่อไม่เหลือ action ที่ใช้ได้ (#2137, PR #9)
- Narration ด้วย Gemini TTS ล้มด้วย `cannot be used with the chat/completions endpoint` บน image ก่อนหน้า
- ตรวจ authentication ก่อนเริ่ม generation และรองรับการกู้ run ที่ค้างแบบจำกัดขอบเขต
- กลับไปใช้ model ตั้งต้นของ provider เมื่อหา image model ไม่เจอ

### Deploy notes

- Image ไม่มี `.env*`, `openmaic.yml` หรือ `server-providers*.yml` ค่าทั้งหมดอ่านจาก `.env.local` บนเครื่อง deploy ตอนรัน ต้องอัปเดต model บนเครื่อง prod เอง:
  - `OPENAI_MODELS=mittr-1-0-max,mittr-luna,mittr-1-0` (ชื่อ `mittr-1-0-luna` ไม่มีบน endpoint)
  - `OPENROUTER_MODELS` ใช้ `anthropic/claude-sonnet-5.5` แทน `anthropic/claude-sonnet-4.6`
  - `IMAGE_OPENROUTER_MODELS` ขึ้นต้นด้วย `google/gemini-3.1-flash-lite-image`
  - `WEB_SEARCH_CLAUDE_BASE_URL`, `WEB_SEARCH_CLAUDE_API_KEY`, `WEB_SEARCH_CLAUDE_MODELS` สำหรับ web search
- ค่าที่เก็บในฐานข้อมูล (เปิด Web search, default model ของ workspace) ต้องตั้งใน Course Model Config ของ prod ถ้า prod ใช้ฐานข้อมูลคนละตัว
- ไม่มีการเปลี่ยน storage schema ที่ต้อง migrate เอง
- `/api/health` ใน container แสดง `version: 0.1.0` เพราะ `node server.js` ไม่ได้ตั้ง `npm_package_version`

## [1.0.1] - 2026-10-12

เวอร์ชันแรกที่ push ขึ้น GHCR บน OpenMAIC upstream 1.2.0-rc.2 (ไม่มีบันทึกรายละเอียด)
