# KFN Device Spoofer

تويك Rootless لـ iOS 16، مخصص لـ iPhone X مع Dopamine. يضيف ساعة لشاشة القفل ومؤشر بطارية دائري، ويتيح تغيير اسم الموديل ورقم iOS المعروضين في «حول».

## Gemini Siri integration (one KFN package)

From version `1.5.2~gemini1`, KFN Device Spoofer includes optional
Gemini Siri injection and a CLI in the same `com.roboa.ios26spoofer`
package. Settings → KFN Device Spoofer → KFN Gemini for Siri:
enable the feature, enter your personal Gemini API key, and set model.
Off by default; recognized question text goes to Google if enabled;
native Siri device actions remain with Apple. Uninstall previous standalone
`com.kfn.gemini` to avoid conflicting hooks. Back up before real iOS 16
tests. GPL-3.0 source and attribution: `source/gemini/`.

## التثبيت

أضف هذا المصدر إلى [Sileo](sileo://source/https://abdalmalkall.github.io/kfn-device-spoofer/) أو [Zebra](zbra://sources/add/https://abdalmalkall.github.io/kfn-device-spoofer/):

```text
https://abdalmalkall.github.io/kfn-device-spoofer/
```

ثبّت **KFN Device Spoofer**، اعمل Respring، ثم افتح **الإعدادات ← KFN Device Spoofer**. الإصدارات المتاحة موجودة في [فهرس الحزم](https://abdalmalkall.github.io/kfn-device-spoofer/Packages).

## الإعدادات

- **البطارية الدائرية:** النسبة الفعلية داخل دائرة بيضاء، وتتحول إلى الأخضر مع صاعقة أثناء الشحن. عند تعطيل الاستبدال ترجع بطارية iOS الأصلية. التطبيقات التي تخفي شريط الحالة لا يُفرض إظهاره فيها.
- **شاشة القفل:** ساعة طويلة أو زرقاء، وخلفية بصورة أو لون. إذا بدك خلفية iOS الأصلية، عطّل الخلفية المخصصة. [ملاحظات الساعة الطويلة](README_TALL_CLOCK_AR.md).
- **معلومات الجهاز:** التغيير في النص داخل «حول» فقط. لا يغيّر إصدار النظام ولا مكونات الجهاز.

## ترتيب الأيقونات — تجربة grid9

لتحديد مكان أيقونة على الشاشة الرئيسية: فعّل «ترك فراغات بين الأيقونات» من إعدادات KFN، اعمل Respring ثم ادخل وضع تحرير الشاشة الرئيسية (ضغط مطول على مكان فارغ). اسحب أيقونة التطبيق إلى خانة فارغة، أو اضغط على التطبيق لتحديده ثم اضغط على خانة فارغة داخل الشبكة. اضغط على الأيقونة نفسها مرة ثانية لإلغاء تحديدها. مع «التبديل الذكي بين أيقونتين»، حدد أيقونة واضغط على أيقونة أخرى لتبديل مكانيهما دون إعادة صف باقي التطبيقات. تعرض الشبكة إطارا أخضر للخانة المستهدفة عند السحب، وفي Grid 9 يتم التقاط رفع الإصبع مباشرة فوق الخانة الخضراء لحفظ المكان دون انتظار قبول iOS الأصلي لعملية الإسقاط، مع إعادة تهيئة نموذج الأيقونات بعد حفظه، ويوجد زر «تراجع عن آخر حركة» داخل الإعدادات. لا تُعاد الأيقونات غير المنقولة تلقائيا لأول صف، ويجري إبقاء الأيقونات المتزاحمة بأقرب خانة فاضية. لا يشمل ذلك الـ Dock أو الصفحات التي تحتوي ودجات. عند تعطيل الخيار يرجع ترتيب النظام الأصلي، ويوجد زر لمسح مواقع KFN المحفوظة. الوظيفة تجريبية وتتطلب اختبارا على iOS 16.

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
