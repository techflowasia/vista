# Vista: สเปกการ merge `main` เข้า `develop` แทนการ cherry-pick

สถานะ: **ดำเนินการแล้ว** ใน [PR #24](https://github.com/techflowasia/vista/pull/24) · `develop` ก่อนและหลัง merge (`24ff580c` → `eabf36f0`) มี tree เดียวกัน `c3ade5d3` และรวมประวัติ `main` ถึง `09ea0282` แล้ว ข้อ 1–5 เป็นบันทึกของรอบนี้ สำหรับรอบใหม่ให้ใช้ข้อ 6

เอกสารนี้กำหนดวิธีทำให้ git รู้ว่าคอมมิตจาก `main` ที่ `develop` มีเนื้อหาเทียบเท่าแล้ว "ถูก merge แล้ว" โดยไม่เปลี่ยนเนื้อหาของ `develop` และกำหนดวิธี sync จาก `main` ต่อจากนี้ เครื่องมือตรวจที่ใช้คือ [`scripts/check-upstream-sync.sh`](scripts/check-upstream-sync.sh) (ดู [README-VISTA.md](README-VISTA.md#ตรวจคอมมิตใหม่จาก-upstream-main--develop))

## 1. ปัญหา

`develop` รับงานจาก `main` ด้วยการ cherry-pick (เช่น PR #7, #8) ซึ่งสร้าง SHA ใหม่ git จึงยังนับคอมมิตต้นทางว่ายังไม่ได้ merge

- `git log origin/develop..origin/main` แสดง **56 คอมมิต** แต่สคริปต์ตรวจรายงาน `SAME: 51  PORTED: 3  DRIFT: 0  GAP: 2  MISSING: 0` คือไม่มีเนื้อหาที่ขาดจริง
- คอมมิตใหม่จริงๆ ใน `main` จะถูกกลบอยู่ในรายการ 56 คอมมิตเดิม และรายการนี้จะยาวขึ้นทุกรอบ cherry-pick
- ทดลอง `git merge origin/main` บน `develop` แล้วชนกัน 8 ไฟล์ ทุกไฟล์ควรใช้ฝั่ง `develop` (ดูข้อ 3)
- **ความเสี่ยงที่ซ่อนอยู่:** git รวม `tests/server/generation-steps/scene-actions.test.ts` ให้เองโดยไม่ชน และดึง test ของ `main` 30 บรรทัดเข้ามา test ชุดนี้คาดว่า generator ถูกเรียก 2 ครั้ง ซึ่งไม่ตรงกับโค้ดของ `develop` (ดู #2137 ในข้อ 3) จึงจะ fail ทั้งที่ไม่ขึ้นเป็น conflict

## 2. เป้าหมาย

1. หลัง merge แล้ว `git log origin/develop..origin/main` ต้องเหลือ 0 คอมมิต
2. tree ของ `develop` ต้องไม่เปลี่ยน (`git diff` ระหว่างก่อนและหลัง merge ว่าง)
3. จุดที่ `develop` ตั้งใจทำต่างจาก `main` ต้องมีบันทึกเหตุผลถาวร เพราะหลัง merge แล้ว git และสคริปต์ตรวจจะไม่แสดงจุดเหล่านี้อีก
4. sync ครั้งถัดไปใช้ merge ปกติ และเห็นเฉพาะคอมมิตใหม่จริงๆ

นอกขอบเขต: การ port โค้ดใหม่จาก `main`, การเปลี่ยน logic ของ `develop`, การแก้ CI ที่ไม่รันบน PR

## 3. จุดที่ `develop` ตั้งใจทำต่างจาก `main`

ไฟล์ที่ชนเมื่อ merge ตรงๆ และไฟล์ที่ git รวมให้เองแต่ผิด:

| ไฟล์ | คอมมิตใน `main` | `develop` ทำอะไรแทน | ใช้ |
| --- | --- | --- | --- |
| `lib/server/generation/steps/scene-actions.ts` | `a57e57be` (#2137) | ย้ายการกรอง action type ที่โมเดลแต่งขึ้นไปไว้ใน parser ของ `@openmaic/generation` (`37384d75`) step เรียก generator ครั้งเดียว | `develop` |
| `tests/server/generation-steps/scene-actions.test.ts` (git รวมให้เอง) | `a57e57be` (#2137) | test ของ `main` ทดสอบการกรองใน step และการเรียกครั้งที่สอง ซึ่ง `develop` ไม่มีแล้ว | `develop` |
| `e2e/fixtures/mock-api.ts`, `e2e/tests/generation-flow.spec.ts` | `2a5147cf` (#2151) | ใช้ barrier `afterFirstScene ?? beforeSecondScene` และ `beforeCompletion` ที่ละเอียดกว่า | `develop` |
| `tests/server/access-code-startup.test.ts` | `2a5147cf` (#2151) | mock ด้วย `importOriginal` และตรวจว่าไม่มี `console.error` | `develop` |
| `packages/@openmaic/generation/package.json` | `773a2fd7` (#2182) | ไม่ bump ตาม #2182 เพราะ #2209, #2210 bump ไปที่ 0.3.31 แล้ว | `develop` |
| `lib/ai/llm.ts`, `tests/ai/llm-fallback.test.ts` | `2a5147cf` (#2151) | มีบรรทัดของ `main` ครบแล้ว และเพิ่มเติมอีก | `develop` |
| `lib/server/provider-config.ts` | `472ad05b` (#1949), `2d4fe5c3` (#1976) | มีบรรทัดของ `main` ครบแล้ว | `develop` |
| `lib/generation-run-client/use-generation-run.ts` | `6c029062` (#2185) | มีบรรทัดของ `main` ครบแล้ว | `develop` |

ถ้า `main` แก้ไฟล์เหล่านี้อีก merge รอบถัดไปจะชนตามปกติ ให้ใช้ตารางนี้ตัดสินใจ และอัปเดตตารางเมื่อจุดใดเลิกต่างแล้ว

## 4. ทางเลือก

| ทางเลือก | ผล | ความเสี่ยง |
| --- | --- | --- |
| **A. `git merge -s ours origin/main`** (แนะนำ) | tree ของ `develop` ไม่เปลี่ยน และ git นับว่า merge ครบ 56 คอมมิต | ถ้ามีคอมมิตที่ port ไม่ครบ จะถูกนับว่า merge แล้วโดยไม่เตือนอีก ลดได้ด้วยการตรวจก่อน merge (ข้อ 5.1) และตารางในข้อ 3 |
| B. merge ปกติ แล้วแก้ conflict ทีละไฟล์ | ได้ผลเดียวกับ A ถ้าเลือก `develop` ทุกจุด | พลาดไฟล์ที่ git รวมให้เองได้ง่าย (`scene-actions.test.ts`) ทำให้ test fail หรือได้ logic ของ `main` กลับมา |
| C. `git merge -X ours origin/main` | ใช้ฝั่ง `develop` เฉพาะ hunk ที่ชน | **ห้ามใช้:** hunk ที่ไม่ชนยังถูกรวมจาก `main` จึงได้ test ของ #2137 เข้ามา |
| D. cherry-pick ต่อไป | ไม่ต้องทำอะไรตอนนี้ | รายการค้างยาวขึ้นทุกรอบ คอมมิตใหม่ถูกกลบ และ merge ทุกครั้งชนซ้ำ |

`-s ours` (strategy) ต่างจาก `-X ours` (option ของ strategy `ort`): `-s ours` ไม่อ่านเนื้อหาจาก `main` เลย ส่วน `-X ours` ยังรวม hunk ที่ไม่ชนเข้ามา

## 5. ขั้นตอนที่ใช้ครั้งเดียวใน PR #24 (ทางเลือก A)

### 5.1 ตรวจก่อน merge

```bash
scripts/check-upstream-sync.sh --fetch --verbose
```

เงื่อนไขที่ต้องผ่าน: `MISSING: 0` และ `GAP` มีแค่ `2a5147cf` (#2151) กับ `773a2fd7` (#2182) ถ้ามีคอมมิตอื่นใน `MISSING` หรือ `GAP` ให้หยุด และตัดสินใจเรื่องคอมมิตนั้นก่อน (port หรือเพิ่มในข้อ 3 พร้อมเหตุผล)

### 5.2 Merge

```bash
git switch -c chore/vista-merge-main-YYYYMMDD origin/develop
git merge -s ours --no-ff 09ea0282665af3ef05e754404812872f46e4a13c
```

Commit message ระบุ SHA ของ `main` ที่ merge และอ้างถึงเอกสารนี้ เช่น:

```text
chore(vista): record main 09ea0282 as merged into develop

develop already carries every main commit up to 09ea0282 by cherry-pick
(check-upstream-sync: SAME 51, PORTED 3, GAP 2, MISSING 0). This merge
keeps develop's tree and only records main as merged. The intentional
differences are listed in vista.upstream-merge.spec.md section 3.
```

### 5.3 ตรวจหลัง merge

```bash
git diff origin/develop HEAD --stat        # ต้องว่าง
git log --oneline HEAD..origin/main | wc -l # ต้องเป็น 0
scripts/check-upstream-sync.sh --target HEAD # ต้องได้ 0 ทุกหมวด, exit 0
```

### 5.4 PR

- ใช้ `.github/pull_request_template.md`, assignee คือผู้ดูแล `develop`
- **merge แบบ merge commit เท่านั้น** ห้าม squash หรือ rebase เพราะจะเสีย parent ที่ชี้ไป `main` และการ merge ครั้งนี้จะไม่มีผล
- CI ไม่รันบน PR ของ repo นี้ ให้แนบผลของข้อ 5.3 ใน PR แทน (tree ไม่เปลี่ยน จึงไม่มีผลต่อ build และ test)

## 6. นโยบาย sync หลังจากนี้

- **sync ตามรอบ:** เปิด PR ที่ merge `origin/main` เข้า `develop` (merge ปกติ ไม่ใช่ `-s ours`) ถ้าชนให้ใช้ตารางในข้อ 3 และตรวจไฟล์ที่ git รวมให้เองด้วย `git diff --cached origin/develop` ไม่ใช่ดูแค่ไฟล์ที่ชน
- **ห้ามใช้ `-s ours` ในการ sync ตามรอบ** เพราะจะข้ามเนื้อหาทั้งหมดจาก `main`
- **cherry-pick ใช้เฉพาะ hotfix ด่วน:** ตรวจจุดที่แก้ซ้ำในการ merge รอบถัดไป เพราะอาจเกิด conflict ได้
- **สคริปต์ตรวจยังใช้ได้:** หลัง merge แล้วจะแสดงเฉพาะคอมมิตที่เข้า `main` หลังจากนั้น `MISSING`/`GAP` ที่เจอเป็นสัญญาณจริง
- PR ที่ merge `main` เข้า `develop` ห้าม squash หรือ rebase

## 7. ความเสี่ยงและวิธีรับมือ

| ความเสี่ยง | ผลกระทบ | วิธีรับมือ |
| --- | --- | --- |
| ย้อนกลับยาก: git ถือว่า 56 คอมมิตนี้ merge แล้วตลอดไป | ถ้าวันหลังต้องการ logic แบบ `main` (เช่น #2137 แบบเดิม) git จะไม่เสนอให้ ต้องแก้ด้วยมือ | ตารางในข้อ 3 บอกว่าต่างตรงไหนและดูต้นฉบับได้จาก SHA |
| merge คอมมิตที่ port ไม่ครบโดยไม่รู้ตัว | เนื้อหาจาก `main` หายไปเงียบๆ | ต้องผ่านข้อ 5.1 ก่อนทุกครั้ง |
| คนอื่นทำ merge ปกติในอนาคตแล้วเลือกฝั่งผิด | logic ของ `main` กลับมาทับจุดที่ตั้งใจต่าง | ตารางในข้อ 3 และกฎตรวจ `git diff --cached` ในข้อ 6 |
| PR ถูก squash หรือ rebase | การ merge ไม่มีผล รายการ 56 คอมมิตกลับมา | ระบุใน PR และ merge ด้วย `gh pr merge --merge` |
| CI ไม่รันบน PR | ไม่มีการยืนยันอัตโนมัติ | ข้อ 5.3: tree ไม่เปลี่ยน จึงไม่มีผลต่อ build และ test |

## 8. เกณฑ์ว่าเสร็จ

- [x] ข้อ 5.1 ผ่าน และแนบผลใน PR #24
- [x] `git diff 24ff580c eabf36f0` ว่าง
- [x] `git rev-list --count eabf36f0..09ea0282` เป็น 0
- [x] `scripts/check-upstream-sync.sh` exit 0 หลัง merge
- [x] README-VISTA.md ระบุนโยบายในข้อ 6 และผลหลัง PR #24
