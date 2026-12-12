# تعريب لعبة GTA VI للـ PC 🇸🇦🎮

تعريب شامل غير رسمي للعبة **Grand Theft Auto VI** لنسخة الحاسب الشخصي (PC)، يشمل ترجمة القوائم والواجهة وحوارات القصة مع دعم كامل للخط العربي والكتابة من اليمين لليسار (RTL) وإمكانية اختيار الخط المناسب لك.

- **المعرّب / المطور:** Tetn_5
- **X (تويتر):** [@Tetn_5](https://x.com/Tetn_5)
- **GitHub:** [Tetn5](https://github.com/Tetn5)

---

## ✨ المميزات
- تغطية شاملة للنصوص (الواجهة، القوائم، وحوارات القصة).
- **اختيار خط الترجمة:** يتيح لك السكربت الاختيار بين **4 خطوط عربية** مدمجة مع معاينة شكل كل خط قبل التشغيل.
- **تثبيت وتشغيل آمن 100%:** ملفات بيانات صافية + سكربت `.bat` مفتوح المصدر بدون أي ملفات `.exe` أو `.dll` خارجية (لا يسبب مشاكل مع برامج الحماية).
- **يدعم بورت `VODKA` وبورت `LarpCity (larp)` وبورت `Mandy / Leonida`:** مع فحص وتهيئة ومزامنة تلقائية (ديناميكية) تحافظ على عمل التعريب حتى بعد تحديث البورت.
- **تشغيل ذكي للكاش (Shader Cache):** يتحقق السكربت تلقائياً من وجود الشادرز المترجمة مسبقاً في الكاش ويتخطى إعادة ترجمتها في المرات القادمة لتسريع الدخول للعبة.
- **تعديل مباشر بدون المساس بملفات اللعبة الأصلية (`.rpf`):** يتم تحميل التعريب أثناء التشغيل فقط.

---

## 🎨 معاينة الخطوط المتوفرة

يمكنك اختيار الخط المناسب لك عند تشغيل `Play_Arabic.bat` (أو الضغط على `P` لعرض الصورة محلياً، و`F` لتغيير الخط في أي وقت):

![معاينة خطوط تعريب GTA VI](assets/font_preview.png)

| الرقم | اسم الخط | الملف |
| :---: | :--- | :--- |
| **1** | **IBM Plex Arabic** *(الافتراضي)* | `fonts/ar_font_ibm_plex.bin` |
| **2** | **Thmanyah Sans** *(خط ثمانية)* | `fonts/ar_font_thmanyah_sans.bin` |
| **3** | **Thmanyah Serif** *(ثمانية سيريف)* | `fonts/ar_font_thmanyah_serif.bin` |
| **4** | **Tahoma** *(تاهوما الكلاسيكي)* | `fonts/ar_font_tahoma.bin` |

---

## 📥 خطوات التركيب والتشغيل (دليل المستخدم)

### الخطوة 1: التحميل وفك الضغط
1. حمّل آخر إصدار من قسم **[Releases](https://github.com/Tetn5/GTA6-Arabic/releases/latest)** (ملف `GTA6-Arabic-v0.5.zip`).
2. **مهم:** فك الضغط عن **جميع** الملفات في مجلد واحد على جهازك (لا تشغّل السكربت من داخل برنامج الضغط مباشرة).
3. تأكد من وجود الملفات الأساسية داخل المجلد:
   - `Play_Arabic.bat`
   - `ar_strings_packed.bin`
   - مجلد `fonts\`
   - مجلد `tools\`
   - `font_preview.png`

### الخطوة 2: التشغيل والإعداد لأول مرة
اضغط دبل كليك على **`Play_Arabic.bat`** واتبع الخطوات البسيطة:
1. **اختيار مجلد البورت (`Step 1/3`):** ستفتح نافذة ويندوز لاختيار مجلد بورت **`VODKA`** أو **`LarpCity (larp)`** أو **`Mandy / Leonida`**.
   - *ملاحظة:* يقوم `Play_Arabic.bat` تلقائياً بتفعيل دعم التعريب وإعادة البناء عند الحاجة، وحتى إذا نزل تحديث جديد للبورت يعيد ربط التعريب تلقائياً عند التشغيل!
2. **اختيار مجلد اللعبة (`Step 2/3`):** ستفتح نافذة لاختيار مجلد لعبة GTA VI (الذي يحتوي على `game_scarlett_master.exe`).
3. **اختيار الخط (`Step 3/3`):** اكتب رقم الخط المطلوب (`1` إلى `4`) ثم اضغط `Enter`.
   - يمكنك كتابة **`P`** لفتح صورة معاينة الخطوط ومشاهدتها قبل الاختيار.

### الخطوة 3: التشغيل في المرات القادمة
يحفظ السكربت مجلداتك وخطك المفضل تلقائياً:
- اضغط **`Enter`** فقط لتشتغل اللعبة بالتعريب فوراً!
- أو اكتب **`F`** لتغيير الخط، **`P`** لمعاينة الخطوط، **`S`** لفتح الإعدادات وأدوات البورت.

---

## 💡 توجيهات ونصائح مهمة
- **ترجمة الشادرز (Shader Cache):** في أول تشغيل فقط قد ينتظر البورت ترجمة الشادرز وحفظها في الكاش؛ في جميع المرات التالية يكتشف `Play_Arabic.bat` وجود الكاش تلقائياً ويتجاوز إعادة الترجمة لتدخل اللعبة بسرعة.
- **رسالة Windows SmartScreen:** إذا ظهرت نافذة حماية من ويندوز عند تشغيل `.bat`، اضغط **More info** ← **Run anyway**.
- **تغيير مجلد البورت أو اللعبة لاحقاً:** شغّل `Play_Arabic.bat` ← اكتب **`S`** ← اختر **`[5] Change saved Port / Game folders`**.

---

## ⚠️ ملاحظة قانونية (Disclaimer)
- هذا المستودع **لا يحتوي على أي ملفات من اللعبة الأصلية** أو ملفات تنفيذية أو مفاتيح فك تشفير.
- تحتاج إلى نسختك الخاصة من اللعبة وبورت التشغيل الخاص بك.
- التعريب في مرحلته الأولية وقد يحتوي على بعض الأخطاء الإملائية أو الصياغية التي يتم تحسينها باستمرار.

---

## English Guide
Unofficial Arabic localization pack for **GTA VI** on PC, featuring shaped RTL Arabic text, **4 selectable Arabic font patches**, automatic port setup, and smart shader-cache detection.

1. Download and extract **`GTA6-Arabic-v0.5.zip`** into one folder.
2. Double-click **`Play_Arabic.bat`**:
   - **Step 1/3:** Pick your **`VODKA`**, **`LarpCity (larp)`**, or **`Mandy / Leonida`** Port folder in the popup dialog.
   - **Step 2/3:** Pick your GTA VI Game folder in the popup dialog.
   - **Step 3/3:** Choose a font (`1–4`), press `P` to preview fonts, or `S` for Port Tools.
3. On future launches, just press **Enter** to play (it automatically skips shader precompilation when a compiled shader cache is already present).

Created by **Tetn_5** — X: [@Tetn_5](https://x.com/Tetn_5) | GitHub: [Tetn5](https://github.com/Tetn5)
