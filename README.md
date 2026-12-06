# KFN Device Spoofer | كيه إف إن

تويك لجيلبريك Dopamine على iOS 16. يجمع الميزات السابقة في حزمة **واحدة** مع الاحتفاظ بالمعرف `com.roboa.ios26spoofer`.

**رابط المستودع لـ Sileo وZebra:**
https://abdalmalkall.github.io/kfn-device-spoofer/

- [إضافة إلى Sileo](sileo://source/https://abdalmalkall.github.io/kfn-device-spoofer/)
- [إضافة إلى Zebra](zbra://sources/add/https://abdalmalkall.github.io/kfn-device-spoofer/)
- [عرض أحدث إصدار قابل للتثبيت (Packages)](https://abdalmalkall.github.io/kfn-device-spoofer/Packages)

## الإصدار الأحدث

- **المصدر البرمجي:** `1.5.0~beta1`، مع الساعة الطويلة، والمظهر الأزرق، والخلفية بلون أو صورة، والتعريب، وتغيير اسم الموديل ورقم iOS المعروضين داخل الإعدادات.
- **حزمة التثبيت:** الإصدار المتاح فعليا يحدده ملف `docs/Packages`. لا يعني تحديث كود المصدر أن ملف DEB الجديد جاهز تلقائيا.
- **الإصدارات السابقة المحفوظة:** `1.4.0` و`1.4.3` في `docs/debs/`. لا تتوفر حزم مستقلة مبنية لـ`1.4.1` و`1.4.2` في هذا الأرشيف.
- **البناء والنشر:** `.github/workflows/kfn-build-publish.yml` يبني الإصدار من `source/` ويحدث `docs/` فقط إذا اكتمل بناء Rootless بنجاح.

## جديد في 1.5.0~beta2 — مؤشر البطارية الدائري

- دائرة بيضاء تعرض نسبة البطارية الحقيقية عند عدم توصيل الشاحن.
- عند الشحن تصبح الدائرة خضراء وتظهر علامة الصاعقة مع النسبة داخلها.
- تتحدث عند تغير حالة الشحن أو نسبة البطارية، ويمكن إظهارها أو إخفاؤها من إعدادات KFN.
- هذه إضافة مرئية لشاشة القفل المخصصة ولا تستبدل أيقونة البطارية الأصلية في شريط الحالة.
- هذه نسخة تجريبية لم تختبر بعد على iPhone X الحقيقي.

## الملفات

- `source/` — كود Theos والتعديلات والأيقونة وإعدادات التويك.
- `docs/` — فهرس APT والحزم وواجهة GitHub Pages.
- `scripts/update_apt.py` — إنشاء الفهارس والتحقق من حزم DEB الموجودة.

## English

Rootless iOS 16 tweak combining presentation-only iOS/model labels in Settings, a customizable Lock Screen, Arabic UI, cyan and tall clocks, and photo/solid-color backgrounds.

GitHub source code and installed package versions may differ until a successful build produces the next DEB. See `docs/Packages` for the actual downloadable version.

## Original work and limitations

Adapted from [RoboA-PLAYZ/iOS26Spoofer](https://github.com/RoboA-PLAYZ/iOS26Spoofer); review upstream redistribution permissions. Display changes are cosmetic; the tweak does not alter actual hardware, iOS version, or authentication. The Lock Screen overlay may obscure notifications. The APT repository is currently unsigned.
