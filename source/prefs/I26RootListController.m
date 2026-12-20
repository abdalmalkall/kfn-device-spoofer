#import <Preferences/PSListController.h>
#import <Preferences/PSSpecifier.h>
#import <UIKit/UIKit.h>
#import <PhotosUI/PhotosUI.h>
#import <math.h>
#import <CoreFoundation/CoreFoundation.h>
#import <spawn.h>

extern char **environ;
static CFStringRef const kDomain = CFSTR("com.roboa.ios26spoofer");
static CFStringRef const kNotification = CFSTR("com.roboa.ios26spoofer/preferences.changed");
static CFStringRef const kGeminiDomain = CFSTR("com.kfn.gemini");
static CFStringRef const kGeminiNotification = CFSTR("com.kfn.gemini/preferences.changed");

static NSString *KFNGet(CFStringRef key, NSString *fallback) {
    CFPreferencesAppSynchronize(kDomain);
    CFTypeRef value = CFPreferencesCopyAppValue(key, kDomain);
    if (!value) return fallback;
    NSString *result = fallback;
    if (CFGetTypeID(value) == CFStringGetTypeID() &&
        [(__bridge NSString *)value length]) {
        result = [(__bridge NSString *)value copy];
    }
    CFRelease(value);
    return result;
}

static void KFNNotifyGridPositionsChanged(void) {
    NSString *token = [NSUUID UUID].UUIDString;
    CFPreferencesSetAppValue(CFSTR("kfnGridRefreshToken"), (__bridge CFStringRef)token, kDomain);
    CFPreferencesAppSynchronize(kDomain);
    CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
        kNotification, NULL, NULL, YES);
}

static void KFNSave(CFStringRef key, NSString *value) {
    CFPreferencesSetAppValue(key, (__bridge CFStringRef)value, kDomain);
    CFPreferencesAppSynchronize(kDomain);
    CFNotificationCenterPostNotification(
        CFNotificationCenterGetDarwinNotifyCenter(), kNotification,
        NULL, NULL, YES);
}

// Lock Screen photo and color picker.
static NSString *const KFNLockWallpaperPath = @"/var/mobile/Library/Preferences/com.roboa.ios26spoofer-lockscreen.jpg";
static void KFNSetBackgroundMode(NSString *mode) { KFNSave(CFSTR("lockBackgroundMode"), mode); }

@interface I26RootListController : PSListController <PHPickerViewControllerDelegate, UIColorPickerViewControllerDelegate>
@end

// Settings display Arabic by default.
static BOOL KFNArabicUI(void) {
    CFPreferencesAppSynchronize(kDomain);
    CFTypeRef value=CFPreferencesCopyAppValue(CFSTR("lockArabicUI"),kDomain);
    if (!value) return YES;
    BOOL enabled=CFGetTypeID(value)==CFBooleanGetTypeID() ?
        CFBooleanGetValue((CFBooleanRef)value) : YES;
    CFRelease(value);
    return enabled;
}
static NSString *KFNArabicFooter(NSString *value) {
    if (!KFNArabicUI() || !value) return value;
    NSDictionary *t=@{
      @"Choose the settings language and apply changes.":@"اختر لغة الإعدادات ثم طبّق التغييرات.",
      @"Gemini is experimental, off by default, and sends recognized question text to Google. Siri device actions remain native.":@"Gemini تجريبي ومعطّل افتراضياً. عند تفعيله يُرسل نص السؤال إلى Google، بينما أوامر الجهاز تبقى مع Siri.",
      @"Replaces Apple's original battery icon in the status bar. The new white ring shows the real percentage, and becomes green with a bolt while charging. Works wherever the native UIKit status bar is visible. Disable to restore the Apple battery icon.":@"يستبدل أيقونة بطارية iOS الأصلية بدائرة KFN في مكانها بشريط الحالة. تصبح خضراء مع الصاعقة أثناء الشحن. يمكن تعطيل الميزة لاستعادة أيقونة النظام.",
      @"Native replacement follows Apple's battery position automatically. Size is adjustable between 16 and 24. Right/left and X/Y offsets only affect the older floating overlay if native replacement is disabled.":@"المؤشر الجديد يتبع مكان بطارية النظام تلقائيا. يمكن تغيير الحجم من 16 إلى 24. خيارات الجهة والإزاحة مخصصة للوضع العائم القديم فقط.",
      @"Enable the global battery circle on the Lock Screen, Home Screen and in apps. White when unplugged, green with a bolt when charging. The default 24pt size avoids covering Wi-Fi on iPhone X.":@"دائرة البطارية تظهر في شاشة القفل والرئيسية والتطبيقات. بيضاء بدون شاحن وخضراء مع الصاعقة عند الشحن. الحجم الافتراضي 24 لتجنب التداخل مع الواي فاي.",
      @"Only cosmetic device/version text in Settings. Real iOS and hardware are unchanged.":@"تغيير شكلي للاسم والإصدار في الإعدادات فقط. نظام iOS والجهاز الحقيقي لا يتغيران.",
      @"Customize the clock and wallpaper. Authentication and screen unlocking remain handled by iOS.":@"خصص الساعة والخلفية دون تغيير رمز القفل أو طريقة فتح الهاتف.",
      @"Change values in Settings. Size 18–34 pt, X offset 0–35, Y offset -14–14. The right-side option can overlap time on some layouts.":@"تعديل الحجم والمكان: 18 إلى 34 للحجم و0 إلى 35 للأفقي وناقص 14 إلى 14 للعمودي. اليمين قد يتداخل مع الساعة.",
      @"Restart the interface to apply some options. The package remains in the same rootless repository.":@"قد تحتاج بعض التغييرات إلى إعادة تشغيل الواجهة، والتويك يبقى بنفس المستودع.",
      @"Visual-only customization in Settings. Apps and system information stay unchanged.":@"تغييرات شكلية فقط داخل الإعدادات. التطبيقات والنظام الحقيقي لا يتغيران.",
      @"Tap an item to enter any label from this iPhone. Defaults: 26.0 and iPhone 18 Pro Max.":@"اضغط على الخيار لتعديله. القيم الافتراضية: iOS 26.0 و iPhone 18 Pro Max.",
      @"Apply / Respring refreshes Settings. Your actual iOS version and hardware model never change.":@"تطبيق التغييرات يعيد تشغيل الواجهة، ولا يغير إصدار النظام الحقيقي أو نوع الجهاز.",
      @"Reference-inspired blue clock. Visual overlay only; does not replace Face ID, passcode, lock gestures or the original camera/flashlight actions. Notifications behind the overlay may be covered.":@"ساعة زرقاء تشبه الصورة المرجعية. القفل والرمز والكاميرا والمصباح ما زالت تحت تحكم iOS. قد تختفي الإشعارات خلف التصميم.",
      @"Edit the three task lines or the battery label here. Use Apply / Respring above to refresh SpringBoard if necessary.":@"عدل المهام الثلاث ووصف البطارية. اضغط تطبيق إذا لم تظهر التغييرات.",
      @"Tall cyan outlined digits and full-screen blue lighting. Adjust the values on your iPhone to match the reference after testing. Typical iPhone X values: top 135, height 318, bottom offset 205.":@"أرقام طويلة بلون سماوي. على iPhone X جرب موضع الساعة 135 وارتفاعها 318 وموضع التفاصيل 205.",
      @"Choose a photo or a custom solid color; use Blue Gradient to restore the reference background. Passcode, Face ID and native gestures are unchanged.":@"اختر صورة أو لونا من عندك، أو ارجع للتدرج الأزرق. فتح القفل الأصلي لا يتغير."
    };
    return t[value] ?: value;
}
static NSString *KFNArabicLabel(NSString *name) {
    if (!KFNArabicUI() || !name) return name;
    NSDictionary *translations=@{
      @"General":@"عام",
      @"KFN Gemini for Siri":@"KFN Gemini لسيري",
      @"Enable Gemini for Siri":@"تفعيل Gemini في Siri",
      @"Set Gemini API key":@"إدخال مفتاح Gemini API",
      @"Gemini model":@"نموذج Gemini",
      @"Settings language":@"لغة الإعدادات",
      @"Replace iOS battery icon":@"استبدال أيقونة بطارية iOS",
      @"Circular Battery":@"البطارية الدائرية",
      @"Battery position":@"حجم وموضع المؤشر",
      @"Lock Screen appearance":@"مظهر شاشة القفل",
      @"Lock Screen clock":@"الساعة ومكانها",
      @"Show circle everywhere":@"إظهار الدائرة في جميع الشاشات",
      @"Place circle on the right":@"وضع الدائرة على اليمين",
      @"Battery circle size":@"حجم دائرة البطارية",
      @"Battery horizontal offset":@"إزاحة الدائرة أفقيا",
      @"Battery vertical offset":@"إزاحة الدائرة عموديا",
      @"Reset battery position":@"إعادة موضع البطارية الافتراضي",
      @"Lock Screen":@"شاشة القفل",
      @"Lock Screen tasks":@"مهام شاشة القفل",
      @"Device labels":@"معلومات الجهاز الوهمية",
      @"Advanced":@"خيارات متقدمة",
      @"Legacy lock ring":@"مؤشر القفل القديم",
      @"Show ring on old lock screen":@"مؤشر القفل القديم",
      @"Enable display changes":@"تفعيل تعديل معلومات الجهاز",
      @"Arabic interface":@"الواجهة باللغة العربية",
      @"Edit displayed values":@"تعديل معلومات الجهاز الظاهرة",
      @"Edit iOS Version":@"تعديل إصدار iOS الظاهر",
      @"Edit Device Model":@"تعديل اسم موديل الآيفون",
      @"Restore default values":@"استعادة القيم الافتراضية",
      @"Apply":@"تطبيق التغييرات",
      @"Apply / Respring":@"تطبيق وإعادة تشغيل الواجهة",
      @"KFN Blue Lock Screen":@"ساعة شاشة القفل KFN",
      @"Replace original lock clock":@"استبدال ساعة القفل الأصلية",
      @"Enable blue Lock Screen":@"تفعيل شاشة القفل المخصصة",
      @"24-hour clock":@"الساعة بنظام 24 ساعة",
      @"Show battery":@"إظهار البطارية",
      @"Show three tasks":@"إظهار ثلاث مهام",
      @"Lock Screen details":@"تفاصيل شاشة القفل",
      @"Edit first task":@"تعديل المهمة الأولى",
      @"Edit second task":@"تعديل المهمة الثانية",
      @"Edit third task":@"تعديل المهمة الثالثة",
      @"Edit battery caption":@"تعديل وصف البطارية",
      @"Reference photo layout":@"تنسيق الساعة مثل الصورة",
      @"Clock top (points)":@"موضع الساعة من الأعلى",
      @"Clock height (points)":@"ارتفاع الساعة",
      @"Bottom info position":@"موضع المعلومات السفلية",
      @"Lock Screen background":@"خلفية شاشة القفل",
      @"Choose photo from library":@"اختيار صورة من المعرض",
      @"Choose solid color":@"اختيار لون للخلفية",
      @"Use original blue gradient":@"استعادة الخلفية الزرقاء",
      @"Displayed iOS Version":@"رقم إصدار iOS الظاهر",
      @"Displayed Device Model":@"موديل الجهاز الظاهر",
      @"First task":@"المهمة الأولى",
      @"Second task":@"المهمة الثانية",
      @"Third task":@"المهمة الثالثة",
      @"Battery caption":@"وصف البطارية",
      @"Photo not saved":@"تعذر حفظ الصورة",
      @"Invalid value":@"قيمة غير صحيحة",
      @"Defaults restored":@"تمت استعادة الإعدادات",
      @"Apply changes":@"تطبيق التغييرات",
      @"Cancel":@"إلغاء",
      @"Save":@"حفظ",
      @"OK":@"موافق",
      @"Use 1 to 100 characters.":@"أدخل نصا من حرف واحد إلى 100 حرف.",
    };
    return translations[name] ?: name;
}

@implementation I26RootListController
- (NSArray *)specifiers {
    if (!_specifiers) {
        _specifiers = [self loadSpecifiersFromPlistName:@"Root" target:self];
        if (KFNArabicUI()) {
            for (PSSpecifier *specifier in _specifiers) {
                NSString *name=specifier.name;
                NSString *translated=KFNArabicLabel(name);
                if (translated && ![translated isEqualToString:name]) [specifier setName:translated];
                NSString *footer=[specifier propertyForKey:@"footerText"];
                NSString *localizedFooter=KFNArabicFooter(footer);
                if (localizedFooter && ![localizedFooter isEqualToString:footer])
                    [specifier setProperty:localizedFooter forKey:@"footerText"];
            }
        }
    }
    return _specifiers;
}

- (void)setPreferenceValue:(id)value specifier:(PSSpecifier *)specifier {
    [super setPreferenceValue:value specifier:specifier];
    if ([[specifier propertyForKey:@"defaults"] isEqual:@"com.kfn.gemini"]) {
        CFPreferencesAppSynchronize(kGeminiDomain);
        [[NSFileManager defaultManager] setAttributes:@{NSFilePosixPermissions:@0600}
           ofItemAtPath:@"/var/mobile/Library/Preferences/com.kfn.gemini.plist" error:NULL];
        CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
            kGeminiNotification, NULL, NULL, YES);
        return;
    }
    if ([[specifier propertyForKey:@"key"] isEqual:@"lockArabicUI"]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            self->_specifiers=nil;
            [self reloadSpecifiers];
        });
    }
    CFPreferencesAppSynchronize(kDomain);
    CFNotificationCenterPostNotification(
        CFNotificationCenterGetDarwinNotifyCenter(), kNotification,
        NULL, NULL, YES);
}

- (void)editValueForKey:(CFStringRef)key
                  title:(NSString *)title
            defaultText:(NSString *)defaultText {
    NSString *current = KFNGet(key, defaultText);
    UIAlertController *alert = [UIAlertController
        alertControllerWithTitle:KFNArabicLabel(title)
                        message:KFNArabicUI()?@"هذه تغييرات شكلية فقط ولا تغير النظام الحقيقي.":@"Changes are cosmetic only."
                 preferredStyle:UIAlertControllerStyleAlert];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *field) {
        field.text = current;
        field.clearButtonMode = UITextFieldViewModeWhileEditing;
        field.autocorrectionType = UITextAutocorrectionTypeNo;
        field.autocapitalizationType = UITextAutocapitalizationTypeNone;
    }];
    [alert addAction:[UIAlertAction actionWithTitle:KFNArabicLabel(@"Cancel")
        style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:KFNArabicLabel(@"Save")
        style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *action) {
            UITextField *field = alert.textFields.firstObject;
            NSString *value = [field.text stringByTrimmingCharactersInSet:
                [NSCharacterSet whitespaceAndNewlineCharacterSet]];
            if (value.length > 0 && value.length <= 100) {
                KFNSave(key, value);
            } else {
                UIAlertController *error = [UIAlertController
                    alertControllerWithTitle:KFNArabicLabel(@"Invalid value")
                                    message:KFNArabicLabel(@"Use 1 to 100 characters.")
                             preferredStyle:UIAlertControllerStyleAlert];
                [error addAction:[UIAlertAction actionWithTitle:KFNArabicLabel(@"OK")
                    style:UIAlertActionStyleDefault handler:nil]];
                [self presentViewController:error animated:YES completion:nil];
            }
        }]];
    [self presentViewController:alert animated:YES completion:nil];
}



- (void)kfnEditGemini:(NSString *)key title:(NSString *)title secret:(BOOL)secret {
    NSString *current = @"";
    if (!secret) {
        CFTypeRef v = CFPreferencesCopyAppValue((__bridge CFStringRef)key, kGeminiDomain);
        if (v) {
            if (CFGetTypeID(v) == CFStringGetTypeID())
                current = [(__bridge NSString *)v copy];
            CFRelease(v);
        }
        if (!current.length) current = @"gemini-3.5-flash-lite";
    }
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:KFNArabicLabel(title)
        message:secret ? (KFNArabicUI()?@"المفتاح مخفي. اتركه فارغاً لحذفه.":@"Key hidden; leave empty to clear.")
                       : (KFNArabicUI()?@"أدخل معرّف نموذج Gemini.":@"Enter the Gemini model ID.")
        preferredStyle:UIAlertControllerStyleAlert];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *field) {
        field.text = current;
        field.secureTextEntry = secret;
        field.autocorrectionType = UITextAutocorrectionTypeNo;
        field.autocapitalizationType = UITextAutocapitalizationTypeNone;
    }];
    [alert addAction:[UIAlertAction actionWithTitle:KFNArabicUI()?@"إلغاء":@"Cancel"
        style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:KFNArabicUI()?@"حفظ":@"Save"
        style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *action) {
            NSString *value = [alert.textFields.firstObject.text stringByTrimmingCharactersInSet:
                NSCharacterSet.whitespaceAndNewlineCharacterSet];
            if (value.length > (secret ? 1024 : 128) || (!secret && !value.length)) {
                UIAlertController *bad = [UIAlertController alertControllerWithTitle:KFNArabicUI()?@"قيمة غير صحيحة":@"Invalid value"
                    message:KFNArabicUI()?@"تحقق من المدخلات":@"Check the entered value"
                    preferredStyle:UIAlertControllerStyleAlert];
                [bad addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleCancel handler:nil]];
                [self presentViewController:bad animated:YES completion:nil];
                return;
            }
            CFPreferencesSetAppValue((__bridge CFStringRef)key,
                value.length ? (__bridge CFStringRef)value : NULL, kGeminiDomain);
            BOOL saved = CFPreferencesAppSynchronize(kGeminiDomain);
            [[NSFileManager defaultManager] setAttributes:@{NSFilePosixPermissions:@0600}
                ofItemAtPath:@"/var/mobile/Library/Preferences/com.kfn.gemini.plist" error:NULL];
            if (saved) CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
                kGeminiNotification, NULL, NULL, YES);
            else {
                UIAlertController *bad = [UIAlertController alertControllerWithTitle:KFNArabicUI()?@"خطأ":@"Error"
                    message:KFNArabicUI()?@"تعذر حفظ إعداد Gemini.":@"Could not save Gemini configuration."
                    preferredStyle:UIAlertControllerStyleAlert];
                [bad addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleCancel handler:nil]];
                [self presentViewController:bad animated:YES completion:nil];
            }
        }]];
    [self presentViewController:alert animated:YES completion:nil];
}
- (void)editGeminiAPIKey { [self kfnEditGemini:@"apiKey" title:@"Set Gemini API key" secret:YES]; }
- (void)editGeminiModel { [self kfnEditGemini:@"model" title:@"Gemini model" secret:NO]; }

- (void)resetGridPositions {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"استعادة ترتيب الأيقونات"
        message:@"سيتم حذف مواقع KFN المخصصة فقط. ترتيب iOS الأصلي سيبقى محفوظا."
        preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"إلغاء" style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:@"استعادة" style:UIAlertActionStyleDestructive
        handler:^(__unused UIAlertAction *action) {
            NSUserDefaults *grid = [[NSUserDefaults alloc] initWithSuiteName:@"com.roboa.ios26spoofer.homegrid"];
            [grid removeObjectForKey:@"nativePortraitSlots"];
            [grid removeObjectForKey:@"nativePortraitSlotsUndo"];
            [grid synchronize];
            KFNNotifyGridPositionsChanged();
        }]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)undoLastGridMove {
    NSUserDefaults *grid = [[NSUserDefaults alloc] initWithSuiteName:@"com.roboa.ios26spoofer.homegrid"];
    [grid synchronize];
    NSDictionary *previous = [grid dictionaryForKey:@"nativePortraitSlotsUndo"];
    if (!previous) {
        UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"التراجع عن آخر حركة"
            message:@"ما في حركة محفوظة للتراجع عنها." preferredStyle:UIAlertControllerStyleAlert];
        [alert addAction:[UIAlertAction actionWithTitle:@"موافق" style:UIAlertActionStyleCancel handler:nil]];
        [self presentViewController:alert animated:YES completion:nil];
        return;
    }
    [grid setObject:previous forKey:@"nativePortraitSlots"];
    [grid removeObjectForKey:@"nativePortraitSlotsUndo"];
    [grid synchronize];
    KFNNotifyGridPositionsChanged();
}

- (void)showGridDiagnostic {
    CFPreferencesAppSynchronize(kDomain);
    NSDictionary *report = CFBridgingRelease(CFPreferencesCopyAppValue(
        CFSTR("kfnGridDiagnosticSnapshot"),kDomain));
    NSMutableArray<NSString *> *lines = [NSMutableArray array];
    if ([report isKindOfClass:NSDictionary.class] && [report[@"build"] isKindOfClass:NSString.class]) {
        for (NSString *key in @[@"build",@"hook",@"enabled",@"swap",@"layout",@"map",@"editing",@"gesture",@"tap",@"drag",@"release",@"commit",@"saved",@"model",@"drop",@"finish",@"move",@"refresh"]) {
            id value = report[key];
            if ([value isKindOfClass:NSString.class])
                [lines addObject:[NSString stringWithFormat:@"%@: %@",key,value]];
        }
    }
    NSString *message = lines.count ? [lines componentsJoinedByString:@"\n"] :
        @"ما وصل أي تقرير من الشاشة الرئيسية. اعمل Respring، جرّب تحريك أيقونة، وارجع لهون.";
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"فحص ترتيب الأيقونات"
        message:message preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"نسخ التقرير" style:UIAlertActionStyleDefault
        handler:^(__unused UIAlertAction *action) { UIPasteboard.generalPasteboard.string = message; }]];
    [alert addAction:[UIAlertAction actionWithTitle:@"إغلاق" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)editStatusBatterySize {
    [self editValueForKey:CFSTR("statusBatterySize") title:@"Battery circle size" defaultText:@"24"];
}
- (void)editStatusBatteryOffsetX {
    [self editValueForKey:CFSTR("statusBatteryOffsetX") title:@"Battery horizontal offset" defaultText:@"4"];
}
- (void)editStatusBatteryOffsetY {
    [self editValueForKey:CFSTR("statusBatteryOffsetY") title:@"Battery vertical offset" defaultText:@"0"];
}
- (void)resetStatusBattery {
    KFNSave(CFSTR("statusBatterySize"),@"24");
    KFNSave(CFSTR("statusBatteryOffsetX"),@"4");
    KFNSave(CFSTR("statusBatteryOffsetY"),@"0");
    CFPreferencesSetAppValue(CFSTR("statusBatteryRightSide"),kCFBooleanFalse,kDomain);
    CFPreferencesAppSynchronize(kDomain);
    CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
                                         kNotification,NULL,NULL,YES);
    [self reloadSpecifiers];
}

- (void)editVersion {
    [self editValueForKey:CFSTR("displayVersion")
                  title:@"Displayed iOS Version"
            defaultText:@"26.0"];
}
- (void)editModel {
    [self editValueForKey:CFSTR("displayModel")
                  title:@"Displayed Device Model"
            defaultText:@"iPhone 18 Pro Max"];
}
- (void)resetValues {
    KFNSave(CFSTR("displayVersion"), @"26.0");
    KFNSave(CFSTR("displayModel"), @"iPhone 18 Pro Max");
    UIAlertController *alert = [UIAlertController
        alertControllerWithTitle:KFNArabicLabel(@"Defaults restored")
                        message:@"iOS 26.0 / iPhone 18 Pro Max"
                 preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:KFNArabicLabel(@"OK")
        style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}
- (void)respringNow {
    const char *paths[] = {
        "/var/jb/usr/bin/sbreload",
        "/usr/bin/sbreload",
        "/var/jb/usr/bin/killall"
    };
    for (unsigned i = 0; i < 3; i++) {
        char *const argsS[] = {(char *)paths[i], NULL};
        char *const argsK[] = {(char *)paths[i], (char *)"-9",
                              (char *)"SpringBoard", NULL};
        pid_t pid = 0;
        int status = posix_spawn(&pid, paths[i], NULL, NULL,
                                 i == 2 ? argsK : argsS, environ);
        if (status == 0) return;
    }
    UIAlertController *alert = [UIAlertController
        alertControllerWithTitle:KFNArabicLabel(@"Apply changes")
                        message:@"Close and reopen Settings to see updates."
                 preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:KFNArabicLabel(@"OK")
        style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}

// Editable blue Lock Screen items (stored in the same CFPreferences domain).
- (void)editLockTask1 {
    [self editValueForKey:CFSTR("lockTask1") title:@"First task"
              defaultText:KFNArabicUI()?@"تحضير للمراجعة":@"Prepare for review"];
}
- (void)editLockTask2 {
    [self editValueForKey:CFSTR("lockTask2") title:@"Second task"
              defaultText:KFNArabicUI()?@"إنهاء التصميم":@"Finish my design"];
}
- (void)editLockTask3 {
    [self editValueForKey:CFSTR("lockTask3") title:@"Third task"
              defaultText:KFNArabicUI()?@"تحضير الفكرة":@"Prepare concept"];
}
- (void)editLockBatteryLabel {
    [self editValueForKey:CFSTR("lockBatteryLabel") title:@"Battery caption"
              defaultText:KFNArabicUI()?@"بطارية الآيفون":@"WH-1000XM5"];
}

// KFN reference layout alignment; strings are parsed and clamped in SpringBoard.
- (void)editLockClockTop {
    [self editValueForKey:CFSTR("lockClockTop") title:@"Clock top (points)" defaultText:@"135"];
}
- (void)editLockClockHeight {
    [self editValueForKey:CFSTR("lockClockHeight") title:@"Clock height (points)" defaultText:@"318"];
}
- (void)editLockPanelOffset {
    [self editValueForKey:CFSTR("lockPanelOffset") title:@"Panel from bottom (points)" defaultText:@"205"];
}

- (void)chooseLockPhoto {
    if (@available(iOS 14.0, *)) {
        PHPickerConfiguration *configuration=[[PHPickerConfiguration alloc] init];
        configuration.filter=[PHPickerFilter imagesFilter];
        configuration.selectionLimit=1;
        PHPickerViewController *picker=[[PHPickerViewController alloc] initWithConfiguration:configuration];
        picker.delegate=self;
        [self presentViewController:picker animated:YES completion:nil];
    }
}
- (void)picker:(PHPickerViewController *)picker didFinishPicking:(NSArray<PHPickerResult *> *)results {
    [picker dismissViewControllerAnimated:YES completion:nil];
    if (results.count==0) return;
    NSItemProvider *provider=results.firstObject.itemProvider;
    if (![provider canLoadObjectOfClass:[UIImage class]]) return;
    [provider loadObjectOfClass:[UIImage class] completionHandler:^(id<NSItemProviderReading> object, NSError *error) {
        if (error || ![object isKindOfClass:[UIImage class]]) return;
        UIImage *img=(UIImage *)object;
        // Downsample chosen image to a safe size for iPhone X SpringBoard memory use.
        CGFloat factor=MIN(1.0, 1600.0/MAX(img.size.width,img.size.height));
        CGSize size=CGSizeMake(MAX(1,round(img.size.width*factor)),MAX(1,round(img.size.height*factor)));
        UIGraphicsBeginImageContextWithOptions(size, YES, 1.0);
        [img drawInRect:CGRectMake(0,0,size.width,size.height)];
        UIImage *scaled=UIGraphicsGetImageFromCurrentImageContext();
        UIGraphicsEndImageContext();
        NSData *jpeg=UIImageJPEGRepresentation(scaled,0.85);
        if (!jpeg) return;
        BOOL saved=[jpeg writeToFile:KFNLockWallpaperPath options:NSDataWritingAtomic error:NULL];
        dispatch_async(dispatch_get_main_queue(), ^{
            if (saved) KFNSetBackgroundMode(@"photo");
            else {
                UIAlertController *alert=[UIAlertController alertControllerWithTitle:KFNArabicLabel(@"Photo not saved")
                    message:KFNArabicUI()?@"تعذر حفظ الصورة. تأكد من صلاحيات الملفات.":@"Cannot write wallpaper file in mobile Preferences folder."
                    preferredStyle:UIAlertControllerStyleAlert];
                [alert addAction:[UIAlertAction actionWithTitle:KFNArabicLabel(@"OK") style:UIAlertActionStyleDefault handler:nil]];
                [self presentViewController:alert animated:YES completion:nil];
            }
        });
    }];
}
- (void)chooseLockColor {
    if (@available(iOS 14.0, *)) {
        UIColorPickerViewController *picker=[UIColorPickerViewController new];
        picker.delegate=self;
        picker.supportsAlpha=NO;
        NSString *hex=KFNGet(CFSTR("lockBackgroundHex"),@"#081B54");
        unsigned int color=0;
        NSScanner *scanner=[NSScanner scannerWithString:[hex stringByReplacingOccurrencesOfString:@"#" withString:@""]];
        if ([scanner scanHexInt:&color]) picker.selectedColor=[UIColor colorWithRed:((color>>16)&255)/255.0
            green:((color>>8)&255)/255.0 blue:(color&255)/255.0 alpha:1];
        [self presentViewController:picker animated:YES completion:nil];
    }
}
- (void)colorPickerViewControllerDidSelectColor:(UIColorPickerViewController *)viewController {
    CGFloat r=0,g=0,b=0,a=1;
    UIColor *color=viewController.selectedColor;
    if (![color getRed:&r green:&g blue:&b alpha:&a]) return;
    NSString *hex=[NSString stringWithFormat:@"#%02X%02X%02X",(unsigned)round(r*255),(unsigned)round(g*255),(unsigned)round(b*255)];
    KFNSave(CFSTR("lockBackgroundHex"),hex);
    KFNSetBackgroundMode(@"solid");
}
- (void)useBlueGradient {
    KFNSetBackgroundMode(@"gradient");
}

@end
