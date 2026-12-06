# KFN Device Spoofer — معاينة الساعة الطويلة

هذا تحديث **تجريبي** لشاشة القفل، مستوحى بصريا من الصورة التي أرسلها المستخدم. يحتفظ بالكود السابق الخاص بإصدار iOS واسم الموديل، ويضيف خيار **تفعيل الساعة الطويلة** باللون الرمادي على خلفية داكنة مع تاريخ عربي. ما زالت خيارات الخلفية بصورة أو لون متاحة.

## التجربة من أوبونتو

افتح الطرفية على جهاز عليه Theos ثم نفّذ:

```bash
cd ~/JailbreakTweaks/iOS26Spoofer
mkdir -p "$HOME/KFN-Backup-TallClock"
cp KFNLockScreen.x control prefs/Resources/Root.plist "$HOME/KFN-Backup-TallClock/"
BASE="https://raw.githubusercontent.com/abdalmalkall/kfn-device-spoofer/preview/tall-clock/source"
curl -fL "$BASE/KFNLockScreen.x" -o KFNLockScreen.x
curl -fL "$BASE/control" -o control
curl -fL "$BASE/prefs/Resources/Root.plist" -o prefs/Resources/Root.plist
export THEOS="$HOME/theos"
export PATH="$THEOS/bin:$PATH"
make clean package FINALPACKAGE=1 DEBUG=0
```

المفروض يبني ملف `packages/com.roboa.ios26spoofer_1.5.0~beta1_iphoneos-arm64.deb`. ثبّته يدويا على جهاز اختبار عليه جيلبريك، ولا ترفعه إلى مستودع Sileo العام قبل التأكد من أنه يعمل بشكل صحيح.

## ملاحظات

- شاشة القفل الأصلية مسؤولة عن أمان الهاتف وفتحه. الإضافة لا تتعامل مع رمز المرور أو Face ID.
- هذا تقريب بصري وليس تطابقا مضمونا 100% مع الصورة المرجعية.
- التصميم والكود مستقلان ولا يتضمنان نسخ ملفات من مشروع آخر.
- ارجع لنسختك السابقة إذا ظهرت مشاكل في SpringBoard.
