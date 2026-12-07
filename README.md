# KFN Device Spoofer

تويك Rootless لـ iOS 16، مخصص لـ iPhone X مع Dopamine. يضيف ساعة لشاشة القفل ومؤشر بطارية دائري، ويتيح تغيير اسم الموديل ورقم iOS المعروضين في «حول».

## التثبيت

أضف هذا المصدر إلى [Sileo](sileo://source/https://abdalmalkall.github.io/kfn-device-spoofer/) أو [Zebra](zbra://sources/add/https://abdalmalkall.github.io/kfn-device-spoofer/):

```text
https://abdalmalkall.github.io/kfn-device-spoofer/
```

ثبّت **KFN Device Spoofer**، اعمل Respring، ثم افتح **الإعدادات ← KFN Device Spoofer**. آخر حزمة منشورة وقت تحديث هذا الملف هي `1.5.0~beta13). الإصدارات المتاحة موجودة في [فهرس الحزم](https://abdalmalkall.github.io/kfn-device-spoofer/Packages).

## الإعدادات

- **البطارية الدائرية:** النسبة الفعلية داخل دائرة بيضاء، وتتحول إلى الأخضر مع صاعقة أثناء الشحن. عند تعطيل الاستبدال ترجع بطارية iOS الأصلية. التطبيقات التي تخفي شريط الحالة لا يُفرض إظهاره فيها.
- **شاشة القفل:** ساعة طويلة أو زرقاء، وخلفية بصورة أو لون. إذا بدك خلفية iOS الأصلية، عطّل الخلفية المخصصة. [ملاحظات الساعة الطويلة](README_TALL_CLOCK_AR.md).
- **معلومات الجهاز:** التغيير في النص داخل «حول» فقط. لا يغيّر إصدار النظام ولا مكونات الجهاز.

## آخر تعديلات البطارية

- **Beta 13:** محاولة إخفاء مستطيل الشحن الأصلي تحت الدائرة. نجح البناء والنشر، لكن النتيجة على الآيفون لسه ما تأكدت.
- **Beta 12:** منع ظهور دائرتين في نفس شريط الحالة.
- **Beta 11:** دعم نوافذ شريط الحالة الصغيرة داخل التطبيقات.
- **Beta 7–10:** استبدال الأيقونة، تحسين ثباتها عند وصل الشاحن، وتعديل شكل الدائرة.
- **Beta 3–6:** تجربة المؤشر العائم، ترتيب الإعدادات، وإضافة استبدال ساعة القفل.

## المصدر

الكود في [`source/`](source/)، وحزم التثبيت وفهارسها في [`docs/`](docs/). ينشئ [`scripts/update_apt.py`](scripts/update_apt.py) فهارس APT بعد نجاح البناء.

## English

Rootless iOS 16 tweak for a circular battery indicator, Lock Screen styling, and cosmetic model/version labels in Settings. See the [package index](https://abdalmalkall.github.io/kfn-device-spoofer/Packages) for installable versions.

المشروع مبني على [RoboA-PLAYZ/iOS26Spoofer](https://github.com/RoboA-PLAYZ/iOS26Spoofer). راجع شروط المشروع الأصلي قبل إعادة التوزيع. التويك لا يغيّر رمز القفل أو Face ID. قد تتداخل الساعة المخصصة مع بعض الإشعارات. مستودع APT غير موقّع.
