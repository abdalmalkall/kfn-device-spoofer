# KFN Device Spoofer | كيه إف إن

تويك لجيلبريك Dopamine على iOS 16. يجمع الميزات السابقة في حزمة **واحدة** مع الاحتفاظ بالمعرف `com.roboa.ios26spoofer`.

**رابط المستودع لـ Sileo وZebra:**
https://abdalmalkall.github.io/kfn-device-spoofer/

- [إضافة إلى Sileo](sileo://source/https://abdalmalkall.github.io/kfn-device-spoofer/)
- [إضافة إلى Zebra](zbra://sources/add/https://abdalmalkall.github.io/kfn-device-spoofer/)
- [عرض أحدث إصدار قابل للتثبيت (Packages)](https://abdalmalkall.github.io/kfn-device-spoofer/Packages)

## الإصدار الأحدث

- **المصدر البرمجي:** `1.5.0~beta6`، مع الساعة الطويلة، والمظهر الأزرق، والخلفية بلون أو صورة، والتعريب، وتغيير اسم الموديل ورقم iOS المعروضين داخل الإعدادات.
- **حزمة التثبيت:** `1.5.0~beta6` مبنية ومنشورة فعليا، ويمكن التأكد منها عبر `docs/Packages`.
- **الإصدارات السابقة المحفوظة:** `1.4.0` و`1.4.3` في `docs/debs/`. لا تتوفر حزم مستقلة مبنية لـ`1.4.1` و`1.4.2` في هذا الأرشيف.
- **البناء والنشر:** `.github/workflows/kfn-build-publish.yml` يبني الإصدار من `source/` ويحدث `docs/` فقط إذا اكتمل بناء Rootless بنجاح.

## جديد في 1.5.0~beta6 — مؤشر البطارية الدائري

- دائرة بيضاء تعرض نسبة البطارية الحقيقية عند عدم توصيل الشاحن.
- عند الشحن تصبح الدائرة خضراء وتظهر علامة الصاعقة مع النسبة داخلها.
- تتحدث عند تغير حالة الشحن أو نسبة البطارية، ويمكن إظهارها أو إخفاؤها من إعدادات KFN.
- المؤشر الجديد يعمل بواسطة SpringBoard على شاشة القفل والرئيسية وداخل التطبيقات، ويمكن إيقافه من إعدادات KFN.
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

## إصلاح دائرة البطارية لكل الحالات (Beta 3)

مؤشر صغير مستقل فوق شريط الحالة تديره نافذة شفافة لا تلتقط اللمس في SpringBoard. يعرض نسبة الشحن الحقيقية باللون الأبيض، ويتحول إلى الأخضر ويضيف صاعقة عند الشحن. يعمل على شاشة القفل والرئيسية وأثناء استعمال التطبيقات. خيار التحكم: «إظهار المؤشر في جميع الشاشات». تم إخفاء دائرة شاشة القفل السابقة افتراضيا لتجنب الازدواج. قد يظهر فوق التطبيقات الكاملة أو يتداخل مع شريط الحالة في بعض الحالات، ويمكن إيقافه فورا من الإعدادات.

## Beta 4 — إعادة هيكلة الإعدادات وتصغير دائرة البطارية

تم تصغير المؤشر العام من 38 إلى 24 نقطة وإزاحته إلى موضع لا يغطي إشارة Wi-Fi على iPhone X، مع ضبط الحجم والموقع والجهة من داخل الإعدادات. ترتيب جديد: عام، البطارية الدائرية، شاشة القفل، معلومات الجهاز، متقدم. للحماية من تكرار المؤشر، تم إخفاء دائرة القفل القديمة.

## Beta 5 — استبدال ساعة شاشة القفل الأصلية

أصبح خيار «استبدال ساعة القفل الأصلية» متاحا ومفعّلا افتراضيا. يخفي الوقت الأصلي فقط داخل SBFLockScreenDateView بشرط ظهور ساعة KFN أولا، ويستعيده عند تعطيل الميزة أو فتح الجهاز. تظل وظائف Face ID ورمز القفل والإشعارات والتاريخ تحت إدارة iOS. إذا أطفأت خلفية شاشة القفل المخصصة، تظهر ساعة KFN فوق خلفية iOS الأصلية. لا يغيّر هذا التحديث ساعة شريط الحالة داخل التطبيقات.

## Beta 6 — إصلاح ساعة iOS 16 الأصلية

تم إصلاح السبب الأساسي لبقاء الساعة القديمة: iOS 16 يستخدم `CSProminentTimeView` داخل `CSProminentDisplayView` بدلا من الاعتماد فقط على `SBFLockScreenDateView`. أصبحت ساعة KFN تحل محل عرض الوقت الأصلي عند ظهورها، مع استعادة عرض الوقت الطبيعي عند مغادرة شاشة القفل أو تعطيل الميزة. لم يتغير نظام Face ID أو رمز المرور أو الأزرار الأصلية. تم كذلك منع اختفاء الساعة المخصصة بمجرد نجاح Face ID وقبل سحب شاشة القفل.

بعد التثبيت قم بعمل Respring ثم تأكد من تفعيل «استبدال ساعة القفل الأصلية». إظهار الساعة الطويلة يتطلب «تفعيل الساعة الطويلة». هذه نسخة تجريبية لم يتم اختبارها فعليا على iPhone X، وفي حال وجود تعارض مع تويكات شاشة قفل أخرى يمكن إيقاف ميزة الاستبدال من إعدادات KFN.
